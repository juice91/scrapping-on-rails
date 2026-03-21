# frozen_string_literal: true

require "mechanize"
require "uri"
require_relative "support/proxy_pool"
require_relative "support/health_monitor"
require_relative "support/selector_strategies"

module Scraper
  # Google Search scraper using Mechanize + Nokogiri.
  # Supports proxy rotation, multiple selector fallbacks, and health monitoring.
  class GoogleSearch
    GOOGLE_SEARCH_URL = "https://www.google.com/search"

    DEFAULT_HEADERS = {
      "Accept" => "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
      "Accept-Language" => "en-US,en;q=0.9",
      "Accept-Encoding" => "gzip, deflate, br"
    }.freeze

    USER_AGENTS = [
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
      "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:121.0) Gecko/20100101 Firefox/121.0",
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.2 Safari/605.1.15"
    ].freeze

    attr_reader :query, :num_results, :lang

    def initialize(query, num_results: 10, lang: "en", proxy_pool: nil)
      @query = query
      @num_results = num_results
      @lang = lang
      @proxy_pool = proxy_pool
    end

    def search
      proxy_url = @proxy_pool&.next
      agent = build_agent(proxy_url)
      page = fetch_page(agent)
      result = parse_results(page)

      # Report to health monitor
      monitor.record_search(
        query: query,
        result_count: result[:result_count],
        strategy: :mechanize
      )
      @proxy_pool&.report_success(proxy_url)

      result
    rescue Mechanize::ResponseCodeError => e
      @proxy_pool&.report_failure(proxy_url)
      error_result = { error: "HTTP #{e.response_code}: Google blocked the request", results: [] }
      monitor.record_search(query: query, result_count: 0, error: error_result[:error], strategy: :mechanize)
      error_result
    rescue StandardError => e
      @proxy_pool&.report_failure(proxy_url)
      error_result = { error: e.message, results: [] }
      monitor.record_search(query: query, result_count: 0, error: e.message, strategy: :mechanize)
      error_result
    end

    private

    def monitor
      Support::HealthMonitor.instance
    end

    def build_agent(proxy_url = nil)
      agent = Mechanize.new
      agent.user_agent = USER_AGENTS.sample
      DEFAULT_HEADERS.each { |k, v| agent.request_headers[k] = v }
      agent.follow_meta_refresh = true
      agent.redirect_ok = true

      if proxy_url
        uri = URI.parse(proxy_url)
        agent.set_proxy(uri.host, uri.port, uri.user, uri.password)
      end

      agent
    end

    def fetch_page(agent)
      params = {
        q: query,
        num: num_results,
        hl: lang,
        gl: "us"
      }
      url = "#{GOOGLE_SEARCH_URL}?#{URI.encode_www_form(params)}"
      agent.get(url)
    end

    def parse_results(page)
      doc = page.parser
      parsed = Support::SelectorStrategies.parse(doc)

      {
        query: query,
        result_count: parsed[:results].size,
        strategy_used: parsed[:strategy_used],
        results: parsed[:results]
      }
    end

    def clean_url(href)
      if href.start_with?("/url?")
        uri = URI.parse("https://www.google.com#{href}")
        params = URI.decode_www_form(uri.query || "").to_h
        params["q"] || params["url"] || href
      else
        href
      end
    rescue URI::InvalidURIError
      href
    end
  end
end
