Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # SERP API routes
  get  "search",            to: "search#index"
  post "search/async",      to: "search#create_async"
  get  "search/result/:job_id", to: "search#show_result"

  # Scraper health monitoring
  get "health", to: "health#index"

  root "home#index"
end
