# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../lib/scraper/google_search"

class GoogleSearchTest < Minitest::Test
  def test_initializes_with_defaults
    scraper = Scraper::GoogleSearch.new("test query")
    assert_equal "test query", scraper.query
    assert_equal 10, scraper.num_results
    assert_equal "en", scraper.lang
  end

  def test_initializes_with_custom_params
    scraper = Scraper::GoogleSearch.new("foo", num_results: 5, lang: "ja")
    assert_equal "foo", scraper.query
    assert_equal 5, scraper.num_results
    assert_equal "ja", scraper.lang
  end

  def test_clean_url_handles_google_redirect
    scraper = Scraper::GoogleSearch.new("test")
    url = scraper.send(:clean_url, "/url?q=https://example.com&sa=U")
    assert_equal "https://example.com", url
  end

  def test_clean_url_handles_direct_urls
    scraper = Scraper::GoogleSearch.new("test")
    url = scraper.send(:clean_url, "https://example.com")
    assert_equal "https://example.com", url
  end

  def test_parse_results_returns_structured_hash
    scraper = Scraper::GoogleSearch.new("test")
    html = <<~HTML
      <html><body>
        <div id="search">
          <div class="g">
            <a href="https://example.com"><h3>Example Title</h3></a>
            <div class="VwiC3b">Example snippet text</div>
          </div>
          <div class="g">
            <a href="https://other.com"><h3>Other Title</h3></a>
            <div class="VwiC3b">Other snippet</div>
          </div>
        </div>
      </body></html>
    HTML

    page = Struct.new(:parser).new(Nokogiri::HTML(html))

    result = scraper.send(:parse_results, page)
    assert_equal "test", result[:query]
    assert_equal 2, result[:result_count]
    assert_equal "Example Title", result[:results][0][:title]
    assert_equal "https://example.com", result[:results][0][:url]
    assert_equal "Example snippet text", result[:results][0][:snippet]
  end
end
