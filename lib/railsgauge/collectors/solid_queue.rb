# frozen_string_literal: true

module Railsgauge
  module Collectors
    module SolidQueue
      class << self
        def install!
          return if @installed

          Yabeda.configure do
            group :app_jobs do
              gauge :ready, tags: %i[queue backend], aggregation: :most_recent, comment: "Ready jobs in unpaused queues"
              gauge :oldest_ready_age, unit: :seconds, tags: %i[queue backend], aggregation: :most_recent, comment: "Age of oldest ready execution"
              gauge :running, tags: %i[queue backend], aggregation: :most_recent, comment: "Claimed jobs"
              gauge :failed, tags: %i[queue backend], aggregation: :most_recent, comment: "Failed executions"
              gauge :scheduled, tags: %i[queue backend], aggregation: :most_recent, comment: "Scheduled executions"
              gauge :blocked, tags: %i[queue backend], aggregation: :most_recent, comment: "Concurrency-blocked executions"
              gauge :paused, tags: %i[queue backend], aggregation: :most_recent, comment: "Ready jobs in paused queues"
              gauge :workers, tags: %i[backend], aggregation: :most_recent, comment: "Solid Queue workers with a current heartbeat"
            end

            collect do
              Railsgauge::Collectors::SolidQueue.collect!
            end
          end

          @installed = true
        end

        def collect!
          with_executor do
            queues = Railsgauge.configuration.queues
            now = Time.respond_to?(:current) ? Time.current : Time.now.utc
            paused_queues = ::SolidQueue::Pause.where(queue_name: queues).pluck(:queue_name)
            ready_scope = ::SolidQueue::ReadyExecution.where(queue_name: queues)
            eligible = ready_scope.where.not(queue_name: paused_queues)
            ready = eligible.group(:queue_name).count
            oldest = eligible.group(:queue_name).minimum(:created_at)
            running = ::SolidQueue::ClaimedExecution.joins(:job).where(solid_queue_jobs: {queue_name: queues}).group("solid_queue_jobs.queue_name").count
            failed = ::SolidQueue::FailedExecution.joins(:job).where(solid_queue_jobs: {queue_name: queues}).group("solid_queue_jobs.queue_name").count
            scheduled = ::SolidQueue::ScheduledExecution.where(queue_name: queues).group(:queue_name).count
            blocked = ::SolidQueue::BlockedExecution.where(queue_name: queues).group(:queue_name).count
            paused = ready_scope.where(queue_name: paused_queues).group(:queue_name).count
            workers = ::SolidQueue::Process.where(kind: "Worker").where("last_heartbeat_at > ?", ::SolidQueue.process_alive_threshold.ago).count

            queues.each do |queue|
              labels = {queue: queue, backend: "solid_queue"}
              age = oldest[queue] ? [now - oldest[queue], 0].max : 0
              Yabeda.app_jobs.ready.set(labels, ready.fetch(queue, 0))
              Yabeda.app_jobs.oldest_ready_age.set(labels, age)
              Yabeda.app_jobs.running.set(labels, running.fetch(queue, 0))
              Yabeda.app_jobs.failed.set(labels, failed.fetch(queue, 0))
              Yabeda.app_jobs.scheduled.set(labels, scheduled.fetch(queue, 0))
              Yabeda.app_jobs.blocked.set(labels, blocked.fetch(queue, 0))
              Yabeda.app_jobs.paused.set(labels, paused.fetch(queue, 0))
            end
            Yabeda.app_jobs.workers.set({backend: "solid_queue"}, workers)
          end
        end

        def uninstall!
          @installed = false
        end

        private

        def with_executor(&block)
          if defined?(Rails) && Rails.respond_to?(:application) && Rails.application&.respond_to?(:executor)
            Rails.application.executor.wrap(&block)
          else
            yield
          end
        end
      end
    end
  end
end
