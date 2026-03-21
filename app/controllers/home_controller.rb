# frozen_string_literal: true

class HomeController < ApplicationController
  def index
    render json: {
      name: "Mini SERP API",
      version: "0.1.0",
      endpoints: {
        "GET /search?q=query"          => "Synchronous search (returns results immediately)",
        "POST /search/async?q=query"   => "Async search (returns job_id to poll)",
        "GET /search/result/:job_id"   => "Fetch async job results",
        "GET /up"                       => "Health check"
      },
      strategies: %w[mechanize ferrum],
      params: {
        q:        "Search query (required)",
        num:      "Number of results (1-50, default: 10)",
        lang:     "Language code (default: en)",
        strategy: "Scraping strategy: mechanize (default) or ferrum (headless Chrome)"
      }
    }
  end
end
