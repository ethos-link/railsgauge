# frozen_string_literal: true

require "test_helper"
require "active_support/cache"

class CacheCollectorTest < Minitest::Test
  def setup
    reset_observability!
  end

  def teardown
    reset_observability!
  end

  def test_records_bounded_operations_once_and_stops_on_uninstall
    Dir.mktmpdir do |dir|
      setup_yabeda_with_store(dir)
      2.times { Railsgauge::Collectors::Cache.install! }
      Yabeda.configure!
      store = ActiveSupport::Cache::MemoryStore.new
      store.fetch("private", cache_group: :content) { "data" }
      store.fetch("private", cache_group: :content) { flunk }
      store.read_multi("private", "missing", cache_group: "private")
      store.read_multi("private", "private")
      store.read_multi("private", :private, cache_group: :analytics)
      store.fetch_multi("private", :private, "missing", cache_group: :workflow) { "new" }
      assert_raises(RuntimeError) { store.fetch("secret") { raise "hidden" } }
      Railsgauge::Collectors::Cache.uninstall!
      store.read("private", cache_group: :content)

      registry = Yabeda::Prometheus.registry
      operations = registry.get(:app_cache_operations_total)
      %w[hit miss].each do |result|
        assert_equal 1, operations.get(labels: {operation: "read", group: "content", result: result})
      end
      assert_equal 1, operations.get(labels: {operation: "read_multi", group: "other", result: "partial"})
      assert_equal 1, operations.get(labels: {operation: "read_multi", group: "other", result: "hit"})
      assert_equal 1, operations.get(labels: {operation: "read_multi", group: "analytics", result: "hit"})
      assert_equal 1, operations.get(labels: {operation: "read_multi", group: "workflow", result: "partial"})
      assert_equal 1, operations.get(labels: {operation: "generate", group: "other", result: "error"})
      assert_equal 1, operations.get(labels: {operation: "write", group: "content", result: "completed"})
      assert_equal 1, registry.get(:app_cache_duration_seconds).get(labels: {operation: "generate", group: "content"})["+Inf"]
    end
  end
end
