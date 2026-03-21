# encoding: utf-8
$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "scraper/support/selector_strategies"
require "scraper/support/health_monitor"
require "scraper/support/proxy_pool"
require "json"
require "nokogiri"

html = <<~HTML
<html>
<body>
<div id="search">
  <div class="g">
    <div class="yuRUbf"><a href="https://www.tripadvisor.com/Restaurants-Taipei-Coffee"><h3>10 Best Coffee Shops in Taipei - TripAdvisor</h3></a></div>
    <div class="VwiC3b">Discover the best coffee shops in Taipei. From specialty pour-over to traditional Taiwanese coffee culture.</div>
  </div>
  <div class="g">
    <div class="yuRUbf"><a href="https://www.eater.com/taipei-coffee-guide"><h3>The Ultimate Taipei Coffee Guide 2026 - Eater</h3></a></div>
    <div class="VwiC3b">Our comprehensive guide to Taipei booming specialty coffee scene. Featuring Fika Fika Cafe, Simple Kaffa.</div>
  </div>
  <div class="g">
    <div class="yuRUbf"><a href="https://www.timeout.com/taipei/restaurants/best-coffee-shops"><h3>15 Best Coffee Shops in Taipei | Time Out</h3></a></div>
    <div class="VwiC3b">The best coffee shops and cafes in Taipei for espresso, cold brew, and latte art.</div>
  </div>
  <div class="g">
    <div class="yuRUbf"><a href="https://simplekaffa.com/about"><h3>Simple Kaffa - World Barista Champion Berg Wu</h3></a></div>
    <div class="VwiC3b">Founded by 2016 World Barista Champion Berg Wu. Taipei most celebrated specialty coffee shop.</div>
  </div>
  <div class="g">
    <div class="yuRUbf"><a href="https://www.lonelyplanet.com/taipei/coffee"><h3>Where to Find the Best Coffee in Taipei - Lonely Planet</h3></a></div>
    <div class="VwiC3b">Taipei has quietly become one of Asia best cities for coffee lovers.</div>
  </div>
</div>
</body>
</html>
HTML

doc = Nokogiri::HTML(html)

puts "=============================="
puts "  MINI SERP API - PIPELINE TEST"
puts "=============================="
puts ""

# 1. Selector Strategies
puts "1) SELECTOR STRATEGIES"
strategies = Scraper::Support::SelectorStrategies::STRATEGIES
puts "   Testing all #{strategies.size} strategies against mock SERP HTML..."
puts ""

strategies.each do |strategy|
  found = Scraper::Support::SelectorStrategies.try_strategy(doc, strategy)
  status = found.length > 0 ? "PASS #{found.length} results" : "MISS 0 results"
  puts "   [#{status}] #{strategy[:name]}"
end

# 2. Full parse
parsed = Scraper::Support::SelectorStrategies.parse(doc)
puts ""
puts "2) PARSED RESULTS (strategy: #{parsed[:strategy_used]})"
puts ""

parsed[:results].each_with_index do |r, i|
  puts "   #{i + 1}. #{r[:title]}"
  puts "      #{r[:url]}"
  snippet = r[:snippet].to_s
  puts "      #{snippet[0..80]}..."
  puts ""
end

# 3. Proxy Pool
puts "3) PROXY POOL"
pool = Scraper::Support::ProxyPool.new(proxy_urls: [
  "http://user:pass@proxy1.example.com:8080",
  "http://user:pass@proxy2.example.com:8080",
  "http://user:pass@proxy3.example.com:8080"
])

3.times do |i|
  proxy = pool.next
  puts "   Request #{i + 1} -> #{proxy.gsub(/:[^:@]+@/, ':***@')}"
end

# Simulate failure
pool.report_failure("http://user:pass@proxy1.example.com:8080")
pool.report_failure("http://user:pass@proxy1.example.com:8080")
stats = pool.stats
puts "   After 2 failures on proxy1:"
puts "   Available: #{stats[:available]}/#{stats[:total]}, Banned: #{stats[:banned]}"
puts ""

# 4. Health Monitor - healthy state
puts "4) HEALTH MONITOR - HEALTHY STATE"
monitor = Scraper::Support::HealthMonitor.new

8.times { monitor.record_search(query: "test", result_count: 5, error: nil, strategy: "mechanize") }
2.times { monitor.record_search(query: "test", result_count: 0, error: "blocked", strategy: "mechanize") }

report = monitor.report
puts "   Status:      #{report[:status]}"
puts "   Searches:    #{report[:metrics][:total_searches]}"
puts "   Error rate:  #{(report[:metrics][:error_rate] * 100).round(1)}%"
puts "   Empty rate:  #{(report[:metrics][:empty_rate] * 100).round(1)}%"
puts "   Avg results: #{report[:metrics][:avg_results]}"
alerts_str = report[:alerts].empty? ? "none" : report[:alerts].map { |a| a[:type] }.join(", ")
puts "   Alerts:      #{alerts_str}"
puts ""

# 5. Health Monitor - degraded state
puts "5) HEALTH MONITOR - DEGRADED STATE"
monitor2 = Scraper::Support::HealthMonitor.new
10.times { monitor2.record_search(query: "test", result_count: 0, error: "HTTP 429: blocked", strategy: "mechanize") }
report2 = monitor2.report
puts "   Status:      #{report2[:status]}"
puts "   Error rate:  #{(report2[:metrics][:error_rate] * 100).round(1)}%"
puts "   Alerts:"
report2[:alerts].each do |a|
  msg = a[:message].to_s[0..70]
  puts "     [#{a[:severity].upcase}] #{a[:type]}: #{msg}"
end

puts ""
puts "=============================="
puts "  PIPELINE TEST COMPLETE"
puts "=============================="
