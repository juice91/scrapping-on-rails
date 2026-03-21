# frozen_string_literal: true

require "time"

module Scraper
  module Support
    # Tracks scraping health metrics and detects anomalies.
    #
    # Monitors:
    # - Empty result rate (parser might be broken)
    # - Error rate (IP might be banned)
    # - Average result count (sudden drops = selector breakage)
    #
    # Usage:
    #   monitor = HealthMonitor.instance
    #   monitor.record_search(query: "test", result_count: 10, error: nil)
    #   monitor.healthy?  # => true/false
    #   monitor.report    # => { ... }
    class HealthMonitor
      WINDOW_SIZE = 100          # rolling window of last N searches
      EMPTY_RATE_THRESHOLD = 0.5 # alert if >50% searches return empty
      ERROR_RATE_THRESHOLD = 0.3 # alert if >30% searches error
      MIN_AVG_RESULTS = 2.0     # alert if avg results drops below this

      Entry = Struct.new(:query, :result_count, :error, :timestamp, :strategy, keyword_init: true)

      def self.instance
        @instance ||= new
      end

      def initialize
        @entries = []
        @mutex = Mutex.new
        @alerts = []
      end

      def record_search(query:, result_count:, error: nil, strategy: :mechanize)
        @mutex.synchronize do
          @entries << Entry.new(
            query: query,
            result_count: result_count,
            error: error,
            timestamp: Time.now,
            strategy: strategy
          )
          # Keep only the rolling window
          @entries.shift if @entries.size > WINDOW_SIZE

          check_health
        end
      end

      def healthy?
        @mutex.synchronize do
          @alerts.empty?
        end
      end

      def report
        @mutex.synchronize do
          return { status: "no_data", message: "Not enough data" } if @entries.size < 5

          total = @entries.size
          errors = @entries.count { |e| e.error }
          empties = @entries.count { |e| e.error.nil? && e.result_count == 0 }
          successful = @entries.reject { |e| e.error }
          avg_results = successful.empty? ? 0 : successful.sum(&:result_count).to_f / successful.size

          {
            status: @alerts.empty? ? "healthy" : "unhealthy",
            alerts: @alerts.dup,
            metrics: {
              total_searches: total,
              error_count: errors,
              error_rate: (errors.to_f / total).round(3),
              empty_count: empties,
              empty_rate: (empties.to_f / total).round(3),
              avg_results: avg_results.round(1),
              window_start: @entries.first&.timestamp&.iso8601,
              window_end: @entries.last&.timestamp&.iso8601
            },
            by_strategy: group_by_strategy
          }
        end
      end

      # Reset for testing
      def reset!
        @mutex.synchronize do
          @entries.clear
          @alerts.clear
        end
      end

      private

      def check_health
        @alerts = []
        return if @entries.size < 5

        total = @entries.size.to_f
        error_rate = @entries.count { |e| e.error } / total
        successful = @entries.reject { |e| e.error }
        empty_rate = successful.empty? ? 0 : successful.count { |e| e.result_count == 0 } / successful.size.to_f
        avg_results = successful.empty? ? 0 : successful.sum(&:result_count).to_f / successful.size

        if error_rate > ERROR_RATE_THRESHOLD
          @alerts << {
            type: "high_error_rate",
            severity: "critical",
            message: "Error rate #{(error_rate * 100).round(1)}% exceeds threshold (#{(ERROR_RATE_THRESHOLD * 100).round(0)}%). IPs may be banned or Google is blocking requests.",
            value: error_rate.round(3)
          }
        end

        if empty_rate > EMPTY_RATE_THRESHOLD
          @alerts << {
            type: "high_empty_rate",
            severity: "critical",
            message: "Empty result rate #{(empty_rate * 100).round(1)}% exceeds threshold (#{(EMPTY_RATE_THRESHOLD * 100).round(0)}%). CSS selectors may be broken — Google might have changed their HTML structure.",
            value: empty_rate.round(3)
          }
        end

        if avg_results > 0 && avg_results < MIN_AVG_RESULTS
          @alerts << {
            type: "low_avg_results",
            severity: "warning",
            message: "Average result count #{avg_results.round(1)} is below threshold (#{MIN_AVG_RESULTS}). Parser may be partially broken.",
            value: avg_results.round(1)
          }
        end

        log_alerts unless @alerts.empty?
      end

      def group_by_strategy
        grouped = @entries.group_by(&:strategy)
        grouped.transform_values do |entries|
          total = entries.size
          errors = entries.count { |e| e.error }
          successful = entries.reject { |e| e.error }
          {
            total: total,
            errors: errors,
            avg_results: successful.empty? ? 0 : (successful.sum(&:result_count).to_f / successful.size).round(1)
          }
        end
      end

      def log_alerts
        @alerts.each do |alert|
          if defined?(Rails)
            Rails.logger.warn("[SERP Health] #{alert[:severity].upcase}: #{alert[:message]}")
          else
            warn "[SERP Health] #{alert[:severity].upcase}: #{alert[:message]}"
          end
        end
      end
    end
  end
end
