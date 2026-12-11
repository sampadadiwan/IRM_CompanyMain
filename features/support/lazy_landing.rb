# frozen_string_literal: true

# Lazy landing after a test login: sign the browser in WITHOUT loading the dashboard, and load it
# only if the scenario touches the page before navigating anywhere itself.
#
# Why: log_in (features/step_definitions/shared/login.rb) used to `visit "/"` and wait for
# networkidle. Profiled 2026-12-11: that is ~1.45 s per browser scenario (41% of one) - the dashboard
# render, then the browser fetching and running the ~13 MB of JavaScript the layout carries, then a
# 500 ms quiet window. Most scenarios' next browser step visits another page, so all of it was thrown
# away.
#
# How:
#   1. log_in queues Warden's login_as, then sends ONE request to LOGIN_PATH through the session's own
#      HTTP client - Playwright's context.request (it shares the browser context's cookie jar), or the
#      Rack::Test session under rack_test. Warden signs the user in on that request and the session
#      cookie lands where later visits will send it. No page render, no JavaScript.
#   2. It marks the Capybara session "landing pending".
#   3. The scenario's next `visit` clears the mark - the dashboard is never loaded.
#      Anything else that reaches the page first - through Session#driver (current_path,
#      with_playwright_page, html, ...) or Session#document (find, click, has_content?, within, ...) -
#      visits "/" and settles first, exactly as log_in used to - so a
#      scenario that looks at the dashboard sees the same page in the same state as before.
#
# LAZY_LANDING=0 turns it off for a run (log_in then visits "/" as it always did).
module LazyLanding
  # A bare redirect route (config/routes.rb: get 'features' => redirect('/internal_docs')): the router
  # answers it after Warden has run, with no controller, layout or JavaScript. log_in checks for the
  # 302 and falls back to the full visit if it ever stops being one.
  LOGIN_PATH = "/features"

  @stats = Hash.new(0)

  class << self
    attr_reader :stats

    def enabled? = ENV["LAZY_LANDING"] != "0"

    def count(key) = @stats[key] += 1
  end

  # Prepended to Capybara::Session
  module SessionHook
    def lazy_landing_pending!
      @lazy_landing_pending = true
      # The login request went through the driver without a visit, and Session#reset! only resets
      # the driver of a session marked touched: unmarked, the signed-in cookie would outlive the
      # scenario (and Capybara.reset_sessions! mid-scenario would not sign the user out)
      @touched = true
    end

    def lazy_landing_pending? = !!@lazy_landing_pending

    # The scenario navigates itself: the dashboard is not needed
    def visit(...)
      LazyLanding.count(:skipped) if @lazy_landing_pending
      @lazy_landing_pending = false
      super
    end

    # End of scenario: nothing to land on
    def reset!
      @lazy_landing_pending = false
      super
    end

    # Driver-level calls (current_url, html, execute_script, with_playwright_page, ...) come here
    def driver
      lazy_land! if @lazy_landing_pending
      super
    end

    # Finders and matchers (find, has_content?, within, all, ...) come here instead: current_scope
    # asks for #document on every lookup, and the Document is memoized holding the driver object
    # itself, so after a process's first scenario they never pass through #driver
    def document
      lazy_land! if @lazy_landing_pending
      super
    end

    private

    # Land on the dashboard and settle, exactly as log_in used to
    def lazy_land!
      @lazy_landing_pending = false
      LazyLanding.count(:landed)
      visit("/")
      lazy_landing_settle
    end

    # Same post-conditions log_in's visit had (wait_for_page_to_settle): no Turbo frame still
    # fetching, then networkidle (a page that polls never goes idle - carry on)
    def lazy_landing_settle
      # rack_test has no browser and no background requests: the page is complete as returned
      return unless driver.respond_to?(:with_playwright_page)

      has_no_css?("turbo-frame[busy]")
      # The mark is already cleared, so this reaches the real driver without landing again
      driver.with_playwright_page do |pw_page|
        pw_page.wait_for_load_state(state: "networkidle", timeout: Capybara.default_max_wait_time * 1000)
      rescue Playwright::TimeoutError
        nil
      end
    end
  end
end

Capybara::Session.prepend(LazyLanding::SessionHook)

at_exit do
  stats = LazyLanding.stats
  puts "LAZY_LANDING [worker #{ENV.fetch('TEST_ENV_NUMBER', '-')}]: #{stats.map { |k, v| "#{k}=#{v}" }.join(' ')}" if stats.any?
end
