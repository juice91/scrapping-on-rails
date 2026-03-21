# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../../lib/scraper/support/health_monitor"

class HealthMonitorTest < Minitest::Test
  def setup
    @monitor = Scraper::Support::HealthMonitor.new
  end

  def test_healthy_with_good_results
    10.times do |i|
      @monitor.record_search(query: "test #{i}", result_count: 10)
    end

    assert @monitor.healthy?
    report = @monitor.report
    assert_equal "healthy", report[:status]
    assert_empty report[:alerts]
  end

  def test_detects_high_error_rate
    10.times do |i|
      @monitor.record_search(query: "test #{i}", result_count: 0, error: "blocked")
    end

    refute @monitor.healthy?
    report = @monitor.report
    assert_equal "unhealthy", report[:status]
    alert_types = report[:alerts].map { |a| a[:type] }
    assert_includes alert_types, "high_error_rate"
  end

  def test_detects_high_empty_rate
    10.times do |i|
      @monitor.record_search(query: "test #{i}", result_count: 0)
    end

    refute @monitor.healthy?
    report = @monitor.report
    alert_types = report[:alerts].map { |a| a[:type] }
    assert_includes alert_types, "high_empty_rate"
  end

  def test_detects_low_avg_results
    10.times do |i|
      @monitor.record_search(query: "test #{i}", result_count: 1)
    end

    report = @monitor.report
    alert_types = report[:alerts].map { |a| a[:type] }
    assert_includes alert_types, "low_avg_results"
  end

  def test_not_enough_data
    2.times do |i|
      @monitor.record_search(query: "test #{i}", result_count: 0, error: "fail")
    end

    # Less than 5 entries — should still be "healthy" (no alerts triggered)
    assert @monitor.healthy?
    report = @monitor.report
    assert_equal "no_data", report[:status]
  end

  def test_groups_by_strategy
    5.times { |i| @monitor.record_search(query: "test #{i}", result_count: 10, strategy: :mechanize) }
    5.times { |i| @monitor.record_search(query: "test #{i}", result_count: 5, strategy: :ferrum) }

    report = @monitor.report
    assert_equal 5, report[:by_strategy][:mechanize][:total]
    assert_equal 10.0, report[:by_strategy][:mechanize][:avg_results]
    assert_equal 5, report[:by_strategy][:ferrum][:total]
    assert_equal 5.0, report[:by_strategy][:ferrum][:avg_results]
  end

  def test_rolling_window
    # Fill beyond window
    150.times do |i|
      @monitor.record_search(query: "test #{i}", result_count: 10)
    end

    report = @monitor.report
    assert_equal 100, report[:metrics][:total_searches]
  end
end
