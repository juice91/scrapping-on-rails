# frozen_string_literal: true

require "uri"

module Scraper
  module Support
    # Multiple CSS selector strategies for parsing Google SERP.
    # Google changes their HTML structure frequently — when one strategy breaks,
    # we fall through to the next.
    #
    # Each strategy returns an array of { title:, url:, snippet: } hashes.
    module SelectorStrategies
      STRATEGIES = [
        # Strategy 1: Standard div.g structure (most common, 2023-2024)
        {
          name: "div_g_standard",
          container: "div.g",
          title: "h3",
          link: "a[href]",
          snippet: "div[data-sncf], div.VwiC3b, span.st"
        },
        # Strategy 2: Search result blocks with data attributes
        {
          name: "data_attr",
          container: "div[data-sokoban-container]",
          title: "h3",
          link: "a[href][data-ved]",
          snippet: "div[data-sncf], div.VwiC3b"
        },
        # Strategy 3: Broader fallback — any block with an h3 inside #search
        {
          name: "h3_fallback",
          container: "#search div:has(> a h3)",
          title: "h3",
          link: "a[href]",
          snippet: "div:not(:has(h3)):not(:has(a))"
        },
        # Strategy 4: rso container (research/organic results)
        {
          name: "rso_container",
          container: "#rso > div",
          title: "h3",
          link: "a[href]",
          snippet: "div.VwiC3b, span.st, div[style*='line-clamp']"
        }
      ].freeze

      # Try each strategy in order, return results from the first one that works.
      # Returns { strategy_used:, results: [] }
      def self.parse(doc)
        STRATEGIES.each do |strategy|
          results = try_strategy(doc, strategy)
          if results.any?
            return { strategy_used: strategy[:name], results: results }
          end
        end

        # None worked
        { strategy_used: "none", results: [] }
      end

      def self.try_strategy(doc, strategy)
        results = []

        doc.css(strategy[:container]).each do |container|
          title_el = container.at_css(strategy[:title])
          link_el = container.at_css(strategy[:link])

          next unless title_el && link_el

          href = link_el["href"]
          next if href.nil? || href.empty? || href.start_with?("/search")

          snippet_el = container.at_css(strategy[:snippet])

          results << {
            title: title_el.text.strip,
            url: clean_url(href),
            snippet: snippet_el&.text&.strip || ""
          }
        end

        results
      rescue Nokogiri::CSS::SyntaxError
        # :has() not supported in all Nokogiri versions — skip this strategy
        []
      end

      def self.clean_url(href)
        if href.start_with?("/url?")
          uri = URI.parse("https://www.google.com#{href}")
          params = URI.decode_www_form(uri.query || "").to_h
          params["q"] || params["url"] || href
        else
          href
        end
      rescue URI::InvalidURIError
        href
      end
    end
  end
end
