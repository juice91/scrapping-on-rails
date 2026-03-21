# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../../lib/scraper/support/proxy_pool"

class ProxyPoolTest < Minitest::Test
  def setup
    @pool = Scraper::Support::ProxyPool.new(proxy_urls: [
      "http://user:pass@proxy1.example.com:8080",
      "http://user:pass@proxy2.example.com:8080",
      "http://user:pass@proxy3.example.com:8080"
    ])
  end

  def test_returns_proxies_in_rotation
    first = @pool.next
    second = @pool.next
    third = @pool.next
    fourth = @pool.next

    assert_includes @pool.proxies.map(&:url), first
    assert_includes @pool.proxies.map(&:url), second
    # After 3 proxies, should cycle back
    assert_equal first, fourth
  end

  def test_returns_nil_when_empty
    pool = Scraper::Support::ProxyPool.new(proxy_urls: [])
    assert_nil pool.next
  end

  def test_bans_proxy_on_failure
    proxy = @pool.next
    @pool.report_failure(proxy)

    # The banned proxy should not be returned while banned
    available = 10.times.map { @pool.next }.uniq
    refute_includes available, proxy
  end

  def test_resets_proxy_on_success
    proxy = @pool.next
    @pool.report_failure(proxy)
    @pool.report_success(proxy)

    # Should be available again
    available = 10.times.map { @pool.next }.compact.uniq
    assert_includes available, proxy
  end

  def test_stats_masks_password
    stats = @pool.stats
    assert_equal 3, stats[:total]
    assert_equal 3, stats[:available]

    stats[:proxies].each do |p|
      assert_includes p[:url], ":***@"
      refute_includes p[:url], "pass"
    end
  end

  def test_returns_nil_when_all_banned
    3.times do
      proxy = @pool.next
      @pool.report_failure(proxy)
    end

    assert_nil @pool.next
    assert_equal 3, @pool.stats[:banned]
  end
end
