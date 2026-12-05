# frozen_string_literal: true

module Railsgauge
  # Bounds client-controlled yabeda-rails labels (format, method) to prevent
  # unbounded Prometheus label cardinality and normalizes controller naming.
  module RailsLabels
    def self.install!
      return if Yabeda::Rails::Event.ancestors.include?(self)

      Yabeda::Rails::Event.prepend(self)
    end

    def labels
      values = super
      config = Railsgauge.configuration
      format = values[:format].to_s
      method = values[:method].to_s
      values.merge(
        controller: payload[:controller].to_s,
        format: config.allowed_formats.include?(format) ? format : "other",
        method: config.allowed_methods.include?(method) ? method : "other"
      )
    end
  end
end
