# frozen_string_literal: true

require "test_helper"

class ActiveJobCollectorTest < Minitest::Test
  FakeJob = Struct.new(:queue_name, :enqueued_at, :scheduled_at)

  def setup
    reset_observability!
  end

  def teardown
    reset_observability!
  end

  def test_records_execution_metrics_for_discovered_queues_without_configuration
    Dir.mktmpdir("railsgauge-aj-auto-") do |dir|
      setup_yabeda_with_store(dir)
      Railsgauge::Collectors::ActiveJob.install!
      Yabeda.configure!

      job = FakeJob.new("discovered", Time.now.utc - 5, nil)
      ActiveSupport::Notifications.instrument("perform_start.active_job", {job: job}) {}
      ActiveSupport::Notifications.instrument("perform.active_job", {job: job}) {}

      labels = {queue: "discovered", backend: "active_job"}
      registry = Yabeda::Prometheus.registry
      assert_equal 1.0, registry.get(:app_jobs_executed_total).get(labels: labels.merge(result: "success"))
      assert_equal 1.0, registry.get(:app_jobs_execution_duration_seconds).get(labels: labels)["+Inf"]
      assert_equal 1.0, registry.get(:app_jobs_queue_wait_seconds).get(labels: labels)["+Inf"]
    end
  end

  def test_records_execution_duration_result_and_queue_wait_for_allowlisted_queues
    Dir.mktmpdir("railsgauge-aj-") do |dir|
      setup_yabeda_with_store(dir)
      Railsgauge.configure do |config|
        config.queues = %w[default mailers]
        config.job_backend = :good_job
      end
      Railsgauge::Collectors::ActiveJob.install!
      Yabeda.configure!

      now = Time.now.utc
      good_job = FakeJob.new("default", now - 5, now - 2)
      failed_job = FakeJob.new("mailers", now - 3, nil)
      ignored_job = FakeJob.new("unlisted", now - 10, nil)
      future_job = FakeJob.new("default", now + 60, now + 60)

      ActiveSupport::Notifications.instrument("perform_start.active_job", {job: good_job}) {}
      ActiveSupport::Notifications.instrument("perform.active_job", {job: good_job}) {}

      ActiveSupport::Notifications.instrument("perform_start.active_job", {job: failed_job}) {}
      ActiveSupport::Notifications.instrument("perform.active_job", {job: failed_job, exception: ["RuntimeError", "boom"]}) {}

      ActiveSupport::Notifications.instrument("perform_start.active_job", {job: ignored_job}) {}
      ActiveSupport::Notifications.instrument("perform.active_job", {job: ignored_job}) {}

      ActiveSupport::Notifications.instrument("perform_start.active_job", {job: future_job}) {}

      registry = Yabeda::Prometheus.registry
      assert_equal 1.0, registry.get(:app_jobs_executed_total).get(labels: {queue: "default", backend: "good_job", result: "success"})
      assert_equal 1.0, registry.get(:app_jobs_executed_total).get(labels: {queue: "mailers", backend: "good_job", result: "error"})
      assert_equal 0.0, registry.get(:app_jobs_executed_total).get(labels: {queue: "unlisted", backend: "good_job", result: "success"})
      assert_equal 1.0, registry.get(:app_jobs_queue_wait_seconds).get(labels: {queue: "default", backend: "good_job"})["+Inf"]
      assert_equal 1.0, registry.get(:app_jobs_execution_duration_seconds).get(labels: {queue: "default", backend: "good_job"})["+Inf"]
    end
  end
end
