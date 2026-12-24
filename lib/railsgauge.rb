# frozen_string_literal: true

require_relative "railsgauge/version"
require_relative "railsgauge/configuration"
require_relative "railsgauge/store"
require_relative "railsgauge/rails_labels"
require_relative "railsgauge/pools"
require_relative "railsgauge/puma"
require_relative "railsgauge/collectors/database"
require_relative "railsgauge/collectors/cache"
require_relative "railsgauge/collectors/active_job"
require_relative "railsgauge/collectors/good_job"
require_relative "railsgauge/collectors/solid_queue"
require_relative "railsgauge/railtie"

module Railsgauge
  class << self
    attr_writer :clustered

    def configuration
      @configuration ||= Configuration.new
    end

    def configure
      yield configuration
      configuration
    end

    def enabled?
      @verification == true || configuration.enabled?
    end

    def enable_for_verification!
      raise "Verification must not run in production" if configuration.production?

      @verification = true
    end

    def clustered?
      @clustered == true
    end

    def prepare_store!
      Store.prepare!(directory: configuration.store_directory)
    end

    def install!
      return false unless enabled?
      return true if @installed

      prepare_store!
      require "yabeda/prometheus"
      Yabeda.register_adapter(:prometheus, Yabeda::Prometheus::Adapter.new) unless Yabeda.adapters[:prometheus]
      install_rails_metrics! if should_install_rails_metrics?
      Collectors::Database.install!
      Collectors::Cache.install!
      Collectors::ActiveJob.install!
      install_queue_gauges! if configuration.collect_queue_gauges?
      @installed = true
    end

    def configure_puma(dsl)
      Puma.configure(dsl)
    end

    def start_job_server!(bind: nil, port: nil)
      Puma.start_job_server!(bind: bind, port: port)
    end

    def web_server?
      (defined?(Rails) && Rails.const_defined?(:Server)) ||
        Object.const_defined?("Puma::CLI") ||
        Object.const_defined?("Unicorn::Launcher") ||
        Object.const_defined?("PhusionPassenger")
    end

    def reset!
      Pools.stop
      Collectors::Database.uninstall!
      Collectors::Cache.uninstall!
      Collectors::ActiveJob.uninstall!
      Collectors::GoodJob.uninstall!
      Collectors::SolidQueue.uninstall!
      Store.cleanup!
      @configuration = Configuration.new
      @verification = false
      @clustered = false
      @installed = false
    end

    private

    def should_install_rails_metrics?
      return configuration.install_rails_metrics == true unless configuration.install_rails_metrics.nil?

      web_server?
    end

    def install_rails_metrics!
      require "yabeda/rails"
      RailsLabels.install!
      Yabeda::Rails.install!
    end

    def install_queue_gauges!
      case configuration.resolved_job_backend
      when :good_job
        Collectors::GoodJob.install!
      when :solid_queue
        Collectors::SolidQueue.install!
      end
    end
  end
end
