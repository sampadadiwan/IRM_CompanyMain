# frozen_string_literal: true

# Keep one browser context per Capybara driver for the whole run, scrubbing it between scenarios
# instead of closing it. On by default; PW_REUSE_CONTEXT=0 restores the gem's close-every-context.
#
# Why: capybara-playwright's Driver#reset! closes every browser context after each scenario, so each
# scenario's first page starts with an empty HTTP cache and Chromium re-downloads and re-compiles the
# ~13 MB of JavaScript the logged-in layout loads (modernize/_vendor_head.html.erb: PDFTron, AG Grid,
# SheetJS, Uppy, DataTables...). Profiled on capital_call_requires_commitments.feature (2026-12-11):
# login = 41% of a scenario, ~0.8 s of it the browser fetching/running 121 resources, 26% from cache.
# A context that lives on keeps its HTTP cache (and with it V8's compiled-code cache) warm.
#
# Measured 2026-12-11, features/funds/capital_calls under pcuc -n 4: 582 s -> 504 s, all passing.
#
# Playwright turns the HTTP cache off in any context that has a request route, so while this is on
# cdn_asset_cache.rb installs none (CdnAssetCache.enabled?): the kept context's own cache fetches each
# CDN file once per worker instead.
#
# What a kept context must not carry from one scenario to the next, and how each is dropped:
#   cookies (the login session)            context.clear_cookies
#   localStorage / IndexedDB / SW / caches  CDP Storage.clearDataForOrigin on the app origin
#   sessionStorage, page routes, exposed    close every page (all of it is page-scoped)
#     functions, open websockets
#   permissions, extra HTTP headers         clear_permissions / set_extra_http_headers({})
# Kept on purpose: the HTTP cache. Separate Capybara sessions (using_session, magic-link sessions)
# have their own driver, so they still get their own context and their own cookies.
return if ENV["PW_REUSE_CONTEXT"] == "0"

module PlaywrightContextReuse
  # Everything origin-scoped that survives closing a page. Deliberately not "all": that would include
  # the cache we are trying to keep.
  STORAGE_TYPES = "local_storage,indexeddb,service_workers,cache_storage,file_systems,websql,shared_storage"

  @stats = Hash.new(0)

  class << self
    attr_reader :stats

    def count(key) = @stats[key] += 1

    # Leaves the context as a fresh one would be, cache aside. Raises if anything fails, so the
    # caller can fall back to closing the context.
    def scrub(context)
      # Storage first: the CDP session needs an open page to attach to
      page = context.pages.first || context.new_page
      cdp = context.new_cdp_session(page)
      begin
        cdp.send_message("Storage.clearDataForOrigin",
                         params: { origin: Capybara.app_host, storageTypes: STORAGE_TYPES })
      ensure
        cdp.detach
      end
      # Page-scoped state (sessionStorage, page.route, expose_function, websockets) goes with the pages
      context.pages.each(&:close)
      context.clear_cookies
      context.clear_permissions
      context.set_extra_http_headers({})
    end

    # The kept context's 'page' listeners belong to Browser objects of earlier scenarios: drop them so
    # those objects (and their pages) can be garbage collected, and so only the current Browser
    # adopts newly opened pages.
    def drop_page_listeners(context)
      context.instance_variable_get(:@__event_emitter)&.[]("page")&.clear
    end
  end

  # Prepended to Capybara::Playwright::Browser, of which the driver builds a new one per scenario
  module BrowserHook
    def clear_browser_contexts
      context = @driver.instance_variable_get(:@pw_reused_context)
      # No kept context, or it has gone away (browser crash/restart): the gem's own close-everything
      return super unless context && @playwright_browser.contexts.include?(context)

      PlaywrightContextReuse.scrub(context)
      # Any other context (a popup's, say) is closed as usual
      (@playwright_browser.contexts - [context]).each(&:close)
      PlaywrightContextReuse.count(:scrubbed)
    rescue StandardError => e
      # A scrub that fails must not leak state: forget the context and close everything instead
      $stderr.puts "PW_REUSE_CONTEXT: scrub failed (#{e.class}: #{e.message.to_s.lines.first&.strip}); closing contexts" # rubocop:disable Style/StderrPuts
      PlaywrightContextReuse.count(:scrub_failed)
      @driver.instance_variable_set(:@pw_reused_context, nil)
      super
    end

    private

    def create_browser_context
      context = @driver.instance_variable_get(:@pw_reused_context)
      unless context && @playwright_browser.contexts.include?(context)
        # First scenario (or after a fallback): build one the usual way and keep it on the driver
        PlaywrightContextReuse.count(:created)
        return super.tap { |c| @driver.instance_variable_set(:@pw_reused_context, c) }
      end

      # Same wiring the gem's create_browser_context does, for this scenario's Browser object
      PlaywrightContextReuse.drop_page_listeners(context)
      context.on("page", lambda { |page|
        @playwright_page ||= page
        page.send(:_update_internal_logger, @internal_logger)
      })
      PlaywrightContextReuse.count(:reused)
      context
    end
  end
end

Capybara::Playwright::Browser.prepend(PlaywrightContextReuse::BrowserHook)

# Capybara's Session#reset! only resets (here: scrubs) the driver of a session marked touched, and
# only visit-like calls mark it. A step that reaches the browser another way (with_playwright_page,
# a context.request) would leave a kept context unscrubbed - its cookies then reach the next
# scenario. So any session whose driver holds a browser counts as touched.
module PlaywrightContextReuse
  module SessionResetHook
    def reset!
      @touched = true if @driver.is_a?(Capybara::Playwright::Driver) && @driver.instance_variable_get(:@browser)
      super
    end
  end
end
Capybara::Session.prepend(PlaywrightContextReuse::SessionResetHook)

# One line per worker, so a run shows the reuse actually happened
at_exit do
  stats = PlaywrightContextReuse.stats
  puts "PW_REUSE_CONTEXT [worker #{ENV.fetch('TEST_ENV_NUMBER', '-')}]: #{stats.map { |k, v| "#{k}=#{v}" }.join(' ')}" if stats.any?
end
