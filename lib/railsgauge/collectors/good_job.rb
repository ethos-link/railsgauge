# frozen_string_literal: true

module Railsgauge
  module Collectors
    module GoodJob
      class << self
        def install!
          return if @installed

          Yabeda.configure do
            group :app_jobs do
              gauge :ready, tags: %i[queue backend], aggregation: :most_recent, comment: "Unclaimed eligible jobs"
              gauge :oldest_ready_age, unit: :seconds, tags: %i[queue backend], aggregation: :most_recent, comment: "Age of oldest eligible job"
              gauge :running, tags: %i[queue backend], aggregation: :most_recent, comment: "Jobs recorded as performing"
              gauge :failed, tags: %i[queue backend], aggregation: :most_recent, comment: "Discarded jobs"
              gauge :scheduled, tags: %i[queue backend], aggregation: :most_recent, comment: "Future scheduled or retry jobs"
              gauge :paused, tags: %i[queue backend], aggregation: :most_recent, comment: "Due jobs excluded by GoodJob pause settings"
              gauge :workers, tags: %i[backend], aggregation: :most_recent, comment: "Active GoodJob processes"
            end

            collect do
              Railsgauge::Collectors::GoodJob.collect!
            end
          end

          @installed = true
        end

        def collect!
          with_executor do
            queues = Railsgauge.configuration.queues
            now = Time.respond_to?(:current) ? Time.current : Time.now.utc
            jobs = queues ? ::GoodJob::Job.where(queue_name: queues) : ::GoodJob::Job.all
            due = jobs.queued.where(locked_by_id: nil)
            eligible = due.exclude_paused
            ready = eligible.group(:queue_name).count
            oldest = eligible.group(:queue_name).minimum(:scheduled_at)
            running = jobs.running.group(:queue_name).count
            failed = jobs.discarded.group(:queue_name).count
            scheduled = jobs.unfinished.where("scheduled_at > ?", now).group(:queue_name).count
            paused = due.group(:queue_name).count
            workers = ::GoodJob::Process.active.count

            unless queues
              @observed_queues = Array(@observed_queues) | ready.keys | running.keys | failed.keys | scheduled.keys | paused.keys
              queues = @observed_queues
            end

            queues.each do |queue|
              labels = {queue: queue, backend: "good_job"}
              age = oldest[queue] ? [now - oldest[queue], 0].max : 0
              Yabeda.app_jobs.ready.set(labels, ready.fetch(queue, 0))
              Yabeda.app_jobs.oldest_ready_age.set(labels, age)
              Yabeda.app_jobs.running.set(labels, running.fetch(queue, 0))
              Yabeda.app_jobs.failed.set(labels, failed.fetch(queue, 0))
              Yabeda.app_jobs.scheduled.set(labels, scheduled.fetch(queue, 0))
              Yabeda.app_jobs.paused.set(labels, [paused.fetch(queue, 0) - ready.fetch(queue, 0), 0].max)
            end
            Yabeda.app_jobs.workers.set({backend: "good_job"}, workers)
          end
        end

        def uninstall!
          @observed_queues = nil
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
