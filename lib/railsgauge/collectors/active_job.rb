# frozen_string_literal: true

require "active_support/notifications"

module Railsgauge
  module Collectors
    module ActiveJob
      DURATION_BUCKETS = [0.01, 0.1, 0.5, 1, 5, 15, 60, 300, 1800, 3600].freeze

      class << self
        def install!
          return if @installed

          @subscriptions = []

          Yabeda.configure do
            group :app_jobs do
              histogram :execution_duration, unit: :seconds, tags: %i[queue backend], buckets: DURATION_BUCKETS, comment: "ActiveJob execution duration"
              histogram :queue_wait, unit: :seconds, tags: %i[queue backend], buckets: DURATION_BUCKETS, comment: "Delay after the job became eligible"
              counter :executed_total, tags: %i[queue backend result], comment: "Completed ActiveJob attempts"
            end
          end

          @subscriptions << ActiveSupport::Notifications.subscribe("perform.active_job") do |*args|
            record_execution(ActiveSupport::Notifications::Event.new(*args))
          end

          @subscriptions << ActiveSupport::Notifications.subscribe("perform_start.active_job") do |*args|
            record_queue_wait(ActiveSupport::Notifications::Event.new(*args))
          end

          @installed = true
        end

        def uninstall!
          Array(@subscriptions).each { |subscriber| ActiveSupport::Notifications.unsubscribe(subscriber) }
          @subscriptions = []
          @installed = false
        end

        private

        def record_execution(event)
          job = event.payload[:job]
          return unless job

          config = Railsgauge.configuration
          queue = job.queue_name.to_s
          return if config.queues && !config.queues.include?(queue)

          backend = backend_label(config)
          labels = {queue: queue, backend: backend}
          Yabeda.app_jobs.execution_duration.measure(labels, event.duration / 1000.0)
          Yabeda.app_jobs.executed_total.increment(labels.merge(result: event.payload[:exception] ? "error" : "success"))
        end

        def record_queue_wait(event)
          job = event.payload[:job]
          return unless job&.respond_to?(:enqueued_at) && job.enqueued_at

          config = Railsgauge.configuration
          queue = job.queue_name.to_s
          return if config.queues && !config.queues.include?(queue)

          scheduled_at = job.respond_to?(:scheduled_at) ? job.scheduled_at : nil
          eligible = [job.enqueued_at, scheduled_at].compact.max
          age = current_time - eligible
          return if age.negative?

          Yabeda.app_jobs.queue_wait.measure({queue: queue, backend: backend_label(config)}, age)
        end

        def backend_label(config)
          backend = config.resolved_job_backend
          (backend == :none) ? "active_job" : backend.to_s
        end

        def current_time
          Time.respond_to?(:current) ? Time.current : Time.now.utc
        end
      end
    end
  end
end
