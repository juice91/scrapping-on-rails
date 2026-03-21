# frozen_string_literal: true

class HealthController < ApplicationController
  # GET /health
  # Returns scraper health metrics and anomaly alerts
  def index
    monitor = Scraper::Support::HealthMonitor.instance
    report = monitor.report

    status = report[:status] == "unhealthy" ? :service_unavailable : :ok
    render json: report, status: status
  end
end
