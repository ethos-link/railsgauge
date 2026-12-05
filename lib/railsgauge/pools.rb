# frozen_string_literal: true

module Railsgauge
  module Pools
    class << self
      def sample(worker)
        return unless defined?(ActiveRecord::Base)

        pools = ActiveRecord::Base.connection_handler.connection_pool_list(:all).group_by { |pool| pool.db_config.name }
        observed_at = Time.now.to_f
        pools.each do |config_name, connections|
          stats = connections.map(&:stat)
          labels = {config: config_name, worker: worker.to_s}
          Yabeda.app_db.pool_size.set(labels, stats.sum { |stat| stat.fetch(:size) })
          Yabeda.app_db.pool_busy.set(labels, stats.sum { |stat| stat.fetch(:busy) })
          Yabeda.app_db.pool_waiting.set(labels, stats.sum { |stat| stat.fetch(:waiting) })
          Yabeda.app_db.pool_observed_at.set(labels, observed_at)
        end
      end

      def start(worker, interval: Railsgauge.configuration.pool_sample_interval)
        stop
        @stop_queue = Thread::Queue.new
        @thread = Thread.new do
          Thread.current.name = "railsgauge-pools-#{worker}"
          loop do
            sample_safely(worker)
            break if @stop_queue.pop(timeout: interval) == :stop
          end
        end
      end

      def stop
        return unless @thread

        @stop_queue&.push(:stop)
        @thread.join(2)
        @thread.kill if @thread.alive?
      ensure
        @thread = nil
        @stop_queue = nil
      end

      private

      def sample_safely(worker)
        if defined?(Rails) && Rails.respond_to?(:application) && Rails.application&.respond_to?(:executor)
          Rails.application.executor.wrap { sample(worker) }
        else
          sample(worker)
        end
      rescue => error
        if defined?(Rails) && Rails.respond_to?(:error) && Rails.error
          Rails.error.report(error, handled: true, context: {component: "railsgauge"})
        end
      end
    end
  end
end
