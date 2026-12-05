# frozen_string_literal: true

require "test_helper"

class ConfigurationTest < Minitest::Test
  def setup
    reset_observability!
  end

  def teardown
    reset_observability!
  end

  def test_defaults
    config = Railsgauge.configuration

    assert_equal 9394, config.port
    assert_nil config.queues
    assert_equal :auto, config.job_backend
    assert_equal 15, config.pool_sample_interval
    assert_equal "127.0.0.1", config.bind_address
    refute_predicate config, :enabled?
    assert_predicate config, :collect_queue_gauges?
  end

  def test_configure_block_and_normalization
    Railsgauge.configure do |config|
      config.enabled = true
      config.port = "9400"
      config.bind = "0.0.0.0"
      config.queues = [:default, "maintenance", "", "default"]
      config.job_backend = "good_job"
      config.pool_sample_interval = "5.5"
    end

    config = Railsgauge.configuration
    assert_predicate Railsgauge, :enabled?
    assert_equal 9400, config.port
    assert_equal "0.0.0.0", config.bind_address
    assert_equal %w[default maintenance], config.queues
    assert_equal :good_job, config.job_backend
    assert_equal :good_job, config.resolved_job_backend
    assert_in_delta 5.5, config.pool_sample_interval
  end

  def test_nil_restores_automatic_queue_discovery
    config = Railsgauge.configuration
    config.queues = ["maintenance"]
    config.queues = nil

    assert_nil config.queues
  end

  def test_validation_errors
    config = Railsgauge.configuration

    assert_raises(ArgumentError) { config.port = 0 }
    assert_raises(ArgumentError) { config.port = 70_000 }
    assert_raises(ArgumentError) { config.queues = [] }
    assert_raises(ArgumentError) { config.job_backend = :sidekiq }
    assert_raises(ArgumentError) { config.pool_sample_interval = 0 }
  end

  def test_callable_enabled_and_collect_queue_gauges
    flag = false
    Railsgauge.configure do |config|
      config.enabled = -> { flag }
      config.collect_queue_gauges = -> { flag }
    end

    refute_predicate Railsgauge, :enabled?
    refute_predicate Railsgauge.configuration, :collect_queue_gauges?

    flag = true
    assert_predicate Railsgauge, :enabled?
    assert_predicate Railsgauge.configuration, :collect_queue_gauges?
  end

  def test_service_env_disables_queue_gauges_on_job_role
    previous = ENV["SERVICE"]
    ENV["SERVICE"] = "job"

    refute_predicate Railsgauge.configuration, :collect_queue_gauges?
  ensure
    ENV["SERVICE"] = previous
  end

  def test_enable_for_verification
    refute_predicate Railsgauge, :enabled?
    Railsgauge.enable_for_verification!
    assert_predicate Railsgauge, :enabled?
  end

  def test_auto_detects_job_backend_from_engine_constants_before_eager_load
    good_job = Module.new
    good_job.const_set(:Engine, Class.new)
    Object.const_set(:GoodJob, good_job)
    assert_equal :good_job, Railsgauge.configuration.resolved_job_backend
  ensure
    Object.send(:remove_const, :GoodJob) if Object.const_defined?(:GoodJob)
  end

  def test_auto_detects_solid_queue_from_engine_constant_before_eager_load
    solid_queue = Module.new
    solid_queue.const_set(:Engine, Class.new)
    Object.const_set(:SolidQueue, solid_queue)
    assert_equal :solid_queue, Railsgauge.configuration.resolved_job_backend
  ensure
    Object.send(:remove_const, :SolidQueue) if Object.const_defined?(:SolidQueue)
  end
end
