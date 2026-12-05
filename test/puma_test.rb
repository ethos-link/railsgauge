# frozen_string_literal: true

require "test_helper"

class PumaTest < Minitest::Test
  class FakeDsl
    attr_reader :calls

    def initialize(workers: 0)
      @options = {workers: workers}
      @calls = []
    end

    def preload_app!
      @calls << [:preload_app!]
    end

    def before_worker_boot(&block)
      @calls << [:before_worker_boot, block]
    end

    def before_worker_shutdown(&block)
      @calls << [:before_worker_shutdown, block]
    end

    def activate_control_app(url)
      @calls << [:activate_control_app, url]
    end

    def plugin(name)
      @calls << [:plugin, name]
    end

    def prometheus_exporter_url(url)
      @calls << [:prometheus_exporter_url, url]
    end
  end

  def setup
    reset_observability!
  end

  def teardown
    reset_observability!
  end

  def test_configure_puma_returns_false_when_disabled
    dsl = FakeDsl.new(workers: 2)
    refute Railsgauge.configure_puma(dsl)
    assert_empty dsl.calls
  end

  def test_configure_puma_clustered_mode_registers_plugins_hooks_and_exporter
    Railsgauge.configure do |config|
      config.enabled = true
      config.port = 9412
      config.bind = "127.0.0.1"
    end

    dsl = FakeDsl.new(workers: 3)
    assert Railsgauge.configure_puma(dsl)
    assert_predicate Railsgauge, :clustered?

    names = dsl.calls.map(&:first)
    assert_includes names, :preload_app!
    assert_includes names, :before_worker_boot
    assert_includes names, :before_worker_shutdown
    assert_includes dsl.calls, [:plugin, :yabeda]
    assert_includes dsl.calls, [:plugin, :yabeda_prometheus]
    assert_includes dsl.calls, [:prometheus_exporter_url, "tcp://127.0.0.1:9412/metrics"]
    control_call = dsl.calls.find { |call| call.first == :activate_control_app }
    assert_match %r{\Aunix://.*/control\.sock\z}, control_call.last
  end

  def test_configure_puma_single_mode_skips_preload_and_worker_hooks
    Railsgauge.configure { |config| config.enabled = true }

    dsl = FakeDsl.new(workers: 0)
    assert Railsgauge.configure_puma(dsl)
    refute_predicate Railsgauge, :clustered?

    names = dsl.calls.map(&:first)
    refute_includes names, :preload_app!
    refute_includes names, :before_worker_boot
  end

  def test_start_job_server_serves_prometheus_metrics_over_http_without_webrick
    Dir.mktmpdir("railsgauge-job-http-") do |dir|
      setup_yabeda_with_store(dir)
      Railsgauge::Collectors::Database.install!
      Yabeda.configure!

      port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }
      server = Railsgauge.start_job_server!(bind: "127.0.0.1", port: port)
      begin
        response = Net::HTTP.get_response(URI("http://127.0.0.1:#{port}/metrics"))
        assert_equal "200", response.code
        assert_includes response.body, "app_db_queries_total"
      ensure
        server&.stop(true)
      end
    end
  end
end
