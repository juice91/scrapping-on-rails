# frozen_string_literal: true

# Orchestrates search: checks cache, delegates to scraper, caches results.
class SearchService
  CACHE_TTL = 1.hour
  CACHE_PREFIX = "serp:"

  def initialize(query, num_results: 10, lang: "en", strategy: :mechanize)
    @query = query.strip
    @num_results = num_results
    @lang = lang
    @strategy = strategy
  end

  def call
    cached = read_cache
    return cached.merge(cached: true) if cached

    result = perform_search
    write_cache(result) unless result[:error]
    result.merge(cached: false)
  end

  # Async version: enqueues a Sidekiq job and returns a job ID
  def call_async
    cached = read_cache
    return { cached: true, status: "ready", data: cached } if cached

    job_id = SearchJob.perform_async(@query, @num_results, @lang, @strategy.to_s)
    { cached: false, status: "processing", job_id: job_id }
  end

  private

  def perform_search
    case @strategy
    when :ferrum
      require_relative "../../lib/scraper/ferrum_search"
      Scraper::FerrumSearch.new(@query, num_results: @num_results, lang: @lang).search
    else
      require_relative "../../lib/scraper/google_search"
      Scraper::GoogleSearch.new(@query, num_results: @num_results, lang: @lang).search
    end
  end

  def cache_key
    "#{CACHE_PREFIX}#{Digest::SHA256.hexdigest("#{@query}:#{@num_results}:#{@lang}")}"
  end

  def read_cache
    raw = Rails.cache.read(cache_key)
    return nil unless raw
    JSON.parse(raw, symbolize_names: true)
  rescue JSON::ParserError
    nil
  end

  def write_cache(result)
    Rails.cache.write(cache_key, result.to_json, expires_in: CACHE_TTL)
  end
end
