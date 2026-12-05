# frozen_string_literal: true

module Railsgauge
  module Puma
    class << self
      def configure(dsl)
        return false unless Railsgauge.enabled?

        config = Railsgauge.configuration
        directory = Railsgauge.prepare_store!
        clustered = worker_count(dsl).positive?
        Railsgauge.clustered = clustered

        if clustered
          dsl.preload_app!
          dsl.before_worker_boot { |index| Railsgauge::Pools.start(index) }
          dsl.before_worker_shutdown { Railsgauge::Pools.stop } if dsl.respond_to?(:before_worker_shutdown)
        end

        dsl.activate_control_app "unix://#{directory}/control.sock"
        dsl.plugin :yabeda
        dsl.plugin :yabeda_prometheus
        dsl.prometheus_exporter_url "tcp://#{config.bind_address}:#{config.port}/metrics"
        true
      end

      def start_job_server!(bind: nil, port: nil)
        return nil unless Railsgauge.enabled?

        require "puma"
        require "puma/server"
        require "yabeda/prometheus"

        config = Railsgauge.configuration
        events = ::Puma::Events.respond_to?(:null) ? ::Puma::Events.null : ::Puma::Events.new
        server = ::Puma::Server.new(
          Yabeda::Prometheus::Exporter.rack_app,
          events,
          min_threads: 0,
          max_threads: 1,
          log_writer: ::Puma::LogWriter.stdio
        )
        server.add_tcp_listener(bind || config.bind_address, port || config.port)
        server.run
        server
      end

      private

      def worker_count(dsl)
        config_options = dsl.instance_variable_get(:@config)&._options
        raw = config_options&.[](:workers)
        raw = dsl.instance_variable_get(:@options)&.[](:workers) if raw.nil?
        raw.to_i
      end
    end
  end
end
