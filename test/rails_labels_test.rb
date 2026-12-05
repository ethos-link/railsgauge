# frozen_string_literal: true

require "test_helper"
require "yabeda/rails"

class RailsLabelsTest < Minitest::Test
  def setup
    reset_observability!
    @dir = Dir.mktmpdir("railsgauge-labels-")
    setup_yabeda_with_store(@dir)
    Railsgauge::RailsLabels.install!
    Yabeda::Rails.install!
    Yabeda.configure!
  end

  def teardown
    reset_observability!
    FileUtils.rm_rf(@dir) if @dir && Dir.exist?(@dir)
  end

  def test_bounds_unrecognized_format_and_method_and_normalizes_controller
    event = Yabeda::Rails::Event.new(
      "process_action.action_controller",
      0.0,
      0.1,
      "id-1",
      {
        controller: "ReviewsController",
        action: "index",
        status: 200,
        format: "weird_scanner_probe",
        method: "PROPFIND",
        params: {"controller" => "reviews"}
      }
    )

    labels = event.labels
    assert_equal "ReviewsController", labels[:controller]
    assert_equal "index", labels[:action]
    assert_equal 200, labels[:status]
    assert_equal "other", labels[:format]
    assert_equal "other", labels[:method]
  end

  def test_preserves_allowlisted_format_and_method
    event = Yabeda::Rails::Event.new(
      "process_action.action_controller",
      0.0,
      0.1,
      "id-2",
      {
        controller: "ListingsController",
        action: "show",
        status: 200,
        format: :turbo_stream,
        method: "POST",
        params: {"controller" => "listings"}
      }
    )

    labels = event.labels
    assert_equal "ListingsController", labels[:controller]
    assert_equal "turbo_stream", labels[:format]
    assert_equal "post", labels[:method]
  end
end
