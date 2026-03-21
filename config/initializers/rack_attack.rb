# frozen_string_literal: true

# Rate limiting for the SERP API
class Rack::Attack
  # Limit search requests to 10 per minute per IP
  throttle("search/ip", limit: 10, period: 60) do |req|
    req.ip if req.path.start_with?("/search")
  end

  # Return a JSON response for throttled requests
  self.throttled_responder = lambda do |_env|
    [
      429,
      { "Content-Type" => "application/json" },
      [{ error: "Rate limit exceeded. Try again in a minute." }.to_json]
    ]
  end
end
