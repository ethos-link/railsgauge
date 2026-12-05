# frozen_string_literal: true

require "test_helper"
require "prometheus/client/formats/text"

class ForkAggregationTest < Minitest::Test
  FakeJob = Struct.new(:queue_name, :enqueued_at, :scheduled_at)

  def setup
    reset_observability!
  end

  def teardown
    reset_observability!
  end

  def test_forked_workers_aggregate_counters_and_histograms_in_shared_store
    Dir.mktmpdir("railsgauge-forks-") do |dir|
      setup_yabeda_with_store(dir)
      Railsgauge.configure do |config|
        config.queues = ["default"]
        config.job_backend = :solid_queue
      end
      Railsgauge::Collectors::ActiveJob.install!
      Yabeda.configure!

      children = [2, 3].map do |count|
        fork do
          count.times do
            job = FakeJob.new("default", Time.now.utc - 2, Time.now.utc - 1)
            ActiveSupport::Notifications.instrument("perform_start.active_job", {job: job}) {}
            ActiveSupport::Notifications.instrument("perform.active_job", {job: job}) {}
          end
          exit! 0
        end
      end

      children.each do |pid|
        _, status = Process.wait2(pid)
        assert_predicate status, :success?
      end

      text = Prometheus::Client::Formats::Text.marshal(Yabeda::Prometheus.registry)
      %w[
        app_jobs_executed_total
        app_jobs_execution_duration_seconds_count
        app_jobs_queue_wait_seconds_count
      ].each do |metric|
        total = text.lines.grep(/^#{metric}\{/o).sum { |line| Float(line.split.last) }
        assert_in_delta 5.0, total, 1e-9, "Expected 5 aggregated observations for #{metric}"
      end
    end
  end
end
