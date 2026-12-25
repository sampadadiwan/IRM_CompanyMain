# frozen_string_literal: true

# Read-only smoke tests for a live CapHive site. See smoke/README.md.
#
# Deliberately outside features/: Cucumber loads every .rb there, and its env.rb truncates tables.
# Deliberately does not load Rails: it knows the site only through its URL, like a user's browser.
require "json"
require "net/http"
require "uri"
require "fileutils"
require "resolv"
require "playwright"

class SmokeRunner
  # The sites are independent, so each has its own user. The sign-ins are not in the code: see .login_keys
  SITES = {
    "production.in" => "https://app.caphive.com",
    "production.us" => "https://app.caphive.us",
    "staging.in" => "https://dev.altconnects.com",
    "development" => "http://localhost:3001"
  }.freeze

  # The names a site's sign-in is stored under in .env.secrets:
  # "staging.in" => ["SMOKE_EMAIL_STAGING_IN", "SMOKE_PASSWORD_STAGING_IN"]
  def self.login_keys(site_name)
    suffix = site_name.upcase.tr(".", "_")
    ["SMOKE_EMAIL_#{suffix}", "SMOKE_PASSWORD_#{suffix}"]
  end

  # The site's sign-in as [email, password], from the shell or else .env.secrets (gitignored).
  # Raises naming whichever is missing, never its value.
  def self.login(site_name, secrets_file)
    secrets = File.exist?(secrets_file) ? Dotenv.parse(secrets_file) : {}
    keys = login_keys(site_name)
    values = keys.map { |key| ENV[key] || secrets[key] }
    missing = keys.zip(values).filter_map { |key, value| key if value.to_s.strip.empty? }
    raise ArgumentError, "Set #{missing.join(' and ')} in .env.secrets or the shell first." if missing.any?

    values
  end

  # redis_check is left out: it tests Rails.cache, which is MySQL-backed in production, not Redis
  HEALTH_CHECKS = %w[db elastic xirr replication disk].freeze

  # Lists to open. `list:` also searches, sorts and pages the list: `column` is the table column (from 0)
  # that `q[<attribute>_cont]` searches. `detail: true` also opens the first record linked from the list;
  # `tabs: true` then clicks every tab on that record's page.
  #
  # Only add `detail: true` when opening the page writes nothing. These do write (through
  # connected_to(role: :writing)), so only their lists are here:
  #   deals (ingest address), kpi_reports (journey).
  # Calls, distributions and KYCs are a deliberate exception, for the demo firms only: opening one re-checks
  # its journey, which saves a step that has moved on and may email that step's owner or approvers.
  # So are documents: opening one records that the demo user viewed it.
  # And Documents tabs: opening one creates the record's folder, if it has none yet.
  PAGES = [
    { path: "/funds", list: { attribute: "name", column: 0 }, detail: true, tabs: true },
    { path: "/capital_commitments", list: { attribute: "folio_id", column: 1 }, detail: true },
    { path: "/capital_calls", list: { attribute: "name", column: 0 }, detail: true, tabs: true },
    { path: "/capital_distributions", detail: true, tabs: true },
    { path: "/investors", list: { attribute: "investor_name", column: 0 }, detail: true, tabs: true },
    { path: "/investor_kycs", detail: true, tabs: true },
    { path: "/aggregate_portfolio_investments", detail: true },
    { path: "/kpi_reports" },
    { path: "/deals" },
    { path: "/documents", detail: true, tabs: true },
    { path: "/tasks" }
  ].freeze

  SIGN_IN_PATH = "/users/sign_in"
  # Scanners ask for these; the site must answer "not found", or AWS must refuse them first. Only two:
  # where nothing in front stops them, they reach Rails and count towards its ban on addresses with
  # too many 404s
  PROBE_PATHS = %w[/.env /wp-login.php].freeze
  # A file served straight from public/
  SAMPLE_ZIP = "/sample_uploads/import_fund_docs.zip"
  # A list with an Excel download that is built while the request waits, so nothing is queued
  XLSX_PATH = "/investors.xlsx"
  # A search nothing can match
  NO_MATCH = "zzzz-no-such-record"
  PAGE_TIMEOUT_MS = 45_000
  # How long lazy tabs and grids get to finish after the page itself has loaded
  SETTLE_TIMEOUT_MS = 20_000

  # Every request type that could carry a write: form posts (Document), fetch/XHR, sendBeacon (Ping)
  # and the rest. Scripts, styles, images and fonts are left out because browsers only ever GET them;
  # pausing those too (as Playwright's own `route` does) switches off the browser cache and made each
  # page take 12 s instead of about 1 s.
  GUARDED_TYPES = %w[Document XHR Fetch Ping EventSource Media CSPViolationReport Other].freeze

  # Background posts we know about: still blocked, but not reported as a failure. The PDF viewer posts
  # reading time on a timer and on leaving the page; the profiler badge exists in development only.
  EXPECTED_BLOCKS = %r{\A/(?:document_page_reads\z|mini-profiler-resources/)}

  # A reserved name that can never resolve, so the guard's self-test cannot reach anyone
  GUARD_TEST_URL = "http://smoke-guard-test.invalid/"

  # Every tab on the page's own tab bar, dropdown ones included. Read from the page, so each site is
  # tested on the tabs its user really has. Bars nested inside a tab are not followed.
  TABS_JS = <<~JS
    () => [...document.querySelectorAll('main a[data-bs-toggle="pill"], main a[data-bs-toggle="tab"]')]
      .filter(a => /^#./.test(a.getAttribute('href') || '') && !a.closest('.tab-pane, .modal, .offcanvas'))
      .map(a => ({ href: a.getAttribute('href'),
                   label: a.dataset.tabLabel || a.textContent.replace(/\\s+/g, ' ').trim(),
                   inMenu: !!a.closest('.dropdown-menu') }))
  JS

  # The open pane is ready once each section on screen has finished loading
  TAB_READY_JS = <<~JS
    href => {
      const pane = document.querySelector(href)
      if (!pane || !pane.classList.contains('active')) return false
      const frames = [...pane.querySelectorAll('turbo-frame[src]')].filter(f => f.offsetParent !== null)
      return frames.every(f => f.hasAttribute('complete') && !f.hasAttribute('busy'))
    }
  JS

  # The rows of the list's own table: the record each one links to, and the text of one column
  ROWS_JS = <<~JS
    column => [...document.querySelectorAll('main table tbody tr')].filter(r => r.querySelector('td.action-col a'))
      .map(r => ({ href: r.querySelector('td.action-col a').getAttribute('href'), text: r.cells[column].innerText.trim() }))
  JS

  # Live updates: Action Cable greets a signed-in browser with "welcome". Nothing is subscribed to
  CABLE_JS = <<~JS
    () => new Promise(resolve => {
      const socket = new WebSocket(location.origin.replace(/^http/, 'ws') + '/cable', ['actioncable-v1-json'])
      const done = answer => { socket.close(); resolve(answer) }
      socket.onmessage = event => done(JSON.parse(event.data).type)
      socket.onerror = () => done('could not connect')
      setTimeout(() => done('no answer in 10s'), 10000)
    })
  JS

  # The download's status and first two bytes: an .xlsx is a zip, so it starts "PK"
  DOWNLOAD_JS = <<~JS
    async path => {
      const response = await fetch(path)
      const bytes = new Uint8Array(await response.arrayBuffer())
      return { status: response.status, start: String.fromCharCode(...bytes.slice(0, 2)) }
    }
  JS

  # The New Document link in the Actions menu of the demo firm's first folder that has one
  NEW_DOCUMENT_JS = <<~JS
    async () => {
      const folders = [...document.querySelectorAll('main a[data-folder-id]')].slice(0, 5)
      for (const folder of folders) {
        const html = await (await fetch(folder.getAttribute('href'))).text()
        const link = new DOMParser().parseFromString(html, 'text/html').querySelector('a[href*="/documents/new"]')
        if (link) return link.getAttribute('href')
      }
      return null
    }
  JS

  class CheckFailed < StandardError; end

  # via: a load balancer's DNS name, to test a copy of the site that DNS does not point at yet (a DR
  # drill or recovery). The site keeps its own name, so its certificate is checked for real.
  # upload_to: "bucket (region)". Also uploads one small document as the demo user, which must land in
  # that bucket. The only thing here that writes; for a recovery, before and after users move to it.
  def initialize(site_name, email:, password:, via: nil, upload_to: nil, out: $stdout, root: File.expand_path("..", __dir__))
    @via = via
    @via_ip = Resolv.getaddress(via) if via
    @site_name = site_name
    @site = { url: SITES.fetch(site_name), email: email }
    @password = password
    @out = out
    @root = root
    @results = []
    @problems = []
    @sign_in_posts_left = 0
    @upload_bucket, @upload_region = upload_to.to_s.match(/\A(\S+) \((\S+)\)\z/)&.captures
    raise ArgumentError, "upload_to must look like \"bucket (region)\", not #{upload_to}" if upload_to && @upload_bucket.nil?

    # Writes the guard lets through, each once: rules that take the request's URI
    @allowed_posts = []
  end

  # @return [Boolean] true when every check passed
  def run
    @out.puts "Smoke tests: #{@site_name} (#{@site[:url]}), #{@upload_bucket ? "read-only except one document uploaded to #{@upload_bucket}" : 'read-only'}"
    # Printed before any check, so a failed sign-in shows whose it was. Never the password.
    @out.puts "👤 User: #{@site[:email]}"
    # The page addresses look like the live site's either way, so say which servers really answer
    @out.puts "🎯 Testing the servers behind #{@via} (#{@via_ip}), not wherever DNS points." if @via_ip
    HEALTH_CHECKS.each { |name| check("health: #{name}") { health_check(name) } }
    check("signed out: /funds asks for sign-in") { signed_out_check }
    check("static: a stylesheet and a sample zip") { static_check }
    check("probes are refused or not found") { probe_check }
    with_page { |page| browser_checks(page) }
    report
  end

  private

  # Runs one check and records the outcome; one broken page never hides the ones after it
  def check(name)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    @problems = []
    note = yield
    raise CheckFailed, @problems.uniq.join("; ") if @problems.any?

    skipped = note.is_a?(Hash) ? note[:skipped] : nil
    record(skipped ? :skip : :pass, name, started, skipped || (note if note.is_a?(String)))
    true
  rescue CheckFailed, Playwright::Error, SystemCallError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError => e
    # A failed request noticed on the way says more than the timeout it led to
    causes = @problems.uniq.reject { |problem| e.message.include?(problem) }
    record(:fail, name, started, [*causes, e.message.lines.first.to_s.strip].join("; "))
    false
  end

  def record(status, name, started, note)
    seconds = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    @results << status
    @out.puts format("  %-4s %-48s %5.1fs  %s", status.to_s.upcase, name, seconds, note).rstrip
  end

  def report
    counts = @results.tally
    @out.puts "#{counts.fetch(:pass, 0)} passed, #{counts.fetch(:fail, 0)} failed, #{counts.fetch(:skip, 0)} skipped"
    counts.fetch(:fail, 0).zero?
  end

  # ---- Plain HTTP checks ----

  def get(path)
    uri = URI("#{@site[:url]}#{path}")
    Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", ipaddr: @via_ip, open_timeout: 10, read_timeout: 30) do |http|
      http.get(uri.request_uri)
    end
  end

  def health_check(name)
    response = get("/health_check/#{name}_check.json")
    raise CheckFailed, "HTTP #{response.code}" unless response.code == "200"
  end

  def signed_out_check
    response = get("/funds")
    return if response.code == "302" && URI(response["location"].to_s).path == SIGN_IN_PATH

    raise CheckFailed, "expected a redirect to sign-in, got HTTP #{response.code} #{response['location']}"
  end

  # The sign-in page's own stylesheet, and a file from public/
  def static_check
    stylesheet = get(SIGN_IN_PATH).body[%r{href="(/assets/[^"]+\.css)"}, 1]
    raise CheckFailed, "the sign-in page links no stylesheet" unless stylesheet

    response = get(stylesheet)
    raise CheckFailed, "HTTP #{response.code} from #{stylesheet}" unless response.code == "200" && response["content-type"].to_s.start_with?("text/css")

    zip = get(SAMPLE_ZIP)
    raise CheckFailed, "HTTP #{zip.code} from #{SAMPLE_ZIP}, or not a zip" unless zip.code == "200" && zip.body.start_with?("PK")
  end

  def probe_check
    wrong = PROBE_PATHS.filter_map do |path|
      response = get(path)
      "#{path} answered HTTP #{response.code} from #{response['server'] || 'an unnamed server'}" unless probe_refused?(response)
    end
    raise CheckFailed, wrong.join(", ") if wrong.any?
  end

  # A 403 counts only from the AWS load balancer ("awselb/2.0"). One from our own servers can mean
  # Rack::Attack has banned the address this runs from
  def probe_refused?(response)
    response.code == "404" || (response.code == "403" && response["server"].to_s.start_with?("awselb"))
  end

  # ---- Browser ----

  def with_page
    Playwright.create(playwright_cli_executable_path: File.join(@root, "node_modules/.bin/playwright")) do |playwright|
      # The tests never need a second window; headless Chrome refuses them outright (a visible one ignores this)
      playwright.chromium.launch(headless: !show_browser?, args: browser_args) do |browser|
        # Before the first tab exists: the guard covers only pages created after it starts
        install_guard(browser)
        # A service worker's requests would bypass the read-only guard, so none may start
        context = browser.new_context(viewport: { width: 1680, height: 1100 }, serviceWorkers: "block")
        page = context.new_page
        verify_guard(page)
        watch(page)
        yield page
      end
    end
  end

  def browser_args
    args = ["--block-new-web-contents"]
    # Chrome looks this one name up here instead of in DNS; every other name resolves as usual
    args << "--host-resolver-rules=MAP #{URI(@site[:url]).host} #{@via_ip}" if @via_ip
    args
  end

  # The pinned copy and the live site share a name, so a pin that did not work would test the live
  # site and pass. Checked on every page opened, starting with the sign-in page, before the password is typed.
  def check_pinned(response)
    return unless @via_ip

    answered = response.server_addr&.fetch("ipAddress", nil)
    raise CheckFailed, "answered by #{answered || 'an unknown server'}, not the pinned #{@via_ip}" unless answered == @via_ip
  end

  # BROWSER=true opens a visible window, to watch the run
  def show_browser?
    %w[1 true yes].include?(ENV["BROWSER"].to_s.strip.downcase)
  end

  # The read-only guard: only GET and HEAD leave the browser, plus the single sign-in POST. Chrome
  # holds each guarded request until we answer, so if this code breaks the request is never sent.
  def install_guard(browser)
    # On the whole browser, not one tab, so a window the page opens is guarded too
    cdp = browser.new_browser_cdp_session
    # Answered on another thread: this callback runs on the one that reads Chrome's replies
    cdp.on("Fetch.requestPaused", ->(event) { Thread.new { guard(cdp, event) } })
    cdp.send_message("Fetch.enable", params: { patterns: GUARDED_TYPES.map { |type| { urlPattern: "*", resourceType: type } } })
  end

  # Refuses to go on unless the guard really stops a write. Without this, a guard that silently did
  # nothing would look exactly like a clean run.
  def verify_guard(page)
    @guard_test_blocked = false
    page.evaluate("url => { fetch(url, { method: 'POST', mode: 'no-cors' }).catch(() => {}) }", arg: GUARD_TEST_URL)
    50.times { @guard_test_blocked ? break : sleep(0.1) }
    raise "The read-only guard is not working; stopped before opening the site" unless @guard_test_blocked
  end

  def guard(cdp, event)
    id = event["requestId"]
    method = event["request"]["method"]
    url = event["request"]["url"]
    if %w[GET HEAD].include?(method) || sign_in_post?(method, url) || allowed_post?(method, url)
      cdp.send_message("Fetch.continueRequest", params: { requestId: id })
    else
      @guard_test_blocked = true if url == GUARD_TEST_URL
      # A blocked write to our own site means a page tried to change data just by being opened
      @problems << "blocked #{method} #{URI(url).path}" if own?(url) && !URI(url).path.match?(EXPECTED_BLOCKS)
      # The upload went somewhere else: a recovered server using the wrong region's bucket shows up here
      @problems << "the file was being sent to #{URI(url).host}#{URI(url).path}, not #{@upload_bucket}" if @uploading && URI(url).host.end_with?("amazonaws.com")
      cdp.send_message("Fetch.failRequest", params: { requestId: id, errorReason: "BlockedByClient" })
    end
  rescue Playwright::Error
    nil # the page moved on and Chrome already dropped this request
  end

  def sign_in_post?(method, url)
    return false unless @sign_in_posts_left.positive? && method == "POST"
    return false unless url == "#{@site[:url]}#{SIGN_IN_PATH}"

    @sign_in_posts_left -= 1
    true
  end

  def allowed_post?(method, url)
    # The browser asking whether it may upload; it changes nothing
    return upload_bucket?(URI(url)) || (own?(url) && URI(url).path == "/s3/params") if @uploading && method == "OPTIONS"
    return false unless method == "POST"

    rule = @allowed_posts.find { |allowed| allowed.call(URI(url)) }
    # delete answers nil when another thread used the rule first, so each is good for one request
    rule && !@allowed_posts.delete(rule).nil?
  end

  # Collects JavaScript errors and server errors (including those in lazy tabs) for the current check
  def watch(page)
    page.on("pageerror", ->(error) { @problems << "JS error: #{error.message.lines.first.to_s.strip}" })
    page.on("response", lambda { |response|
      # A tab's own request must succeed; elsewhere a 4xx can be harmless (a missing icon)
      limit = response.request.headers.key?("turbo-frame") ? 400 : 500
      @problems << "HTTP #{response.status} from #{URI(response.url).path}" if response.status >= limit && own?(response.url)
    })
  end

  def own?(url)
    url.start_with?("#{@site[:url]}/")
  end

  def browser_checks(page)
    # Without a session every page would fail for the same reason, so stop here
    return unless check("sign in") { sign_in(page) }

    PAGES.each do |spec|
      opened = check(spec[:path]) { open_page(page, spec[:path]) }
      screenshot(page, spec[:path]) unless opened
      # Before the record is opened: the link below is read from the unfiltered list
      list_checks(page, spec[:path], spec[:list]) if opened && spec[:list]
      next unless opened && spec[:detail]

      link = first_record_path(page, spec[:path])
      name = "#{spec[:path]}/:id"
      if link
        opened = check(name) { open_page(page, link) || link }
        screenshot(page, name) unless opened
        click_tabs(page, name) if opened && spec[:tabs]
      else
        # Not a pass: the demo firm has nothing to open, so the page was not tested
        check(name) { { skipped: "no record to open" } }
      end
    end
    check("live updates: /cable connects") { cable_check(page) }
    check("Excel download: #{XLSX_PATH}") { download_check(page) }
    upload_checks(page) if @upload_bucket
  end

  # ---- Lists: search, sort, page 2 ----
  # `pluck` needs ActiveSupport, and this class is deliberately plain Ruby
  # rubocop:disable Rails/Pluck

  # Nothing is compared with fixed data, so it works on any demo firm
  def list_checks(page, path, list)
    first_page = rows(page, list)
    check("#{path} > search") { search_check(page, path, list, first_page) } || screenshot(page, "#{path} search")
    check("#{path} > sort") { sort_check(page, path, list) } || screenshot(page, "#{path} sort")
    check("#{path} > page 2") { page_check(page, path, list, first_page) } || screenshot(page, "#{path} page")
    # Back to the plain list, for the caller's record link
    open_page(page, path)
  end

  def rows(page, list)
    page.evaluate(ROWS_JS, arg: list[:column])
  end

  def rows_for(page, path, list, params)
    open_page(page, path, query: URI.encode_www_form(params))
    rows(page, list)
  end

  def search_check(page, path, list, first_page)
    wanted = first_page.first&.fetch("text")
    return { skipped: "no row to search for" } if wanted.to_s.empty?

    param = "q[#{list[:attribute]}_cont]"
    found = rows_for(page, path, list, param => wanted)
    raise CheckFailed, "searching #{wanted.inspect} found nothing" if found.empty?

    others = found.reject { |row| row["text"].downcase.include?(wanted.downcase) }
    raise CheckFailed, "searching #{wanted.inspect} also showed #{others.first['text'].inspect}" if others.any?

    # A search that is silently ignored shows every row
    raise CheckFailed, "a search that matches nothing still showed rows" if rows_for(page, path, list, param => NO_MATCH).any?
  end

  def sort_check(page, path, list)
    ascending = rows_for(page, path, list, "q[s]" => "#{list[:attribute]} asc")
    # One row, or all the same value, has no order to check
    return { skipped: "too few different rows to sort" } if ascending.map { |row| row["text"] }.uniq.size < 2

    descending = rows_for(page, path, list, "q[s]" => "#{list[:attribute]} desc")
    raise CheckFailed, "sorting up and down shows the same order" if ascending.map { |row| row["href"] } == descending.map { |row| row["href"] }
  end

  def page_check(page, path, list, first_page)
    open_page(page, path)
    return { skipped: "only one page" } if page.query_selector(%(main a[href*="page=2"])).nil?

    second = rows_for(page, path, list, "page" => 2)
    raise CheckFailed, "page 2 is empty" if second.empty?
    raise CheckFailed, "page 2 repeats rows of page 1" if second.map { |row| row["href"] }.intersect?(first_page.map { |row| row["href"] })
  end

  # rubocop:enable Rails/Pluck

  # ---- Live updates and downloads ----

  def cable_check(page)
    open_page(page, "/funds")
    answer = page.evaluate(CABLE_JS)
    raise CheckFailed, "expected a welcome, got #{answer}" unless answer == "welcome"
  end

  def download_check(page)
    answer = page.evaluate(DOWNLOAD_JS, arg: XLSX_PATH)
    raise CheckFailed, "HTTP #{answer['status']}, starting #{answer['start'].inspect}" unless answer["status"] == 200 && answer["start"] == "PK"
  end

  # ---- One upload, as a user would ----

  def upload_checks(page)
    text = "Recovery check #{Time.now.utc.strftime('%Y-%m-%d %H:%M:%S')} UTC. Safe to delete."
    path = nil
    saved = check("upload a document") { path = upload_document(page, text) }
    screenshot(page, "upload") unless saved
    check("open the uploaded document") { read_back(page, path, text) } if saved
  ensure
    @allowed_posts.clear
  end

  # Browser -> S3 directly -> the form's Save. Proves the bucket's browser rules, the app's keys and the save
  def upload_document(page, text)
    @uploading = true
    name = text[/\A.+UTC/]
    open_page(page, "/documents")
    link = URI(new_document_link(page) || raise(CheckFailed, "no folder of the demo firm offers New Document"))
    open_page(page, link.path, query: "#{link.query}&#{URI.encode_www_form('document[name]' => name)}")
    # Nobody may be told about a test file
    send_email = page.locator("#document_send_email")
    send_email.set_checked(false, force: true)
    raise CheckFailed, "the form would email people about this file" if send_email.checked?

    @allowed_posts << ->(uri) { upload_bucket?(uri) }
    file = File.join(@root, "tmp/smoke/recovery-check.txt")
    FileUtils.mkdir_p(File.dirname(file))
    File.write(file, text)
    page.locator("#document_form .uppy-FileInput-input").set_input_files(file)
    # Filled in by the page once S3 has accepted the file
    page.wait_for_function("() => document.querySelector('#document_form input[type=hidden][name=\"document[file]\"]').value !== ''", timeout: SETTLE_TIMEOUT_MS)

    @allowed_posts << ->(uri) { own?(uri.to_s) && uri.path == "/documents.html" }
    page.expect_navigation(timeout: PAGE_TIMEOUT_MS, waitUntil: "domcontentloaded") { page.locator("#document_form input[type=submit][value=Save]").click }
    saved_at = URI(page.url).path
    raise CheckFailed, "not saved, ended on #{saved_at}: #{alert_text(page)}" unless saved_at.match?(%r{\A/documents/\d+\z})

    settle(page)
    saved_at
  ensure
    @uploading = false
  end

  def new_document_link(page)
    page.evaluate(NEW_DOCUMENT_JS)
  end

  # The same link the document's own page uses, fetched from S3 and compared
  def read_back(page, path, text)
    url = page.evaluate("async path => (await (await fetch(path + '.json')).json()).s3_url", arg: path).to_s
    uri = URI(url)
    raise CheckFailed, "its link is to #{uri.host}#{uri.path}, not #{@upload_bucket}" unless upload_bucket?(uri)

    response = Net::HTTP.get_response(uri)
    raise CheckFailed, "S3 answered HTTP #{response.code}" unless response.code == "200"
    raise CheckFailed, "the file came back different" unless response.body.force_encoding("UTF-8") == text

    "#{path}, from #{@upload_bucket}"
  end

  # AWS writes a bucket in the path when its name has dots (ours do), else in the host name
  def upload_bucket?(uri)
    host = "s3.#{@upload_region}.amazonaws.com"
    uri.scheme == "https" &&
      ((uri.host == host && uri.path.start_with?("/#{@upload_bucket}/")) || (uri.host == host && uri.path == "/#{@upload_bucket}") ||
        uri.host == "#{@upload_bucket}.#{host}")
  end

  def click_tabs(page, page_name)
    tabs = page.evaluate(TABS_JS)
    # A page expected to have tabs but showing none is broken, not finished
    return check("#{page_name} > tabs") { raise CheckFailed, "no tabs found on the page" } if tabs.empty?

    tabs.each do |tab|
      name = "#{page_name} > #{tab['label']}"
      check(name) { click_tab(page, tab) } || screenshot(page, name)
    end
  end

  def click_tab(page, tab)
    href = tab["href"]
    link = page.locator(%(main a[href="#{href}"][data-bs-toggle="pill"], main a[href="#{href}"][data-bs-toggle="tab"])).first
    # A grouped tab sits in a dropdown that has to be opened first, as a user would
    link.locator("xpath=ancestor::*[contains(@class,'dropdown')][.//a[@data-bs-toggle='dropdown']][1]//a[@data-bs-toggle='dropdown']").first.click if tab["inMenu"]
    link.click(timeout: SETTLE_TIMEOUT_MS)
    page.wait_for_function(TAB_READY_JS, arg: href, timeout: SETTLE_TIMEOUT_MS)
    raise CheckFailed, "the tab failed to load" if page.query_selector("#{href} .turbo-frame-error")
    raise CheckFailed, "the tab is empty" if page.locator(href).inner_text.strip.empty?

    nil
  end

  def sign_in(page)
    check_pinned(page.goto("#{@site[:url]}#{SIGN_IN_PATH}", timeout: PAGE_TIMEOUT_MS, waitUntil: "domcontentloaded"))
    page.locator("#user_email").fill(@site[:email])
    page.locator("#user_password").fill(@password)
    @sign_in_posts_left = 1
    page.expect_navigation(timeout: PAGE_TIMEOUT_MS, waitUntil: "domcontentloaded") do
      page.locator("form.user-login-form button[type=submit]").click
    end
    path = URI(page.url).path
    raise CheckFailed, "two-factor is on for this user; the smoke user must not need a code" if path.start_with?("/two_factor")
    raise CheckFailed, "sign-in was refused: check the password" if path == SIGN_IN_PATH

    settle(page)
    nil
  ensure
    @sign_in_posts_left = 0
  end

  # Opens a page and checks it is the page asked for, not a redirect: Access Denied and "record not
  # found" both send the user to the dashboard with a 200, so the status alone proves nothing.
  def open_page(page, path, query: nil)
    response = page.goto(["#{@site[:url]}#{path}", query].compact.join("?"), timeout: PAGE_TIMEOUT_MS, waitUntil: "domcontentloaded")
    raise CheckFailed, "HTTP #{response.status}" unless response.status == 200

    check_pinned(response)
    landed = URI(page.url).path
    raise CheckFailed, "redirected to #{landed}: #{alert_text(page)}" unless landed == path

    # The app's own layout rendered, rather than a bare error page
    raise CheckFailed, "the page has no sidebar or content" unless page.locator("#main-wrapper main").count == 1

    settle(page)
    raise CheckFailed, "a tab or section failed to load" if page.query_selector("turbo-frame .turbo-frame-error")

    nil
  end

  # Waits for the tabs and grids on screen to load. Reaching the limit is a failure: something hung.
  def settle(page)
    page.wait_for_load_state(state: "load", timeout: SETTLE_TIMEOUT_MS)
    page.wait_for_function("() => !document.querySelector('turbo-frame[busy]')", timeout: SETTLE_TIMEOUT_MS)
  end

  def alert_text(page)
    alert = page.query_selector("#page_alerts")
    alert ? alert.inner_text.strip.gsub(/\s+/, " ") : "no message"
  end

  # "/funds" => "/funds/11": the first record the list links to
  def first_record_path(page, list_path)
    hrefs = page.eval_on_selector_all("main a[href]", "links => links.map(a => new URL(a.href).pathname)")
    hrefs.find { |href| href.match?(%r{\A#{Regexp.escape(list_path)}/\d+\z}) }
  end

  # Kept locally only (tmp/ is gitignored); it shows the demo firm's screen as it failed
  def screenshot(page, name)
    dir = File.join(@root, "tmp/smoke")
    FileUtils.mkdir_p(dir)
    file = File.join(dir, "#{@site_name}-#{name.gsub(/[^a-z_]+/, '-').gsub(/\A-|-\z/, '')}.png")
    page.screenshot(path: file)
    @out.puts "       screenshot: #{file}"
  rescue Playwright::Error => e
    @out.puts "       no screenshot: #{e.message.lines.first.to_s.strip}"
  end
end
