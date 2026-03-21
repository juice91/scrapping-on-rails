#!/usr/bin/env ruby
# frozen_string_literal: true

# Phase 1 standalone demo script
# Usage: ruby lib/scraper/standalone_demo.rb "your search query"

require_relative "google_search"
require "json"

query = ARGV[0] || "ruby on rails tutorial"

puts "Searching Google for: #{query}"
puts "-" * 60

scraper = Scraper::GoogleSearch.new(query, num_results: 10)
result = scraper.search

if result[:error]
  puts "Error: #{result[:error]}"
  puts "This is expected — Google will often block automated requests."
  puts "Phase 3 (Ferrum + headless Chrome) is designed to handle this."
else
  puts "Found #{result[:result_count]} results:\n\n"
  result[:results].each_with_index do |r, i|
    puts "#{i + 1}. #{r[:title]}"
    puts "   URL: #{r[:url]}"
    puts "   #{r[:snippet]}" unless r[:snippet].empty?
    puts
  end
end

puts "\n--- Raw JSON ---"
puts JSON.pretty_generate(result)
