# frozen_string_literal: true

require "rails/railtie"

module Railsgauge
  class Railtie < ::Rails::Railtie
    initializer "railsgauge.install", after: :load_config_initializers do
      Railsgauge.install! if Railsgauge.enabled?
    end

    config.after_initialize do
      if Railsgauge.enabled? && defined?(Yabeda) && !Yabeda.configured?
        Yabeda.configure!
      end
    end
  end
end
