# frozen_string_literal: true

require "ferrum"
require "uri"
require_relative "support/proxy_pool"
require_relative "support/health_monitor"
require_relative "support/browser_pool"

module Scraper
  # Headless Chrome scraper using Ferrum (CDP).
  # Handles Google bot detection via realistic browser fingerprinting.
  # Supports proxy rotation and browser pooling for memory management.
  class FerrumSearch
    GOOGLE_SEARCH_URL = "https://www.google.com/search"

    USER_AGENTS = [
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
      "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
    ].freeze

    VIEWPORT_SIZES = [
      [ 1920, 1080 ],
      [ 1366, 768 ],
      [ 1440, 900 ],
      [ 1536, 864 ]
    ].freeze

    attr_reader :query, :num_results, :lang

    def initialize(query, num_results: 10, lang: "en", proxy_pool: nil, browser_pool: nil)
      @query = query
      @num_results = num_results
      @lang = lang
      @proxy_pool = proxy_pool
      @browser_pool = browser_pool
    end

    def search
      if @browser_pool
        search_with_pool
      else
        search_standalone
      end
    end

    private

    def monitor
      Support::HealthMonitor.instance
    end

    def search_with_pool
      @browser_pool.with_browser do |browser|
        result = navigate_and_search(browser)
        monitor.record_search(query: query, result_count: result[:result_count], strategy: :ferrum)
        result
      end
    rescue StandardError => e
      monitor.record_search(query: query, result_count: 0, error: e.message, strategy: :ferrum)
      { error: e.message, results: [] }
    end

    def search_standalone
      proxy_url = @proxy_pool&.next
      browser = build_browser(proxy_url)
      result = navigate_and_search(browser)

      monitor.record_search(query: query, result_count: result[:result_count], strategy: :ferrum)
      @proxy_pool&.report_success(proxy_url)
      result
    rescue Ferrum::TimeoutError
      @proxy_pool&.report_failure(proxy_url)
      error = "Browser timeout — Google may be blocking headless requests"
      monitor.record_search(query: query, result_count: 0, error: error, strategy: :ferrum)
      { error: error, results: [] }
    rescue Ferrum::StatusError => e
      @proxy_pool&.report_failure(proxy_url)
      error = "HTTP error: #{e.message}"
      monitor.record_search(query: query, result_count: 0, error: error, strategy: :ferrum)
      { error: error, results: [] }
    rescue StandardError => e
      @proxy_pool&.report_failure(proxy_url)
      monitor.record_search(query: query, result_count: 0, error: e.message, strategy: :ferrum)
      { error: e.message, results: [] }
    ensure
      browser&.quit
    end

    def build_browser(proxy_url = nil)
      user_agent = USER_AGENTS.sample
      viewport = VIEWPORT_SIZES.sample

      opts = {
        headless: :new,
        timeout: 15,
        window_size: viewport,
        browser_options: {
          "no-sandbox" => nil,
          "disable-gpu" => nil,
          "disable-dev-shm-usage" => nil,
          "disable-blink-features" => "AutomationControlled"
        }
      }

      if proxy_url
        opts[:browser_options]["proxy-server"] = proxy_url
      end

      browser = Ferrum::Browser.new(**opts)

      # Override navigator.webdriver to avoid detection
      browser.command("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)
        Object.defineProperty(navigator, 'webdriver', { get: () => undefined });
        Object.defineProperty(navigator, 'languages', { get: () => ['en-US', 'en'] });
        Object.defineProperty(navigator, 'plugins', { get: () => [1, 2, 3, 4, 5] });
        window.chrome = { runtime: {} };
      JS

      # Set user-agent via CDP
      browser.command("Network.setUserAgentOverride", userAgent: user_agent)

      browser
    end

    def navigate_and_search(browser)
      params = { q: query, num: num_results, hl: lang, gl: "us" }
      url = "#{GOOGLE_SEARCH_URL}?#{URI.encode_www_form(params)}"

      # Random delay before navigating (1-3 seconds)
      sleep(rand(1.0..3.0))

      browser.go_to(url)

      # Wait for search results to load
      browser.network.wait_for_idle(timeout: 10)

      # Additional wait for dynamic content
      sleep(rand(0.5..1.5))

      parse_results(browser)
    end

    def parse_results(browser)
      results = browser.evaluate(<<~JS)
        (() => {
          const strategies = [
            // Strategy 1: standard div.g
            () => {
              const results = [];
              document.querySelectorAll('div.g').forEach(el => {
                const titleEl = el.querySelector('h3');
                const linkEl = el.querySelector('a[href]');
                const snippetEl = el.querySelector('div[data-sncf], div.VwiC3b, span.st');
                if (titleEl && linkEl) {
                  const href = linkEl.getAttribute('href');
                  if (href && !href.startsWith('/search')) {
                    results.push({ title: titleEl.textContent.trim(), url: href, snippet: snippetEl ? snippetEl.textContent.trim() : '' });
                  }
                }
              });
              return results;
            },
            // Strategy 2: data-sokoban-container
            () => {
              const results = [];
              document.querySelectorAll('div[data-sokoban-container]').forEach(el => {
                const titleEl = el.querySelector('h3');
                const linkEl = el.querySelector('a[href][data-ved]');
                const snippetEl = el.querySelector('div[data-sncf], div.VwiC3b');
                if (titleEl && linkEl) {
                  const href = linkEl.getAttribute('href');
                  if (href && !href.startsWith('/search')) {
                    results.push({ title: titleEl.textContent.trim(), url: href, snippet: snippetEl ? snippetEl.textContent.trim() : '' });
                  }
                }
              });
              return results;
            },
            // Strategy 3: #rso direct children
            () => {
              const results = [];
              document.querySelectorAll('#rso > div').forEach(el => {
                const titleEl = el.querySelector('h3');
                const linkEl = el.querySelector('a[href]');
                const snippetEl = el.querySelector('div.VwiC3b, span.st');
                if (titleEl && linkEl) {
                  const href = linkEl.getAttribute('href');
                  if (href && !href.startsWith('/search')) {
                    results.push({ title: titleEl.textContent.trim(), url: href, snippet: snippetEl ? snippetEl.textContent.trim() : '' });
                  }
                }
              });
              return results;
            }
          ];

          for (const strategy of strategies) {
            const results = strategy();
            if (results.length > 0) return results;
          }
          return [];
        })()
      JS

      {
        query: query,
        result_count: results.size,
        strategy: "ferrum",
        results: results.map { |r| r.transform_keys(&:to_sym) }
      }
    end
  end
end
