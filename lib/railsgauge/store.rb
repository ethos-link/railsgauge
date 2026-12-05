# frozen_string_literal: true

require "fileutils"
require "tmpdir"

module Railsgauge
  module Store
    class << self
      attr_reader :directory

      # Select Prometheus DirectFileStore before any metric is registered so
      # forked Puma workers aggregate counters and histograms cleanly.
      def prepare!(directory: nil)
        return @directory if @directory

        require "cgi"
        require "cgi/core" # prometheus-client 4.2.5 uses CGI.parse on Ruby 4.
        require "yabeda/prometheus"

        target = directory || Dir.mktmpdir("railsgauge-prometheus-")
        @owned = directory.nil?
        @owner_pid = Process.pid
        @directory = target
        Prometheus::Client.config.data_store =
          Prometheus::Client::DataStores::DirectFileStore.new(dir: @directory)
        register_cleanup! if @owned
        @directory
      end

      def cleanup!
        return unless @directory

        path = @directory
        should_remove = @owned && Process.pid == @owner_pid
        @directory = nil
        @owned = false
        @owner_pid = nil
        FileUtils.rm_rf(path) if should_remove && Dir.exist?(path)
      end

      private

      def register_cleanup!
        return if @cleanup_registered

        @cleanup_registered = true
        at_exit { cleanup! }
      end
    end
  end
end
