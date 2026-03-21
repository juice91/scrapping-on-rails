# frozen_string_literal: true

require "ferrum"

module Scraper
  module Support
    # Manages a pool of Ferrum browser instances to control memory usage.
    #
    # Each Chrome instance uses ~300-500MB RAM.
    # This pool limits concurrent browsers and recycles them after N uses.
    #
    # Usage:
    #   pool = BrowserPool.new(max_size: 3)
    #   pool.with_browser do |browser|
    #     browser.go_to("https://example.com")
    #     browser.body
    #   end
    class BrowserPool
      MAX_USES_PER_BROWSER = 20  # recycle after N uses to prevent memory leaks
      DEFAULT_MAX_SIZE = 3       # max concurrent browsers
      CHECKOUT_TIMEOUT = 30      # seconds to wait for a browser

      BrowserEntry = Struct.new(:browser, :uses, :created_at, :in_use, keyword_init: true)

      def initialize(max_size: nil, browser_options: {})
        @max_size = max_size || Integer(ENV.fetch("BROWSER_POOL_SIZE", DEFAULT_MAX_SIZE))
        @browser_options = browser_options
        @pool = []
        @mutex = Mutex.new
        @condition = ConditionVariable.new
      end

      # Checkout a browser, yield it, then return it to the pool.
      def with_browser
        entry = checkout
        yield entry.browser
      rescue StandardError => e
        # If the browser crashed, destroy it
        destroy_entry(entry) if entry
        raise
      ensure
        checkin(entry) if entry
      end

      def stats
        @mutex.synchronize do
          {
            pool_size: @pool.size,
            max_size: @max_size,
            in_use: @pool.count(&:in_use),
            available: @pool.count { |e| !e.in_use },
            total_uses: @pool.sum(&:uses)
          }
        end
      end

      def shutdown
        @mutex.synchronize do
          @pool.each { |entry| safe_quit(entry.browser) }
          @pool.clear
        end
      end

      private

      def checkout
        deadline = Time.now + CHECKOUT_TIMEOUT

        @mutex.synchronize do
          loop do
            # Try to find an available browser
            entry = @pool.find { |e| !e.in_use }
            if entry
              if entry.uses >= MAX_USES_PER_BROWSER
                # Recycle: destroy old, create new
                safe_quit(entry.browser)
                @pool.delete(entry)
                entry = create_entry
                @pool << entry
              end
              entry.in_use = true
              entry.uses += 1
              return entry
            end

            # Try to create a new one if pool isn't full
            if @pool.size < @max_size
              entry = create_entry
              entry.in_use = true
              entry.uses = 1
              @pool << entry
              return entry
            end

            # Pool is full and all in use — wait
            remaining = deadline - Time.now
            raise "BrowserPool: checkout timeout after #{CHECKOUT_TIMEOUT}s" if remaining <= 0

            @condition.wait(@mutex, remaining)
          end
        end
      end

      def checkin(entry)
        @mutex.synchronize do
          entry.in_use = false
          @condition.signal
        end
      end

      def destroy_entry(entry)
        @mutex.synchronize do
          safe_quit(entry.browser)
          @pool.delete(entry)
          @condition.signal
        end
      end

      def create_entry
        browser = Ferrum::Browser.new(**default_options.merge(@browser_options))

        # Anti-detection scripts
        browser.command("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)
          Object.defineProperty(navigator, 'webdriver', { get: () => undefined });
          Object.defineProperty(navigator, 'languages', { get: () => ['en-US', 'en'] });
          Object.defineProperty(navigator, 'plugins', { get: () => [1, 2, 3, 4, 5] });
          window.chrome = { runtime: {} };
        JS

        BrowserEntry.new(browser: browser, uses: 0, created_at: Time.now, in_use: false)
      end

      def default_options
        {
          headless: :new,
          timeout: 15,
          window_size: [ 1920, 1080 ],
          browser_options: {
            "no-sandbox" => nil,
            "disable-gpu" => nil,
            "disable-dev-shm-usage" => nil,
            "disable-blink-features" => "AutomationControlled"
          }
        }
      end

      def safe_quit(browser)
        browser&.quit
      rescue StandardError
        # Browser may already be dead
      end
    end
  end
end
