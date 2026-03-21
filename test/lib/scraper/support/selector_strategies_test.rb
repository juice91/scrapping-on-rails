# frozen_string_literal: true

require "minitest/autorun"
require "nokogiri"
require_relative "../../../../lib/scraper/support/selector_strategies"

class SelectorStrategiesTest < Minitest::Test
  def test_parses_div_g_standard
    html = <<~HTML
      <html><body>
        <div id="search">
          <div class="g">
            <a href="https://example.com"><h3>Example</h3></a>
            <div class="VwiC3b">A snippet</div>
          </div>
        </div>
      </body></html>
    HTML

    doc = Nokogiri::HTML(html)
    result = Scraper::Support::SelectorStrategies.parse(doc)

    assert_equal "div_g_standard", result[:strategy_used]
    assert_equal 1, result[:results].size
    assert_equal "Example", result[:results][0][:title]
    assert_equal "https://example.com", result[:results][0][:url]
    assert_equal "A snippet", result[:results][0][:snippet]
  end

  def test_parses_rso_container_fallback
    html = <<~HTML
      <html><body>
        <div id="rso">
          <div>
            <a href="https://example.com"><h3>RSO Result</h3></a>
            <div class="VwiC3b">RSO snippet</div>
          </div>
        </div>
      </body></html>
    HTML

    doc = Nokogiri::HTML(html)
    result = Scraper::Support::SelectorStrategies.parse(doc)

    assert_equal "rso_container", result[:strategy_used]
    assert_equal 1, result[:results].size
    assert_equal "RSO Result", result[:results][0][:title]
  end

  def test_returns_none_when_no_strategy_matches
    html = "<html><body><p>Nothing here</p></body></html>"
    doc = Nokogiri::HTML(html)
    result = Scraper::Support::SelectorStrategies.parse(doc)

    assert_equal "none", result[:strategy_used]
    assert_empty result[:results]
  end

  def test_skips_search_links
    html = <<~HTML
      <html><body>
        <div class="g">
          <a href="/search?q=related"><h3>Related Search</h3></a>
        </div>
        <div class="g">
          <a href="https://real.com"><h3>Real Result</h3></a>
          <div class="VwiC3b">Real snippet</div>
        </div>
      </body></html>
    HTML

    doc = Nokogiri::HTML(html)
    result = Scraper::Support::SelectorStrategies.parse(doc)

    assert_equal 1, result[:results].size
    assert_equal "Real Result", result[:results][0][:title]
  end

  def test_cleans_google_redirect_urls
    html = <<~HTML
      <html><body>
        <div class="g">
          <a href="/url?q=https://target.com&sa=U"><h3>Redirected</h3></a>
          <div class="VwiC3b">Snippet</div>
        </div>
      </body></html>
    HTML

    doc = Nokogiri::HTML(html)
    result = Scraper::Support::SelectorStrategies.parse(doc)

    assert_equal "https://target.com", result[:results][0][:url]
  end

  def test_handles_multiple_results
    html = <<~HTML
      <html><body>
        <div class="g">
          <a href="https://one.com"><h3>One</h3></a>
          <div class="VwiC3b">First</div>
        </div>
        <div class="g">
          <a href="https://two.com"><h3>Two</h3></a>
          <div class="VwiC3b">Second</div>
        </div>
        <div class="g">
          <a href="https://three.com"><h3>Three</h3></a>
          <div class="VwiC3b">Third</div>
        </div>
      </body></html>
    HTML

    doc = Nokogiri::HTML(html)
    result = Scraper::Support::SelectorStrategies.parse(doc)

    assert_equal 3, result[:results].size
    assert_equal %w[One Two Three], result[:results].map { |r| r[:title] }
  end
end
