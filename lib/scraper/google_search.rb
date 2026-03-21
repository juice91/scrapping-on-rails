# frozen_string_literal: true

require "mechanize"
require "uri"

module Scraper
  # Phase 1: Basic Google Search scraper using Mechanize + Nokogiri
  # Fetches Google search results and parses title, URL, and snippet.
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

    def initialize(query, num_results: 10, lang: "en")
      @query = query
      @num_results = num_results
      @lang = lang
    end

    def search
      agent = build_agent
      page = fetch_page(agent)
      parse_results(page)
    rescue Mechanize::ResponseCodeError => e
      { error: "HTTP #{e.response_code}: Google blocked the request", results: [] }
    rescue StandardError => e
      { error: e.message, results: [] }
    end

    private

    def build_agent
      agent = Mechanize.new
      agent.user_agent = USER_AGENTS.sample
      DEFAULT_HEADERS.each { |k, v| agent.request_headers[k] = v }
      agent.follow_meta_refresh = true
      agent.redirect_ok = true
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
      results = []
      doc = page.parser

      # Google organic results are in div#search, each result in a div.g
      doc.css("div.g").each do |result_div|
        title_el = result_div.at_css("h3")
        link_el = result_div.at_css("a[href]")
        snippet_el = result_div.at_css("div[data-sncf], div.VwiC3b, span.st, div[style='-webkit-line-clamp:2']")

        next unless title_el && link_el

        href = link_el["href"]
        next if href.nil? || href.empty? || href.start_with?("/search")

        results << {
          title: title_el.text.strip,
          url: clean_url(href),
          snippet: snippet_el&.text&.strip || ""
        }
      end

      {
        query: query,
        result_count: results.size,
        results: results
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
