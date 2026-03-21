# frozen_string_literal: true

module Scraper
  module Support
    # Manages proxy rotation for scraping requests.
    # Tracks banned/slow proxies and rotates automatically.
    #
    # Usage:
    #   pool = ProxyPool.new
    #   proxy = pool.next  # => "http://user:pass@proxy1:8080" or nil
    #   pool.report_failure(proxy)  # mark as temporarily banned
    #
    # Configure proxies via SCRAPER_PROXIES env var (comma-separated)
    # or pass them directly.
    class ProxyPool
      BAN_DURATION = 300 # seconds before retrying a failed proxy

      Proxy = Struct.new(:url, :failures, :banned_until, keyword_init: true) do
        def available?
          banned_until.nil? || Time.now > banned_until
        end

        def ban!
          self.failures = (failures || 0) + 1
          # Exponential backoff: 5min, 10min, 20min, 40min...
          duration = BAN_DURATION * (2**([ failures - 1, 5 ].min))
          self.banned_until = Time.now + duration
        end

        def reset!
          self.failures = 0
          self.banned_until = nil
        end
      end

      attr_reader :proxies

      def initialize(proxy_urls: nil)
        urls = proxy_urls || ENV.fetch("SCRAPER_PROXIES", "").split(",").map(&:strip).reject(&:empty?)
        @proxies = urls.map { |u| Proxy.new(url: u, failures: 0, banned_until: nil) }
        @index = 0
        @mutex = Mutex.new
      end

      # Returns next available proxy URL, or nil if no proxies configured/available
      def next
        return nil if proxies.empty?

        @mutex.synchronize do
          available = proxies.select(&:available?)
          return nil if available.empty?

          proxy = available[@index % available.size]
          @index += 1
          proxy.url
        end
      end

      def report_success(proxy_url)
        return if proxy_url.nil?

        @mutex.synchronize do
          proxy = find(proxy_url)
          proxy&.reset!
        end
      end

      def report_failure(proxy_url)
        return if proxy_url.nil?

        @mutex.synchronize do
          proxy = find(proxy_url)
          proxy&.ban!
        end
      end

      def stats
        @mutex.synchronize do
          {
            total: proxies.size,
            available: proxies.count(&:available?),
            banned: proxies.reject(&:available?).size,
            proxies: proxies.map { |p|
              { url: p.url.gsub(/:[^:@]+@/, ":***@"), available: p.available?, failures: p.failures }
            }
          }
        end
      end

      private

      def find(url)
        proxies.find { |p| p.url == url }
      end
    end
  end
end
