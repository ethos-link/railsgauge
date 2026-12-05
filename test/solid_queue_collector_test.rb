# frozen_string_literal: true

require "test_helper"

class SolidQueueCollectorTest < Minitest::Test
  class FakeGroup
    def initialize(counts:, minimums: {})
      @counts = counts
      @minimums = minimums
    end

    def count
      @counts
    end

    def minimum(_column)
      @minimums
    end
  end

  class FakeScope
    def initialize(group_result)
      @group_result = group_result
    end

    def group(_)
      @group_result
    end
  end

  def setup
    reset_observability!
  end

  def teardown
    reset_observability!
  end

  def test_collects_solid_queue_gauges_including_blocked_paused_and_workers
    assert_queue_collection(queues: %w[default maintenance])
  end

  def test_discovers_queues_on_each_collection_and_zeros_drained_queues
    assert_queue_collection(queues: nil)
  end

  private

  def assert_queue_collection(queues:)
    Dir.mktmpdir("railsgauge-sq-") do |dir|
      setup_yabeda_with_store(dir)
      Railsgauge.configure do |config|
        config.queues = queues
        config.job_backend = :solid_queue
      end
      Railsgauge::Collectors::SolidQueue.install!
      Yabeda.configure!

      oldest_time = Time.now.utc - 30
      fake_pause = Class.new do
        def self.where(*)
          Struct.new(:list) do
            def pluck(_)
              list
            end
          end.new(["maintenance"])
        end
      end
      fake_ready = Class.new do
        define_singleton_method(:where) do |*|
          eligible = FakeScope.new(FakeGroup.new(counts: {"default" => 5}, minimums: {"default" => oldest_time}))
          paused_rel = FakeScope.new(FakeGroup.new(counts: {"maintenance" => 3}))
          Class.new do
            define_method(:where) do |*args, **kwargs|
              if args.empty? && kwargs.empty?
                Struct.new(:el) do
                  def not(**)
                    el
                  end
                end.new(eligible)
              else
                paused_rel
              end
            end
          end.new
        end
      end
      make_joined = ->(counts) do
        Class.new do
          define_singleton_method(:joins) { |_| self }
          define_singleton_method(:where) { |*| self }
          define_singleton_method(:group) { |_| FakeGroup.new(counts: counts) }
        end
      end
      make_simple = ->(counts) do
        Class.new do
          define_singleton_method(:where) { |*| self }
          define_singleton_method(:group) { |_| FakeGroup.new(counts: counts) }
        end
      end
      fake_process = Class.new do
        def self.where(*, **)
          self
        end

        def self.count
          4
        end
      end

      blocked_counts = {"default" => 1}
      with_fake_solid_queue(
        pause: fake_pause,
        ready: fake_ready,
        claimed: make_joined.call({"default" => 2}),
        failed: make_joined.call({"maintenance" => 1}),
        scheduled: make_simple.call({"default" => 6}),
        blocked: make_simple.call(blocked_counts),
        process: fake_process
      ) do
        Yabeda.collect!
        unless queues
          labels = {queue: "late_queue", backend: "solid_queue"}
          blocked_counts["late_queue"] = 7
          Yabeda.collect!
          assert_equal 7.0, Yabeda::Prometheus.registry.get(:app_jobs_blocked).get(labels: labels)
          blocked_counts.delete("late_queue")
          Yabeda.collect!
          assert_equal 0.0, Yabeda::Prometheus.registry.get(:app_jobs_blocked).get(labels: labels)
        end
      end

      registry = Yabeda::Prometheus.registry
      default_labels = {queue: "default", backend: "solid_queue"}
      maint_labels = {queue: "maintenance", backend: "solid_queue"}

      assert_equal 5.0, registry.get(:app_jobs_ready).get(labels: default_labels)
      assert_operator registry.get(:app_jobs_oldest_ready_age_seconds).get(labels: default_labels), :>=, 29
      assert_equal 2.0, registry.get(:app_jobs_running).get(labels: default_labels)
      assert_equal 6.0, registry.get(:app_jobs_scheduled).get(labels: default_labels)
      assert_equal 1.0, registry.get(:app_jobs_blocked).get(labels: default_labels)
      assert_equal 0.0, registry.get(:app_jobs_paused).get(labels: default_labels)

      assert_equal 1.0, registry.get(:app_jobs_failed).get(labels: maint_labels)
      assert_equal 3.0, registry.get(:app_jobs_paused).get(labels: maint_labels)
      assert_equal 4.0, registry.get(:app_jobs_workers).get(labels: {backend: "solid_queue"})
    end
  end

  def with_fake_solid_queue(pause:, ready:, claimed:, failed:, scheduled:, blocked:, process:)
    mod = Module.new do
      def self.process_alive_threshold
        Struct.new(:ago).new(Time.now.utc - 300)
      end
    end
    mod.const_set(:Pause, pause)
    mod.const_set(:ReadyExecution, ready)
    mod.const_set(:ClaimedExecution, claimed)
    mod.const_set(:FailedExecution, failed)
    mod.const_set(:ScheduledExecution, scheduled)
    mod.const_set(:BlockedExecution, blocked)
    mod.const_set(:Process, process)
    Object.const_set(:SolidQueue, mod)
    yield
  ensure
    Object.send(:remove_const, :SolidQueue) if Object.const_defined?(:SolidQueue)
  end
end
