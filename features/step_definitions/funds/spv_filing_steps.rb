# Steps for features/funds/spv_filings/*.feature and features/security/spv_filings.feature
# (openspec/changes/us-spv-filings/business-rules.md, shared setup). Firm, LP and KYC helpers: spv_steps.rb.
# The clock is moved to 2027, so waits here use the monotonic clock: travel_to freezes Time.now.

module SpvFilingWorld
  RULE_STATES = { "CA" => true, "NY" => true, "TX" => true, "WA" => true, "FL" => false }.freeze
  PROOF = Rails.public_path.join("sample_uploads/address_proof.pdf").to_s
  EASTERN = ActiveSupport::TimeZone["Eastern Time (US & Canada)"]

  def sf_now(date)
    # Before today the browser would drop the session cookie by its expiry (evergreen_session_cookie.rb)
    EvergreenSessionCookie.travelling = true
    travel_to Time.zone.parse("#{date} 12:00")
  end

  def sf_wait(timeout: Capybara.default_max_wait_time)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    begin
      yield
    rescue RSpec::Expectations::ExpectationNotMetError, ActiveRecord::RecordNotFound, Capybara::ElementNotFound,
           *Capybara.current_session.driver.invalid_element_errors
      raise if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

      # KEEP: poll interval of a bounded wait, not a fixed delay
      sleep 0.3
      retry
    end
  end

  # The date as the page may show it: en or en-US, whichever the browser's locale gives
  def sf_date(date)
    date = Date.parse(date.to_s)
    Regexp.union(I18n.l(date, locale: :en), I18n.l(date, locale: :'en-US'))
  end

  # A page of the app, signing in again when a clock move has outlived the session
  def sf_visit(path)
    visit(path)
    return unless page.has_css?("#user_email", wait: 0)

    sr_sign_in(@user)
    visit(path)
  end

  def sf_open_tab(name)
    sf_visit(fund_path(sf_spv(name), tab: "spv-filings-tab"))
    expect(page).to have_css("#spv-filings-tab #spv_offering_details", visible: true)
  end

  def sf_spv(name)
    Fund.find_by!(name:, vehicle_type: "spv")
  end

  def sf_row(label)
    kind = { "Form D" => %w[form_d], "Form D amendment 1" => %w[form_d_amendment] }[label]
    return SpvFiling.find_by!(kind:, fund_id: @spv.id) if kind

    state, word = label.split(/ (?=notice|renewal)/)
    SpvFiling.find_by!(kind: word.start_with?("notice") ? "state_notice" : "state_renewal", fund_id: @spv.id,
                       state: UsStateFilingRule::STATES.key(state))
  end

  def sf_commit(name, place, on)
    @lps ||= {}
    country, state = place.include?("-") ? place.split("-") : [place.presence, nil]
    kyc = spv_kyc(name)
    kyc.update_columns(country_code: country, us_state_code: state)
    FactoryBot.create(:capital_commitment, fund: @spv, entity: @spv.entity, investor: @lps[name][:investor], investor_kyc: kyc, unit_type: "Series A",
                                           folio_committed_amount_cents: 50_000_000, commitment_date: Date.parse(on), fund_close: "First Close")
  end

  # As the e-sign service leaves it: the source marked completed, and a signed copy made at that moment
  def sf_sign(name, on)
    commitment = @spv.capital_commitments.find_by!(investor: @lps[name][:investor])
    file = -> { File.open(PROOF) }
    source = Document.create!(entity: @spv.entity, owner: commitment, name: "Subscription Agreement #{name}", user: @admin, file: file.call)
    source.update_columns(esign_status: "completed")
    copy = Document.create!(entity: @spv.entity, owner: commitment, name: "Subscription Agreement #{name} signed", user: @admin, owner_tag: "Signed",
                            from_template: source, file: file.call)
    copy.update_columns(created_at: EASTERN.parse("#{on} 15:00"))
  end

  def sf_sync
    SpvFilingSync.call(@spv.reload)
  end

  def sf_confirm(on)
    result = SpvFirstSale.confirm(@spv.reload, user: @admin, date: Date.parse(on), reason: "Test setup", entered: true)
    raise result.error unless result.success?
  end

  # Saves the open modal form and waits for the answer
  def sf_submit(button)
    within("#spvFilingModal") { click_button(button) }
  end

  def sf_saved(message)
    expect(page).to have_css("#user_alert", text: message)
    expect(page).to have_no_css("#spvFilingModal")
  end

  def sf_notices(user)
    Noticed::Notification.where(recipient_type: "User", recipient_id: user.id)
                         .where(event_id: Noticed::Event.where(type: "SpvFilingNotifier").select(:id)).map { |n| n.event.params[:message] }
  end

  def sf_person(name)
    { "Priya" => @admin, "Sam" => @sam }.fetch(name) { @lps.fetch(name)[:user] }
  end
