# frozen_string_literal: true

require "test_helper"

class PoolsTest < Minitest::Test
  FakeDbConfig = Struct.new(:name)
  FakePool = Struct.new(:db_config, :stat)

  def setup
    reset_observability!
  end

  def teardown
    reset_observability!
  end

  def test_sample_aggregates_pools_by_config_name
    Dir.mktmpdir("railsgauge-pools-") do |dir|
      setup_yabeda_with_store(dir)
      Railsgauge::Collectors::Database.install!
      Yabeda.configure!

      fake_pools = [
        FakePool.new(FakeDbConfig.new("primary"), {size: 5, busy: 2, waiting: 1}),
        FakePool.new(FakeDbConfig.new("primary"), {size: 5, busy: 1, waiting: 0}),
        FakePool.new(FakeDbConfig.new("queue"), {size: 3, busy: 1, waiting: 0})
      ]
      handler = Struct.new(:pools) do
        def connection_pool_list(_)
          pools
        end
      end.new(fake_pools)

      with_fake_active_record(handler) do
        Railsgauge::Pools.sample(0)
      end

      registry = Yabeda::Prometheus.registry
      assert_equal 10.0, registry.get(:app_db_pool_size).get(labels: {config: "primary", worker: "0"})
      assert_equal 3.0, registry.get(:app_db_pool_busy).get(labels: {config: "primary", worker: "0"})
      assert_equal 1.0, registry.get(:app_db_pool_waiting).get(labels: {config: "primary", worker: "0"})
      assert_operator registry.get(:app_db_pool_observed_at_seconds).get(labels: {config: "primary", worker: "0"}), :>, 0
      assert_equal 3.0, registry.get(:app_db_pool_size).get(labels: {config: "queue", worker: "0"})
    end
  end

  def test_start_survives_transient_errors_and_stops_cleanly
    attempts = 0
    original = Railsgauge::Pools.method(:sample)
    Railsgauge::Pools.define_singleton_method(:sample) do |_worker|
      attempts += 1
      raise StandardError, "transient db hiccup" if attempts == 1
    end

    Railsgauge::Pools.start(0, interval: 0.02)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2
    sleep 0.01 until attempts >= 2 || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
    Railsgauge::Pools.stop

    assert_operator attempts, :>=, 2
  ensure
    Railsgauge::Pools.stop
    Railsgauge::Pools.define_singleton_method(:sample, original) if original
  end

  private

  def with_fake_active_record(handler)
    had_ar = Object.const_defined?(:ActiveRecord)
    ar_mod = had_ar ? Object.const_get(:ActiveRecord) : Object.const_set(:ActiveRecord, Module.new)
    had_base = ar_mod.const_defined?(:Base)
    prev_base = had_base ? ar_mod.const_get(:Base) : nil
    ar_mod.send(:remove_const, :Base) if had_base
    ar_mod.const_set(:Base, Struct.new(:connection_handler).new(handler))
    yield
  ensure
    ar_mod.send(:remove_const, :Base) if ar_mod.const_defined?(:Base)
    ar_mod.const_set(:Base, prev_base) if had_base
    Object.send(:remove_const, :ActiveRecord) unless had_ar
  end
end
