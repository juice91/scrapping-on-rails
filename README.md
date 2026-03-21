# Mini SERP API

A small Rails API that queries Google Search and returns structured JSON results.

## Architecture (3 Phases)

### Phase 1 — Basic Scraping (`lib/scraper/google_search.rb`)
- Mechanize + Nokogiri to fetch and parse Google search results
- Extracts: title, URL, snippet
- Standalone demo: `ruby lib/scraper/standalone_demo.rb "your query"`

### Phase 2 — Rails API + Sidekiq (`app/`)
- **`GET /search?q=xxx`** — synchronous search, returns results immediately
- **`POST /search/async?q=xxx`** — enqueues Sidekiq job, returns `job_id`
- **`GET /search/result/:job_id`** — poll for async results
- Redis/memory cache with 1-hour TTL
- Rack::Attack rate limiting (10 req/min per IP)

### Phase 3 — Anti-Bot with Ferrum (`lib/scraper/ferrum_search.rb`)
- Headless Chrome via Ferrum (CDP)
- Anti-detection: rotated user-agents, randomized viewport, `navigator.webdriver` override
- Random delays between requests
- Use with `?strategy=ferrum`

## Parameters

| Param      | Description                              | Default     |
|------------|------------------------------------------|-------------|
| `q`        | Search query (required)                  | -           |
| `num`      | Number of results (1-50)                 | 10          |
| `lang`     | Language code                            | en          |
| `strategy` | `mechanize` or `ferrum`                  | mechanize   |

## Setup

```bash
bundle install
rails db:create db:migrate  # if using PostgreSQL
rails server
# For async jobs: bundle exec sidekiq
```

## Tests

```bash
ruby test/lib/scraper/google_search_test.rb
```
