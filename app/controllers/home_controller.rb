# frozen_string_literal: true

class HomeController < ApplicationController
  def index
    render json: {
      name: "Mini SERP API",
      version: "0.2.0",
      endpoints: {
        "GET /search?q=query"          => "Synchronous search (returns results immediately)",
        "POST /search/async?q=query"   => "Async search (returns job_id to poll)",
        "GET /search/result/:job_id"   => "Fetch async job results",
        "GET /health"                  => "Scraper health metrics & anomaly alerts",
        "GET /up"                      => "Rails health check"
      },
      strategies: %w[mechanize ferrum],
      params: {
        q:        "Search query (required)",
        num:      "Number of results (1-50, default: 10)",
        lang:     "Language code (default: en)",
        strategy: "Scraping strategy: mechanize (default) or ferrum (headless Chrome)"
      },
      production_features: [
        "Proxy rotation with exponential backoff on failures (SCRAPER_PROXIES env)",
        "Multiple CSS selector fallback strategies (Google changes HTML frequently)",
        "Health monitoring with anomaly detection (empty rate, error rate alerts)",
        "Browser pool for Ferrum (memory management, max concurrent browsers)",
        "Rack::Attack rate limiting (10 req/min/IP)",
        "Redis/memory cache with 1-hour TTL"
      ]
    }
  end
end
