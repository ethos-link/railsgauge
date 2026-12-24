# frozen_string_literal: true

require "active_support/notifications"

module Railsgauge
  module Collectors
    module Cache
      OPERATIONS = %w[read read_multi generate write write_multi delete delete_multi].freeze
      GROUPS = %i[fragment content provider analytics workflow state].freeze
      BUCKETS = [0.0001, 0.0005, 0.001, 0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 5].freeze

      class << self
        def install!
          return if @subscriptions

          Yabeda.configure do
            group :app_cache do
              counter :operations_total, tags: %i[operation group result], comment: "Active Support cache operations"
              histogram :duration, unit: :seconds, tags: %i[operation group], buckets: BUCKETS, comment: "Active Support cache duration"
            end
          end

          @subscriptions = OPERATIONS.map do |operation|
            ActiveSupport::Notifications.subscribe("cache_#{operation}.active_support") do |event|
              next unless Yabeda.configured?

              record(operation, event)
            end
          end
        end

        def uninstall!
          Array(@subscriptions).each { |subscriber| ActiveSupport::Notifications.unsubscribe(subscriber) }
          @subscriptions = nil
        end

        private

        def record(operation, event)
          payload = event.payload
          group = payload[:cache_group]
          labels = {operation: operation, group: GROUPS.include?(group) ? group.to_s : "other"}
          Yabeda.app_cache.duration.measure(labels, event.duration / 1000.0)
          Yabeda.app_cache.operations_total.increment(labels.merge(result: result(operation, payload)))
        end

        def result(operation, payload)
          return "error" if payload[:exception]
          return payload[:hit] ? "hit" : "miss" if operation == "read"
          if operation == "read_multi"
            hits = Array(payload[:hits]).uniq.size
            return "miss" if hits.zero?

            return (hits == payload[:key].uniq.size) ? "hit" : "partial"
          end

          "completed"
        end
      end
    end
  end
end
