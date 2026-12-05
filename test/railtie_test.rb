# frozen_string_literal: true

require "test_helper"
require "rails"
require "railsgauge/railtie"

class RailtieTest < Minitest::Test
  def setup
    reset_observability!
  end

  def teardown
    reset_observability!
  end

  def test_install_skips_when_disabled
    refute Railsgauge.install!
  end

  def test_install_sets_up_store_rails_db_jobs_and_backend_collectors
    Dir.mktmpdir("railsgauge-install-") do |dir|
      Railsgauge.configure do |config|
        config.enabled = true
        config.store_directory = dir
        config.queues = %w[default maintenance]
        config.job_backend = :good_job
        config.install_rails_metrics = true
      end

      assert Railsgauge.install!
      assert Railsgauge.install!
      Yabeda.configure!

      registry = Yabeda::Prometheus.registry
      assert registry.exist?(:rails_requests_total)
      assert registry.exist?(:app_db_queries_total)
      assert registry.exist?(:app_jobs_executed_total)
      assert registry.exist?(:app_jobs_ready)
      assert_instance_of Prometheus::Client::DataStores::DirectFileStore, Prometheus::Client.config.data_store
    end
  end

  def test_install_skips_queue_gauges_when_collect_queue_gauges_is_false
    Dir.mktmpdir("railsgauge-job-only-") do |dir|
      Railsgauge.configure do |config|
        config.enabled = true
        config.store_directory = dir
        config.job_backend = :solid_queue
        config.collect_queue_gauges = false
        config.install_rails_metrics = false
      end

      assert Railsgauge.install!
      Yabeda.configure!

      registry = Yabeda::Prometheus.registry
      refute registry.exist?(:rails_requests_total)
      assert registry.exist?(:app_db_queries_total)
      assert registry.exist?(:app_jobs_executed_total)
      refute registry.exist?(:app_jobs_ready)
    end
  end
end
