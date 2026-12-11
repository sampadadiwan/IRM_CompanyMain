# frozen_string_literal: true

# PROFILE_PAGES=1 — where does a browser scenario's time go?
#
# Opt-in only: with PROFILE_PAGES unset this file defines nothing and hooks nothing, so ordinary
# runs are byte-for-byte unchanged. Meant for a single-process `cucumber` run of one or two files.
#
# It records three things, one JSON line each, to tmp/page_profile/<TEST_ENV_NUMBER>.jsonl:
#   step     every test step AND hook (Before/After are steps to Cucumber), with its duration -
#            so hook overhead (DB restore, browser launch) shows up next to the Gherkin steps
#   request  every request the in-process app server answers, with its duration, tagged with the
#            scenario + step that caused it, and classed asset (/assets, /modernize, ...) vs app
#   page     after each step that left the browser on a new document: the browser's own timing
#            for it (TTFB, DOMContentLoaded, load) and its resources by type - how many, how many
#            came from the HTTP cache (transferSize 0), bytes, and when the last one finished
return if ENV["PROFILE_PAGES"].blank?

require "json"
require "fileutils"

module PageLoadProfiler
  OUT_DIR = Rails.root.join("tmp/page_profile")
  # Paths served as static/compiled assets rather than by a controller
  ASSET_PREFIXES = %w[/assets/ /modernize/ /packs/ /favicon /icons/ /images/].freeze

  # Browser-side snapshot of the current document. performance entries reset on every full
  # navigation, so timeOrigin identifies the document and lets us record each one once.
  SNAPSHOT_JS = <<~JS
    (() => {
      const nav = performance.getEntriesByType('navigation')[0];
      const res = performance.getEntriesByType('resource');
      const by = {};
      // Group resources by what loaded them (script, link, img, fetch, ...)
      for (const e of res) {
        const k = e.initiatorType || 'other';
        const b = by[k] || (by[k] = { n: 0, cached: 0, bytes: 0, last_end: 0 });
        b.n += 1;
        // transferSize 0 = served from the browser's HTTP cache (or a memory cache)
        if (e.transferSize === 0) b.cached += 1;
        b.bytes += e.transferSize;
        b.last_end = Math.max(b.last_end, Math.round(e.responseEnd));
      }
      return {
        origin: performance.timeOrigin,
        path: location.pathname,
        ttfb: nav ? Math.round(nav.responseStart) : null,
        dcl: nav ? Math.round(nav.domContentLoadedEventEnd) : null,
        load: nav ? Math.round(nav.loadEventEnd) : null,
        resources: by,
        total_resources: res.length
      };
    })()
  JS

  class << self
    attr_accessor :scenario, :step

    def out
      @out ||= begin
        FileUtils.mkdir_p(OUT_DIR)
        # Kept open for the whole run on purpose: one write per step and request; the OS closes it at exit
        File.open(OUT_DIR.join("#{ENV.fetch('TEST_ENV_NUMBER', 'test')}.jsonl"), "w").tap { |f| f.sync = true } # rubocop:disable Style/FileOpen
      end
    end

    # One JSON line; the mutex because Puma's threads write requests while the main thread writes steps
    def write(record)
      (@mutex ||= Mutex.new).synchronize { out.puts(record.to_json) }
    end

    def asset_path?(path) = ASSET_PREFIXES.any? { |p| path.start_with?(p) }
  end

  # Wraps the app the Capybara server runs, timing each request
  class RackTimer
    def initialize(app) = @app = app

    def call(env)
      t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      status, headers, body = @app.call(env)
      # Duration up to the app returning; streamed bodies are small enough here not to matter
      ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0) * 1000).round(1)
      path = env["PATH_INFO"].to_s
      PageLoadProfiler.write(type: "request", scenario: PageLoadProfiler.scenario, step: PageLoadProfiler.step,
                             method: env["REQUEST_METHOD"], path: path[0, 160], status: status, ms: ms,
                             kind: PageLoadProfiler.asset_path?(path) ? "asset" : "app")
      [status, headers, body]
    end
  end

  # Raises the resource-timing buffer (default 250) before any page script runs, else a page with
  # ~240 importmap modules plus CSS/images silently stops recording resources part-way
  module BrowserContextHook
    private

    def create_browser_context
      super.tap { |context| context.add_init_script(script: "performance.setResourceTimingBufferSize(5000)") }
    end
  end
end

Capybara.app = PageLoadProfiler::RackTimer.new(Capybara.app)
Capybara::Playwright::Browser.prepend(PageLoadProfiler::BrowserContextHook)

# Every step and hook, with Cucumber's own duration for it
InstallPlugin do |config|
  config.on_event(:test_case_started) do |event|
    PageLoadProfiler.scenario = "#{event.test_case.location.file}:#{event.test_case.location.line}"
  end

  config.on_event(:test_step_started) do |event|
    PageLoadProfiler.step = event.test_step.hook? ? "hook #{event.test_step.text}" : event.test_step.text
  end

  config.on_event(:test_step_finished) do |event|
    ms = (event.result.duration.nanoseconds / 1_000_000.0).round(1) rescue nil # rubocop:disable Style/RescueModifier
    PageLoadProfiler.write(type: "step", scenario: PageLoadProfiler.scenario, step: PageLoadProfiler.step,
                           hook: event.test_step.hook?, location: event.test_step.location.to_s,
                           status: event.result.to_sym, ms: ms)
  end
end

# After each Gherkin step: if the browser is on a document we have not recorded yet, record it
AfterStep do
  # The ivar, not Session#driver: going through #driver would trigger lazy_landing.rb's dashboard visit
  driver = Capybara.current_session.instance_variable_get(:@driver)
  # Only when this scenario already has a browser - asking for the page would otherwise launch one
  next unless driver.is_a?(Capybara::Playwright::Driver) && driver.instance_variable_get(:@browser)
  # A pending lazy landing means no page yet: nothing to record, and touching the page would land
  next if Capybara.current_session.respond_to?(:lazy_landing_pending?) && Capybara.current_session.lazy_landing_pending?

  snap = page.evaluate_script(PageLoadProfiler::SNAPSHOT_JS)
  @page_profiler_seen ||= {}
  next if snap.nil? || @page_profiler_seen[snap["origin"]]

  @page_profiler_seen[snap["origin"]] = true
  PageLoadProfiler.write(snap.merge(type: "page", scenario: PageLoadProfiler.scenario, step: PageLoadProfiler.step))
rescue StandardError => e
  # Profiling must never fail a scenario (a page mid-navigation can refuse evaluate)
  PageLoadProfiler.write(type: "page_error", scenario: PageLoadProfiler.scenario, error: e.class.name)
end