end
World(SpvFilingWorld)

After { travel_back }

# ---------------------------------------------------------------- setup

Given("the firm's US SPV {string} on {string}") do |name, date|
  sf_now(date)
  step "I am the admin of an SPV firm"
  @spv = FactoryBot.create(:fund, entity: @entity, name:, currency: "USD", vehicle_type: "spv", market: "us")
  @spv.create_spv_setting!(entity: @entity, exemption: "506b", ic_exemption: "3c1", structure: "llc", formation_state: "DE")
  SpvFilingWorld::RULE_STATES.each do |state, required|
    UsStateFilingRule.create!(state:, required:, days_after_sale: 15, source_url: "https://example.com/#{state}", effective_from: "2026-01-01")
  end
end

Given("another US SPV {string}") do |name|
  @other_spv = FactoryBot.create(:fund, entity: @entity, name:, currency: "USD", vehicle_type: "spv", market: "us")
end

Given("these investors committed to the SPV:") do |table|
  table.hashes.each do |row|
    sf_commit(row["investor"], row["place"], row["signed"].presence || row["committed"])
    sf_sign(row["investor"], row["signed"]) if row["signed"].present?
  end
end

Given("the first sale of the SPV is confirmed as {string}") do |on|
  sf_confirm(on)
end

Given("the SPV's filings were worked out") do
  sf_sync
end

Given("it is now {string}") do |date|
  sf_now(date)
end

Given("the {string} filing was filed on {string} with proof") do |label, on|
  row = sf_row(label)
  row.update!(status: "evidenced", filed_on: on, filed_by: "counsel", accession_number: (row.sec? ? "0001999999-27-000001" : nil))
  sf_sync
end

Given("{string} is no longer an investor in the SPV") do |name|
  @spv.capital_commitments.find_by!(investor: @lps[name][:investor]).destroy!
end

Given("the KYC of {string} now says {string}") do |name, place|
  country, state = place.split("-")
  InvestorKyc.where(investor_id: @lps[name][:investor].id).update_all(country_code: country, us_state_code: state)
end

# ---------------------------------------------------------------- the Filings tab

When("I open the Filings tab of the SPV") do
  sf_open_tab(@spv.name)
end

When("I refresh the filings") do
  sf_open_tab(@spv.name)
  click_button("Refresh filings")
  sf_saved("Filings refreshed")
  expect(page).to have_css("#spv_offering_details")
end

Then("the first sale is proposed as {string} from {string}") do |on, investor|
  within("#spv_confirm_first_sale") do
    expect(page).to have_text(sf_date(on))
    expect(page).to have_text(investor)
  end
  expect(page).to have_css("#spv_first_sale_badge", text: "Confirm first sale")
  expect(find("#spv_offering_details")).to have_text("Not confirmed")
  expect(@spv.reload.first_sale_date).to be_nil
end

