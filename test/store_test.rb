# frozen_string_literal: true

require "test_helper"

class StoreTest < Minitest::Test
  def setup
    reset_observability!
  end

  def teardown
    reset_observability!
  end

  def test_prepare_creates_and_reuses_direct_file_store_and_cleans_up_owned_dir
    dir = Railsgauge::Store.prepare!

    assert Dir.exist?(dir)
    assert_equal dir, Railsgauge::Store.prepare!
    assert_instance_of Prometheus::Client::DataStores::DirectFileStore, Prometheus::Client.config.data_store

    Railsgauge::Store.cleanup!
    refute Dir.exist?(dir)
  end

  def test_cleanup_preserves_caller_supplied_directory
    Dir.mktmpdir("railsgauge-external-") do |dir|
      assert_equal dir, Railsgauge::Store.prepare!(directory: dir)
      Railsgauge::Store.cleanup!
      assert Dir.exist?(dir)
    end
  end
end
