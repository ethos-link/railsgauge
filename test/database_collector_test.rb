# frozen_string_literal: true

require "test_helper"

class DatabaseCollectorTest < Minitest::Test
  FakeDbConfig = Struct.new(:name)
  FakePool = Struct.new(:db_config)
  FakeConnection = Struct.new(:pool)

  def setup
    reset_observability!
  end

  def teardown
    reset_observability!
  end

  def test_records_uncached_sql_and_ignores_cached_and_schema
    Dir.mktmpdir("railsgauge-db-") do |dir|
      setup_yabeda_with_store(dir)
      Railsgauge::Collectors::Database.install!
      Yabeda.configure!

      conn = FakeConnection.new(FakePool.new(FakeDbConfig.new("primary")))

      ActiveSupport::Notifications.instrument("sql.active_record", {connection: conn, name: "User Load", cached: false}) {}
      ActiveSupport::Notifications.instrument("sql.active_record", {connection: conn, name: "User Load", cached: true}) {}
      ActiveSupport::Notifications.instrument("sql.active_record", {connection: conn, name: "SCHEMA", cached: false}) {}

      registry = Yabeda::Prometheus.registry
      assert_equal 1.0, registry.get(:app_db_queries_total).get(labels: {config: "primary"})
      assert_equal 1.0, registry.get(:app_db_query_duration_seconds).get(labels: {config: "primary"})["+Inf"]
    end
  end

  def test_records_connection_timeout_errors_for_request_and_job_contexts
    Dir.mktmpdir("railsgauge-timeout-") do |dir|
      setup_yabeda_with_store(dir)
      Railsgauge::Collectors::Database.install!
      Yabeda.configure!

      with_timeout_error_class do |error_class|
        ActiveSupport::Notifications.instrument("process_action.action_controller", {exception_object: error_class.new("busy")}) {}
        ActiveSupport::Notifications.instrument("perform.active_job", {exception_object: error_class.new("busy")}) {}
        ActiveSupport::Notifications.instrument("perform.active_job", {exception_object: StandardError.new("other")}) {}
      end

      registry = Yabeda::Prometheus.registry
      assert_equal 1.0, registry.get(:app_db_connection_timeouts_total).get(labels: {context: "request"})
      assert_equal 1.0, registry.get(:app_db_connection_timeouts_total).get(labels: {context: "job"})
    end
  end

  private

  def with_timeout_error_class
    had_ar = Object.const_defined?(:ActiveRecord)
    ar_mod = had_ar ? Object.const_get(:ActiveRecord) : Object.const_set(:ActiveRecord, Module.new)
    had_err = ar_mod.const_defined?(:ConnectionTimeoutError)
    err_class = had_err ? ar_mod.const_get(:ConnectionTimeoutError) : ar_mod.const_set(:ConnectionTimeoutError, Class.new(StandardError))
    yield err_class
  ensure
    ar_mod.send(:remove_const, :ConnectionTimeoutError) unless had_err
    Object.send(:remove_const, :ActiveRecord) unless had_ar
  end
end