# | filing | due | status | note | — exactly these rows, in this order
Then("the Filings tab lists:") do |table|
  sf_wait do
    rows = all("#spv-filings-tab table tbody tr[id^='spv_filing_']").to_a
    expect(rows.size).to eq(table.hashes.size)
    table.hashes.zip(rows).each do |want, row|
      expect(row).to have_text(want["filing"], wait: 0)
      expect(row).to have_text(want["due"].present? ? sf_date(want["due"]) : "—", wait: 0)
      expect(row).to have_text(want["status"], wait: 0)
      want["note"].to_s.split(",").each do |note|
        note = note.strip
        note.start_with?("no ") ? (expect(row).to have_no_text(note.delete_prefix("no "), wait: 0)) : (expect(row).to have_text(note, wait: 0))
      end
    end
  end
end

When("I confirm the first sale") do
  within("#spv_confirm_first_sale") { click_button("Confirm") }
  sf_saved("First sale date saved")
end

Then("the first sale of the SPV is {string}, confirmed by me") do |on|
  expect(page).to have_no_css("#spv_confirm_first_sale")
  expect(page).to have_no_css("#spv_first_sale_badge .badge")
  within("#spv_offering_details") do
    expect(page).to have_text(sf_date(on))
    expect(page).to have_text("Confirmed by #{@admin.full_name}")
  end
end

# button: Enter first sale date, Use another date or Change first sale date
When("I use {string} with date {string} and reason {string}") do |button, on, reason|
  within("#spv-filings-tab") { first(:link, button).click }
  within("#spvFilingModal") do
    find("input[data-locale-date-target='display']").set(on)
    # Filling it in is what leaves the hidden ISO value the server reads
    expect(page).to have_css("input[name='date'][value='#{on}']", visible: :all) if page.has_css?("input[name='date'][value='#{on}']", visible: :all, wait: 2)
    fill_in("reason", with: reason) if reason.present?
  end
  sf_submit("Save date")
end

When("I say the signature is not a sale because {string}") do |reason|
  within("#spv_confirm_first_sale") { click_link("Not a sale") }
  within("#spvFilingModal") { fill_in("reason", with: reason) }
  sf_submit("Mark not a sale")
  sf_saved("Signature marked as not a sale")
end

Then("the filing form says {string}") do |message|
  expect(page).to have_css("#spvFilingModal #spv_form_error .alert-danger", text: message)
end

Then("the change of first sale is recorded from {string} to {string} because {string}") do |from, to, reason|
  sf_wait { expect(@spv.reload.first_sale_date).to eq(Date.parse(to)) }
  audit = @spv.audits.reorder(:id).last
  expect(audit.comment).to eq(reason)
  expect(audit.audited_changes["first_sale_date"].map(&:to_s)).to eq([from, to])
end

Then("the first sale stays {string}") do |on|
  expect(@spv.reload.first_sale_date).to eq(Date.parse(on))
end

Then("the tab warns that an earlier signature exists on {string}") do |on|
  within("#spv_earlier_signature") { expect(page).to have_text(sf_date(on)) }
end

Then("the tab asks for the first sale date and lists no filings") do
  expect(page).to have_css("#spv_enter_first_sale", text: "Enter the date yourself")
  expect(page).to have_css("#spv-filings-tab", text: "No filings yet")
  expect(SpvFiling.where(fund_id: @spv.id).count).to eq(0)
end

Then("the tab warns that {string} has no country or US state") do |name|
  expect(page).to have_css("#spv_unplaced", text: name)
end

When("I mark the offering closed") do
  sf_open_tab(@spv.name)
  click_link("Mark offering closed")
  sf_submit("Mark closed")
  sf_saved("Offering marked closed")
end

When("I set the CIK {string} and offering amount {string}") do |cik, amount|
  sf_open_tab(@spv.name)
  click_link("Filing details")
  within("#spvFilingModal") do
    fill_in("spv_offering[cik]", with: cik)
    fill_in("spv_offering[offering_amount]", with: amount)
  end
  sf_submit("Save details")
  sf_saved("Filing details saved")
end

# ---------------------------------------------------------------- proof

