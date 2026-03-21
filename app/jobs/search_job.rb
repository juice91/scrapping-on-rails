# frozen_string_literal: true

class SearchJob
  include Sidekiq::Job

  sidekiq_options queue: :default, retry: 2

  def perform(query, num_results, lang, strategy)
    service = SearchService.new(
      query,
      num_results: num_results,
      lang: lang,
      strategy: strategy.to_sym
    )
    result = service.call

    # Store the result keyed by job ID so the client can poll for it
    cache_key = "job_result:#{jid}"
    Rails.cache.write(cache_key, result.to_json, expires_in: 10.minutes)
  end
end
