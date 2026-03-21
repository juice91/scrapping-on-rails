# frozen_string_literal: true

class SearchController < ApplicationController
  # GET /search?q=xxx&num=10&lang=en&strategy=mechanize
  # Synchronous search — returns results immediately
  def index
    return render_missing_query unless query_present?

    service = SearchService.new(
      params[:q],
      num_results: (params[:num] || 10).to_i.clamp(1, 50),
      lang: params[:lang] || "en",
      strategy: allowed_strategy
    )
    result = service.call

    render json: result, status: result[:error] ? :service_unavailable : :ok
  end

  # POST /search/async?q=xxx
  # Async search — enqueues a Sidekiq job, returns job_id
  def create_async
    return render_missing_query unless query_present?

    service = SearchService.new(
      params[:q],
      num_results: (params[:num] || 10).to_i.clamp(1, 50),
      lang: params[:lang] || "en",
      strategy: allowed_strategy
    )
    result = service.call_async

    render json: result, status: :accepted
  end

  # GET /search/result/:job_id
  # Poll for async job results
  def show_result
    raw = Rails.cache.read("job_result:#{params[:job_id]}")
    if raw
      render json: JSON.parse(raw, symbolize_names: true)
    else
      render json: { status: "processing" }, status: :accepted
    end
  end

  private

  def query_present?
    params[:q].present?
  end

  def render_missing_query
    render json: { error: "Missing required parameter: q" }, status: :bad_request
  end

  def allowed_strategy
    %w[mechanize ferrum].include?(params[:strategy]) ? params[:strategy].to_sym : :mechanize
  end
end
