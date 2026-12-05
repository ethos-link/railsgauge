# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "simplecov"

SimpleCov.start do
  enable_coverage :branch
  add_filter "/test/"
end

require "minitest/autorun"
require "net/http"
require "socket"
require "tmpdir"
require "railsgauge"

if defined?(Rails) && Rails.root.nil?
  Rails.define_singleton_method(:root) { Pathname.new(File.expand_path("..", __dir__)) }
end

module RailsgaugeTestSupport
  def reset_observability!
    Railsgauge.reset!
    if defined?(ActiveSupport::Notifications)
      ActiveSupport::Notifications.notifier.listeners_for("process_action.action_controller").each do |listener|
        ActiveSupport::Notifications.unsubscribe(listener)
      end
    end
    if defined?(Yabeda)
      Yabeda.reset!
      Yabeda.instance_variable_set(:@configured, false)
    end
    if defined?(Prometheus::Client::Registry)
      Prometheus::Client.instance_variable_set(:@registry, Prometheus::Client::Registry.new)
      if defined?(Yabeda::Prometheus::Adapter)
        Yabeda.register_adapter(:prometheus, Yabeda::Prometheus::Adapter.new) unless Yabeda.adapters[:prometheus]
        Yabeda.adapters[:prometheus].instance_variable_set(:@registry, nil)
      end
    end
  end

  def setup_yabeda_with_store(dir)
    Railsgauge.configure do |config|
      config.enabled = true
      config.store_directory = dir
    end
    Railsgauge.prepare_store!
    require "yabeda/prometheus"
    Yabeda.register_adapter(:prometheus, Yabeda::Prometheus::Adapter.new) unless Yabeda.adapters[:prometheus]
  end
end

Minitest::Test.include(RailsgaugeTestSupport)
