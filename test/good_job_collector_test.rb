# frozen_string_literal: true

require "test_helper"

class GoodJobCollectorTest < Minitest::Test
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

    def where(*)
      self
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

  def test_collects_good_job_queue_gauges_and_active_workers
    assert_queue_collection(queues: %w[default maintenance])
  end

  def test_discovers_queues_on_each_collection_and_zeros_drained_queues
    assert_queue_collection(queues: nil)
  end

  private

  def assert_queue_collection(queues:)
    Dir.mktmpdir("railsgauge-gj-") do |dir|
      setup_yabeda_with_store(dir)
      Railsgauge.configure do |config|
        config.queues = queues
        config.job_backend = :good_job
      end
      Railsgauge::Collectors::GoodJob.install!
      Yabeda.configure!

      oldest_time = Time.now.utc - 45
      eligible_scope = FakeScope.new(FakeGroup.new(counts: {"default" => 3}, minimums: {"default" => oldest_time}))
      due_scope = Class.new do
        define_method(:exclude_paused) { eligible_scope }
        define_method(:group) { |_| FakeGroup.new(counts: {"default" => 3, "maintenance" => 2}) }
      end.new
      queued_scope = Struct.new(:due) do
        def where(**)
          due
        end
      end.new(due_scope)
      running_scope = FakeScope.new(FakeGroup.new(counts: {"default" => 1}))
      discarded_scope = FakeScope.new(FakeGroup.new(counts: {"maintenance" => 4}))
      scheduled_counts = {"default" => 2}
      scheduled_scope = FakeScope.new(FakeGroup.new(counts: scheduled_counts))
      jobs_scope = Class.new do
        define_method(:queued) { queued_scope }
        define_method(:running) { running_scope }
        define_method(:discarded) { discarded_scope }
        define_method(:unfinished) { scheduled_scope }
      end.new
      fake_job = Struct.new(:scope) do
        def all
          scope
        end

        def where(**)
          scope
        end
      end.new(jobs_scope)
      fake_process = Class.new do
        def self.active
          Struct.new(:count).new(2)
        end
      end

      with_fake_good_job(fake_job, fake_process) do
        Yabeda.collect!
        unless queues
          labels = {queue: "late_queue", backend: "good_job"}
          scheduled_counts["late_queue"] = 7
          Yabeda.collect!
          assert_equal 7.0, Yabeda::Prometheus.registry.get(:app_jobs_scheduled).get(labels: labels)
          scheduled_counts.delete("late_queue")
          Yabeda.collect!
          assert_equal 0.0, Yabeda::Prometheus.registry.get(:app_jobs_scheduled).get(labels: labels)
        end
      end

      registry = Yabeda::Prometheus.registry
      default_labels = {queue: "default", backend: "good_job"}
      maint_labels = {queue: "maintenance", backend: "good_job"}

      assert_equal 3.0, registry.get(:app_jobs_ready).get(labels: default_labels)
      assert_operator registry.get(:app_jobs_oldest_ready_age_seconds).get(labels: default_labels), :>=, 44
      assert_equal 1.0, registry.get(:app_jobs_running).get(labels: default_labels)
      assert_equal 2.0, registry.get(:app_jobs_scheduled).get(labels: default_labels)
      assert_equal 0.0, registry.get(:app_jobs_paused).get(labels: default_labels)

      assert_equal 0.0, registry.get(:app_jobs_ready).get(labels: maint_labels)
      assert_equal 4.0, registry.get(:app_jobs_failed).get(labels: maint_labels)
      assert_equal 2.0, registry.get(:app_jobs_paused).get(labels: maint_labels)
      assert_equal 2.0, registry.get(:app_jobs_workers).get(labels: {backend: "good_job"})
    end
  end

  def with_fake_good_job(fake_job, fake_process)
    mod = Module.new
    mod.const_set(:Job, fake_job)
    mod.const_set(:Process, fake_process)
    Object.const_set(:GoodJob, mod)
    yield
  ensure
    Object.send(:remove_const, :GoodJob) if Object.const_defined?(:GoodJob)
  end
end
