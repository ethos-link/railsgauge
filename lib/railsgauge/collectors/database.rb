# frozen_string_literal: true

require "active_support/notifications"

module Railsgauge
  module Collectors
    module Database
      QUERY_BUCKETS = [0.001, 0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 5, 30].freeze
      TIMEOUT_EVENTS = {
        "process_action.action_controller" => "request",
        "perform.active_job" => "job"
      }.freeze

      class << self
        def install!
          return if @installed

          @subscriptions = []

          Yabeda.configure do
            group :app_db do
              counter :queries_total, tags: %i[config], comment: "Uncached SQL calls"
              histogram :query_duration, tags: %i[config], unit: :seconds, buckets: QUERY_BUCKETS, comment: "Uncached SQL call duration"
              gauge :pool_size, tags: %i[config worker], aggregation: :most_recent, comment: "Configured database pool capacity"
              gauge :pool_busy, tags: %i[config worker], aggregation: :most_recent, comment: "Connections checked out"
              gauge :pool_waiting, tags: %i[config worker], aggregation: :most_recent, comment: "Threads waiting for a connection"
              gauge :pool_observed_at, unit: :seconds, tags: %i[config worker], aggregation: :most_recent, comment: "Unix time when pool was sampled"
              counter :connection_timeouts_total, tags: %i[context], comment: "Unhandled connection timeout exceptions observed by Rails"
            end

            collect do
              Railsgauge::Pools.sample("single") unless Railsgauge.clustered?
            end
          end

          @subscriptions << ActiveSupport::Notifications.subscribe("sql.active_record") do |*args|
            record_sql(ActiveSupport::Notifications::Event.new(*args))
          end

          TIMEOUT_EVENTS.each do |event_name, context|
            @subscriptions << ActiveSupport::Notifications.subscribe(event_name) do |*args|
              record_timeout(ActiveSupport::Notifications::Event.new(*args), context)
            end
          end

          @installed = true
        end

        def uninstall!
          Array(@subscriptions).each { |subscriber| ActiveSupport::Notifications.unsubscribe(subscriber) }
          @subscriptions = []
          @installed = false
        end

        private

        def record_sql(event)
          return if event.payload[:cached] || event.payload[:name] == "SCHEMA"

          pool = event.payload[:connection]&.pool
          return unless pool.respond_to?(:db_config)

          labels = {config: pool.db_config.name}
          Yabeda.app_db.queries_total.increment(labels)
          Yabeda.app_db.query_duration.measure(labels, event.duration / 1000.0)
        end

        def record_timeout(event, context)
          return unless defined?(ActiveRecord::ConnectionTimeoutError)
          return unless event.payload[:exception_object].is_a?(ActiveRecord::ConnectionTimeoutError)

          Yabeda.app_db.connection_timeouts_total.increment({context: context})
        end
      end
    end
  end
end