When("I upload proof for {string} filed on {string} by {string} with accession {string}") do |label, on, by, accession|
  sf_open_tab(@spv.name)
  within("#spv_filing_#{sf_row(label).id}") { find("a", text: /proof/i).click }
  within("#spvFilingModal") do
    attach_file("file", SpvFilingWorld::PROOF)
    find("input[data-locale-date-target='display']").set(on)
    select(by, from: "filed_by")
    fill_in("accession_number", with: accession) if accession.present?
  end
  sf_submit("Save proof")
end

When("I save proof for {string} without a file") do |label|
  sf_open_tab(@spv.name)
  within("#spv_filing_#{sf_row(label).id}") { click_link("Upload proof") }
  sf_submit("Save proof")
end

Then("the proof is saved") do
  sf_saved("Proof saved")
end

Then("{string} is still open with no proof") do |label|
  row = sf_row(label)
  expect(row.status).to eq("open")
  expect(row.documents.count).to eq(0)
end

# ---------------------------------------------------------------- list

When("I open the Filings list") do
  sf_visit(funds_path)
  expect(page).to have_css("a.sidebar-link[href='/spv_filings']", visible: :all)
  sf_visit(spv_filings_path)
  expect(page).to have_css("#spv_filings_stats")
end

When("I search the Filings list for {string}") do |text|
  fill_in("search_input", with: text)
  find("#search_input").send_keys(:enter)
end

