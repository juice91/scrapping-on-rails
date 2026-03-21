# frozen_string_literal: true

require "ferrum"
require "uri"

module Scraper
  # Phase 3: Headless Chrome scraper using Ferrum (CDP)
  # Handles Google bot detection via realistic browser fingerprinting.
  class FerrumSearch
    GOOGLE_SEARCH_URL = "https://www.google.com/search"

    USER_AGENTS = [
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
      "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
    ].freeze

    VIEWPORT_SIZES = [
      { width: 1920, height: 1080 },
      { width: 1366, height: 768 },
      { width: 1440, height: 900 },
      { width: 1536, height: 864 }
    ].freeze

    attr_reader :query, :num_results, :lang

    def initialize(query, num_results: 10, lang: "en")
      @query = query
      @num_results = num_results
      @lang = lang
    end

    def search
      browser = build_browser
      navigate_and_search(browser)
    rescue Ferrum::TimeoutError
      { error: "Browser timeout — Google may be blocking headless requests", results: [] }
    rescue Ferrum::StatusError => e
      { error: "HTTP error: #{e.message}", results: [] }
    rescue StandardError => e
      { error: e.message, results: [] }
    ensure
      browser&.quit
    end

    private

    def build_browser
      user_agent = USER_AGENTS.sample
      viewport = VIEWPORT_SIZES.sample

      browser = Ferrum::Browser.new(
        headless: :new,         # use --headless=new for Chrome 109+
        timeout: 15,
        window_size: [viewport[:width], viewport[:height]],
        browser_options: {
          "no-sandbox" => nil,
          "disable-gpu" => nil,
          "disable-dev-shm-usage" => nil,
          "disable-blink-features" => "AutomationControlled"
        }
      )

      # Override navigator.webdriver to avoid detection
      browser.command("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)
        Object.defineProperty(navigator, 'webdriver', { get: () => undefined });
        Object.defineProperty(navigator, 'languages', { get: () => ['en-US', 'en'] });
        Object.defineProperty(navigator, 'plugins', { get: () => [1, 2, 3, 4, 5] });
        // Override Chrome detection signals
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
          const results = [];
          document.querySelectorAll('div.g').forEach(el => {
            const titleEl = el.querySelector('h3');
            const linkEl = el.querySelector('a[href]');
            const snippetEl = el.querySelector('div[data-sncf], div.VwiC3b, span.st');

            if (titleEl && linkEl) {
              const href = linkEl.getAttribute('href');
              if (href && !href.startsWith('/search')) {
                results.push({
                  title: titleEl.textContent.trim(),
                  url: href,
                  snippet: snippetEl ? snippetEl.textContent.trim() : ''
                });
              }
            }
          });
          return results;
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
