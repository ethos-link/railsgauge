# frozen_string_literal: true

module Railsgauge
  class Configuration
    DEFAULT_PORT = 9394
    DEFAULT_POOL_SAMPLE_INTERVAL = 15
    DEFAULT_FORMATS = %w[html json xml text js turbo_stream */*].freeze
    DEFAULT_METHODS = %w[get head post put patch delete options trace connect].freeze
    VALID_BACKENDS = %i[auto good_job solid_queue none].freeze

    attr_accessor :enabled, :bind, :collect_queue_gauges, :store_directory,
      :install_rails_metrics, :allowed_formats, :allowed_methods
    attr_reader :port, :queues, :job_backend, :pool_sample_interval

    def initialize
      @enabled = nil
      @port = DEFAULT_PORT
      @bind = nil
      @queues = nil
      @job_backend = :auto
      @collect_queue_gauges = nil
      @pool_sample_interval = DEFAULT_POOL_SAMPLE_INTERVAL
      @store_directory = nil
      @install_rails_metrics = nil
      @allowed_formats = DEFAULT_FORMATS.dup
      @allowed_methods = DEFAULT_METHODS.dup
    end

    def port=(value)
      parsed = Integer(value)
      raise ArgumentError, "port must be between 1 and 65535" unless parsed.between?(1, 65535)

      @port = parsed
    end

    def queues=(values)
      if values.nil?
        @queues = nil
      else
        normalized = Array(values).map(&:to_s).reject(&:empty?).uniq
        raise ArgumentError, "queues must contain at least one queue name" if normalized.empty?

        @queues = normalized.freeze
      end
    end

    def job_backend=(value)
      backend = value.to_sym
      raise ArgumentError, "unsupported job_backend: #{value.inspect}" unless VALID_BACKENDS.include?(backend)

      @job_backend = backend
    end

    def pool_sample_interval=(value)
      interval = Float(value)
      raise ArgumentError, "pool_sample_interval must be positive" unless interval.positive?

      @pool_sample_interval = interval
    end

    def enabled?
      return @enabled.call == true if @enabled.respond_to?(:call)
      return @enabled == true unless @enabled.nil?

      production?
    end

    def bind_address
      return @bind.to_s unless @bind.nil? || @bind.to_s.empty?

      production? ? "0.0.0.0" : "127.0.0.1"
    end

    def resolved_job_backend
      return @job_backend unless @job_backend == :auto

      adapter = configured_queue_adapter
      return :good_job if adapter == "good_job"
      return :solid_queue if adapter == "solid_queue"

      if Object.const_defined?("GoodJob::Engine") || Object.const_defined?("GoodJob::Job")
        :good_job
      elsif Object.const_defined?("SolidQueue::Engine") || Object.const_defined?("SolidQueue::ReadyExecution")
        :solid_queue
      else
        :none
      end
    end

    def collect_queue_gauges?
      return @collect_queue_gauges.call == true if @collect_queue_gauges.respond_to?(:call)
      return @collect_queue_gauges == true unless @collect_queue_gauges.nil?

      ENV["SERVICE"] != "job"
    end

    def production?
      defined?(Rails) && Rails.respond_to?(:env) && Rails.env&.production? == true
    end

    private

    def configured_queue_adapter
      return nil unless defined?(Rails) && Rails.respond_to?(:application)

      adapter = Rails.application&.config&.try(:active_job)&.try(:queue_adapter)
      return nil unless adapter

      case adapter
      when Symbol, String
        adapter.to_s
      else
        name = adapter.class.name.to_s
        if name.include?("GoodJob")
          "good_job"
        elsif name.include?("SolidQueue")
          "solid_queue"
        end
      end
    end
  end
end