Then("the Filings list shows {int} filings with cards due {int}, overdue {int}, verified {int}, evidenced {int}") do |rows, due, overdue, verified, evidenced|
  sf_wait do
    expect(all("#spv_filings_frame tbody tr[id^='spv_filing_']").size).to eq(rows)
    { "Due in 30 days" => due, "Overdue" => overdue, "Verified" => verified, "Evidenced" => evidenced }.each do |label, count|
      card = find("#spv_filings_stats .stat-card-accent", text: label, wait: 0)
      expect(card.text).to match(/(\A|\D)#{count}(\D|\z)/)
      expect(card.text.scan(/\d+/).map(&:to_i)).to include(count)
    end
  end
end

Then("the Filings list asks me to confirm the first sale of {string}") do |name|
  expect(page).to have_css("#spv_awaiting_first_sale", text: name)
end

# ---------------------------------------------------------------- jobs and notices

When("the daily filing reminder runs on {string}") do |date|
  sf_now(date)
  SpvFilingReminderJob.perform_now
end

When("the nightly filing run happens") do
  SpvFilingNightlyJob.perform_now
end

Given("{string} is tagged Compliance") do |name|
  sf_person(name).update_columns(tag_list: "Compliance")
end

Given("Sam can view the SPV") do
  @sam.add_role(:employee)
  AccessRight.create!(entity: @entity, owner: @spv, user_id: @sam.id, notify: false, permissions: [:read])
end

Then("{string} has {int} notice(s) about {string}") do |name, count, text|
  sf_wait { expect(sf_notices(sf_person(name)).count { |message| message.include?(text) }).to eq(count) }
end

Then("the calendar shows the deadline {string}") do |text|
  sf_visit(events_path)
  expect(page).to have_text(text)
end

# ---------------------------------------------------------------- ordinary funds

Then("the fund {string} has no Filings tab, no menu entry and no filings") do |name|
  fund = Fund.find_by!(name:)
  visit(fund_path(fund))
  expect(page).to have_css("#documents_tab")
  expect(page).to have_no_css("#spv_filings_tab")
  expect(page).to have_no_css("a.sidebar-link[href='/spv_filings']", visible: :all)
  SpvFilingNightlyJob.perform_now
  expect(SpvFiling.count + SpvOffering.count + SpvSale.count).to eq(0)
end

# ---------------------------------------------------------------- query budget (screens don't slow down with more rows)

When("I count the queries of the Filings {word} with {int} and then {int} filings") do |screen, few, many|
  path = screen == "list" ? spv_filings_path : fund_spv_offering_path(@spv)
  states = UsStateFilingRule::STATES.keys
  counts = [few, many].map do |size|
    states.first(size).each do |state|
      SpvFiling.find_or_create_by!(entity_id: @entity.id, fund: @spv, kind: "state_notice", state:) { |f| f.assign_attributes(due_on: Date.new(2027, 3, 16), triggered_on: Date.new(2027, 3, 1)) }
    end
    # Once to warm caches, then the counted one
    sf_visit("#{path}?per_page=50")
    expect(page).to have_css("tr[id^='spv_filing_']", count: size)
    queries = 0
    counter = ActiveSupport::Notifications.subscribe("sql.active_record") { |*, payload| queries += 1 unless payload[:cached] || payload[:name] == "SCHEMA" }
    sf_visit("#{path}?per_page=50")
    expect(page).to have_css("tr[id^='spv_filing_']", count: size)
    ActiveSupport::Notifications.unsubscribe(counter)
    queries
  end
  @query_counts = counts
end

Then("the number of queries stays the same") do
  # The page around the list (sidebar counters, background requests) varies by a few
  expect(@query_counts.last - @query_counts.first).to be <= 5
end

Given("the first sale of {string} is confirmed as {string}") do |name, on|
  SpvFirstSale.confirm(sf_spv(name), user: @admin, date: Date.parse(on), entered: true)
end

# ---------------------------------------------------------------- state rules

Given("my firm has its own rule for {string} of {int} days") do |state, days|
  UsStateFilingRule.create!(entity: @entity, state:, required: true, days_after_sale: days, effective_from: "2026-01-01")
end

When("I save a firm rule for {string} with {string} days in force from {string}") do |state, days, from|
  sf_visit(us_state_filing_rules_path)
  click_link("New rule")
  select("#{UsStateFilingRule.state_name(state)} (#{state})", from: "us_state_filing_rule_state")
  select("Yes", from: "us_state_filing_rule_required")
  fill_in("us_state_filing_rule_days_after_sale", with: days)
  all("input[data-locale-date-target='display']").last.set(from)
  click_button("Save")
end

Then("the state rule is saved") do
  expect(page).to have_css(".alert", text: "Rule saved")
end

Then("the state rule is refused with {string}") do |message|
  expect(page).to have_css(".alert-danger", text: message)
end

Given("Orion's US SPV {string} sold to an investor in {string} on {string}") do |name, state, on|
  mine = [@entity, @spv, @admin]
  @entity = @orion
  @admin = @orion_admin
  @spv = @orion_spv = FactoryBot.create(:fund, entity: @orion, name:, currency: "USD", vehicle_type: "spv", market: "us")
  sf_commit("Olga", "US-#{state}", on)
  sf_confirm(on)
  @entity, @spv, @admin = mine
end

Then("Orion's {string} filing is due {string}") do |state, on|
  expect(SpvFiling.find_by!(fund_id: @orion_spv.id, kind: "state_notice", state:).due_on).to eq(Date.parse(on))
end

Given("CapHive's default rules are loaded from the research") do
  UsStateFilingRule.delete_all
  UsStateRuleSeed.call(execute: true)
end

Then("loading the default rules again changes nothing") do
  # One default per state; a recorded review added a second version for its state
  defaults = UsStateFilingRule.where(entity_id: nil)
  expect(defaults.distinct.count(:state)).to eq(54)
  expect { UsStateRuleSeed.call(execute: true) }.not_to(change(defaults, :count))
end

# Reviews of default rules are kept by CapHive support
When("CapHive support records a legal review for {string}") do |state|
  support = @support_user_for_rules ||= FactoryBot.create(:user, entity: @entity).tap { |u| u.add_role(:support) }
  sr_sign_in(support)
  visit(us_state_filing_rules_path(search: UsStateFilingRule.state_name(state)))
  click_button("Record legal review")
  expect(page).to have_css(".alert", text: "Legal review recorded")
  sr_sign_in(@admin)
end

Given("NY renews every {int} months") do |months|
  UsStateFilingRule.find_by!(state: "NY").update!(renewal_months: months)
end

When("I open the {string} filing") do |label|
  sf_visit(spv_filing_path(sf_row(label)))
  expect(page).to have_css("#spv_filing_detail .card")
end

Then("the filing page shows {string}") do |text|
  expect(page).to have_css("#spv_filing_detail", text:)
end

# ---------------------------------------------------------------- the SEC check (WebMock, @edgar-http)

# The SEC is never reached: any address not stubbed fails the scenario
Around("@edgar-http") do |_scenario, block|
  require "webmock/cucumber"
  WebMock.enable!
  WebMock.disable_net_connect!(allow_localhost: true)
  allow_agent = SecEdgarClient.method(:user_agent)
  SecEdgarClient.define_singleton_method(:user_agent) { "CapHive tests" }
  block.call
ensure
  SecEdgarClient.define_singleton_method(:user_agent, allow_agent) if allow_agent
  WebMock.reset!
  WebMock.allow_net_connect!
  WebMock.disable!
end

module SpvEdgarStub
  SUBMISSIONS = "https://data.sec.gov/submissions/CIK0001999999.json".freeze
  DOCUMENT = "https://www.sec.gov/Archives/edgar/data/1999999/000199999927000001/primary_doc.xml".freeze

  # changes: replacements in the Form D's XML and in the list of filings
  def sf_edgar(filed: "2027-03-12", changes: {})
    xml = file_fixture_text("primary_doc.xml")
    changes.each { |from, to| raise "#{from} is not in the fixture" unless xml.sub!(from, to) }
    WebMock.stub_request(:get, SUBMISSIONS).to_return(status: 200, body: file_fixture_text("submissions.json").sub("2027-03-12", filed))
    WebMock.stub_request(:get, DOCUMENT).to_return(status: 200, body: xml)
  end

  def file_fixture_text(name)
    Rails.root.join("test/fixtures/edgar", name).read
  end
end
World(SpvEdgarStub)

Given("the SPV has CIK {string} and an offering of {int} dollars") do |cik, amount|
  SpvOffering.for(@spv.reload).update!(cik: cik.presence, offering_amount: amount)
end

Given("the SEC's record holds a matching Form D") { sf_edgar }

Given("the SEC's record holds a Form D filed on {string}") { |on| sf_edgar(filed: on) }

Given("the SEC's record holds a Form D that claims 506\\(c)") { sf_edgar(changes: { "06b" => "06c" }) }

Given("the SEC answers with {string}") do |answer|
  WebMock.stub_request(:get, SpvEdgarStub::SUBMISSIONS)
         .to_return(answer == "junk" ? { status: 200, body: "<html>not json" } : { status: answer.to_i })
end

Given("the SEC's Form D is not readable") do
  sf_edgar
  WebMock.stub_request(:get, SpvEdgarStub::DOCUMENT).to_return(status: 200, body: "<edgarSubmission><broken>")
end

Given("CapHive now holds the exemption 506\\(c)") do
  @spv.spv_setting.update!(exemption: "506c")
end

Given("the accession number entered for the Form D is wrong") do
  sf_row("Form D").update!(accession_number: "0001999999-27-000777")
end

When("I press Check again") do
  click_button("Check again")
end

When("the weekly SEC check runs on {string}") do |date|
  sf_now(date)
  SpvFormDSweepJob.perform_now
end

Then("the SEC check tells me {string}") do |message|
  expect(page).to have_css("#user_alert", text: message)
end

Then("the filing shows as {string}") do |status|
  expect(page).to have_css("#spv_filing_detail .card-header .badge", exact_text: status)
end

Then("the comparison shows:") do |table|
  table.hashes.each do |row|
    line = find("#spv_comparison tbody tr", text: /\A#{Regexp.escape(row['field'])}/)
    expect(line).to have_text(row["result"])
    expect(line).to have_text(row["sec"]) if row["sec"].present?
  end
end

Then("the filing page has no Check again button") do
  expect(page).to have_css("#spv_rule")
  expect(page).to have_no_button("Check again")
end

Then("the page asks for the CIK") do
  expect(page).to have_css("#spv_needs_cik")
end

Then("the SEC was not asked") do
  expect(WebMock::RequestRegistry.instance.times_executed(WebMock::RequestPattern.new(:any, /sec\.gov/))).to eq(0)
end

Then("the check history has {int} earlier check(s)") do |count|
  expect(page).to have_css("#spv_check_history tbody tr", count:)
end

# ---------------------------------------------------------------- who may do what

Then("the filings screens of the SPV are refused to me") do
  row = sf_row("Form D")
  [spv_filings_path, spv_filing_path(row), evidence_spv_filing_path(row), fund_spv_offering_path(@spv)].each do |path|
    visit(path)
    expect(page).to have_text("Access Denied")
    expect(page).to have_no_css("[id^='spv_filing_#{row.id}'], #spv_offering_details, #spvFilingModal, #spv_filing_detail .card")
  end
end

Then("every action I post on the filing and the SPV is refused") do
  row = sf_row("Form D")
  before = [row.attributes, @spv.reload.first_sale_date, SpvOffering.for(@spv).attributes]
  browser_submit(:post, evidence_spv_filing_path(row), filed_on: "2027-03-02", filed_by: "gp", accession_number: "0001999999-27-000001")
  browser_submit(:patch, not_required_spv_filing_path(row), reason: "forged")
  browser_submit(:post, verify_spv_filing_path(row))
  browser_submit(:patch, first_sale_fund_spv_offering_path(@spv), decision: "change", date: "2027-02-01", reason: "forged")
  browser_submit(:patch, fund_spv_offering_path(@spv), spv_offering: { cik: "1234567" })
  browser_submit(:patch, close_fund_spv_offering_path(@spv))
  browser_submit(:post, refresh_fund_spv_offering_path(@spv))
  expect([row.reload.attributes, @spv.reload.first_sale_date, SpvOffering.for(@spv).attributes]).to eq(before)
end

Then("I can see the filings of the SPV but no buttons to change them") do
  sf_visit(fund_path(@spv, tab: "spv-filings-tab"))
  expect(page).to have_css("#spv-filings-tab tr[id^='spv_filing_']")
  within("#spv-filings-tab") do
    expect(page).to have_no_button("Refresh filings")
    expect(page).to have_no_link("Upload proof")
    expect(page).to have_no_link("Filing details")
  end
end

When("I post a state rule for {string} with {int} days, asking for the default {word}") do |state, days, default|
  browser_submit(:post, us_state_filing_rules_path, default: default == "too" ? "true" : "", us_state_filing_rule:
    { state:, required: "true", days_after_sale: days, effective_from: "2027-03-01", entity_id: "" })
end

Then("no state rule was added") do
  expect(UsStateFilingRule.count).to eq(SpvFilingWorld::RULE_STATES.size)
end

Then("the proof of {string} can't be opened by {string}") do |label, name|
  proof = sf_row(label).documents.first
  expect(proof).to be_present
  sr_sign_in(sf_person(name))
  visit(document_path(proof))
  expect(page).to have_text("Access Denied")
end

Then("Orion sees only its own filings") do
  visit(spv_filings_path)
  expect(page).to have_css("#spv_filings_frame", text: "Orion SPV")
  expect(page).to have_no_text("Northstar SPV I")
  visit(spv_filing_path(sf_row("Form D")))
  expect(page).to have_text("Access Denied")
end

# What every e-sign provider calls when the last signer has signed (WithESignatures#signature_completed)
When("the last signer signs the agreement of {string}") do |name|
  commitment = @spv.capital_commitments.find_by!(investor: @lps[name][:investor])
  document = File.open(SpvFilingWorld::PROOF) do |file|
    Document.create!(entity: @spv.entity, owner: commitment, name: "Subscription Agreement #{name}", user: @admin, file:)
  end
  document.update_columns(esign_status: "requested")
  expect(document.signature_completed(SpvFilingWorld::PROOF)).to be(true)
end
