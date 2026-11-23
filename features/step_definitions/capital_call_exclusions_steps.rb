# Excluded investors in a capital call — openspec/changes/capital-call-excluded-investors/business-rules.md
# Amounts in steps are ₹ crore (1 cr = 10^9 cents) unless the step says rupees.

module CapitalCallExclusionsHelpers
  CRORE_CENTS = 10**9

  def exclusion_folios
    @exclusion_folios ||= {}
  end

  # "A" / "Asha Investments" / "F-001" → the commitment
  def exclusion_commitment(key)
    exclusion_folios.fetch(key) { raise "No commitment #{key.inspect} in #{exclusion_folios.keys}" }.reload
  end

  def create_exclusion_investor(name)
    investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name:)
    FactoryBot.create(:investor, investor_entity_id: investor_entity.id, entity_id: @entity.id, investor_name: name)
  end

  def create_exclusion_commitment(fund, key, name, crore, fund_close, folio_currency: fund.currency, folio_cents: nil)
    investor = create_exclusion_investor(name)
    commitment = FactoryBot.build(:capital_commitment, fund:, entity: fund.entity, investor:, unit_type: "Series A",
                                                       folio_id: "F-#{format('%03d', exclusion_folios.values.uniq.size + 1)}", fund_close:, folio_currency:,
                                                       orig_folio_committed_amount_cents: folio_cents || (crore.to_d * CRORE_CENTS),
                                                       commitment_date: Date.new(2026, 11, 1))
    result = CapitalCommitmentCreate.call(capital_commitment: commitment)
    raise "Commitment #{name} not created: #{commitment.errors.full_messages}" unless result.success?

    exclusion_folios[key] = commitment
    exclusion_folios[name] = commitment
    commitment
  end

  def create_icp_entry(commitment, percent)
    AccountEntry.create!(entity_id: commitment.entity_id, fund_id: commitment.fund_id, capital_commitment: commitment,
                         investor_id: commitment.investor_id, folio_id: commitment.folio_id,
                         name: "Investable Capital Percentage", entry_type: "Investable Capital",
                         reporting_date: Date.new(2026, 9, 30), amount_cents: percent.to_d)
  end

  def exclusion_fund(name, entity: @entity)
    FactoryBot.create(:fund, entity:, name:, currency: "INR", unit_types: "Series A")
  end

  # "A=4.00,B=3.00,C=none" → [["A", "4.00"], ...]
  def exclusion_pairs(list)
    list.split(",").map { |pair| pair.split("=", 2).map(&:strip) }
  end

  # Compares at the precision the expectation is written in ("3.1875" → 4 decimals)
  def expect_crore(actual_cents, expected, label)
    decimals = expected.include?(".") ? expected.split(".").last.size : 0
    actual = (actual_cents.to_d / CRORE_CENTS).round(decimals).to_d
    expect(actual).to eq(expected.to_d), "#{label}: expected #{expected} cr, got #{actual.to_s('F')} cr"
  end

  def exclusion_remittance(key)
    @capital_call.capital_remittances.find_by(capital_commitment_id: exclusion_commitment(key).id)
  end

  # "basis=commitment;pct=10;closes=All;excluded=C;cover=on" — see the feature for the keys
  def build_exclusion_call(spec, fund: @fund)
    opts = spec.split(";").to_h { |kv| kv.split("=", 2).map(&:strip) }
    closes = opts.fetch("closes", "All").split("|")
    call = CapitalCall.new(fund:, entity: fund.entity, name: "Exclusions #{SecureRandom.hex(3)}",
                           call_date: Date.new(2026, 11, 15), due_date: Date.new(2026, 11, 30),
                           fund_closes: closes, percentage_called: 0)
    if opts["basis"] == "icp"
      call.call_basis = "Investable Capital Percentage"
      call.amount_to_be_called_cents = opts["amount_inr"] ? opts["amount_inr"].to_d * 100 : opts.fetch("amount").to_d * CRORE_CENTS
    elsif opts["basis"] == "upload"
      call.call_basis = "Upload"
    else
      call.call_basis = "Percentage of Commitment"
      first = opts["first"] || opts.fetch("pct", "0")
      second = opts["second"] || opts.fetch("pct", "0")
      call.close_percentages = { "First Close" => first, "Second Close" => second }
    end
    call.excluded_commitment_ids = opts["excluded"].to_s.split("|").map { |k| exclusion_folios.fetch(k).id }
    call.cover_shortfall = { "on" => true, "off" => false }[opts["cover"]]
    call
  end
end
World(CapitalCallExclusionsHelpers)

Given("the Acme exclusions fund") do
  @fund = exclusion_fund("Acme Growth Fund")
  [["A", "Asha Investments", 40, "First Close"], ["B", "Bharat Holdings", 30, "First Close"],
   ["C", "Chitra Family Trust", 20, "Second Close"], ["D", "Dev Ventures", 10, "Second Close"]].each do |key, name, crore, close|
    create_exclusion_commitment(@fund, key, name, crore, close)
  end
end

Given("investable capital percentages of {string}") do |list|
  exclusion_pairs(list).each { |key, pct| create_icp_entry(exclusion_commitment(key), pct) }
end

Given("{string} has no investable capital percentage") do |key|
  AccountEntry.where(capital_commitment_id: exclusion_commitment(key).id, name: "Investable Capital Percentage").delete_all
end

# Capital called in an earlier Upload call, per folio, in crore — this is what "room" subtracts (D9)
Given("earlier calls of {string}") do |list|
  earlier = CapitalCall.new(fund: @fund, entity: @fund.entity, name: "Earlier call #{SecureRandom.hex(3)}", call_basis: "Upload",
                            call_date: Date.new(2026, 6, 1), due_date: Date.new(2026, 6, 30), percentage_called: 0)
  expect(CapitalCallCreate.call(capital_call: earlier).success?).to be(true)
  exclusion_pairs(list).each do |key, crore|
    cc = exclusion_commitment(key)
    cr = CapitalRemittance.new(capital_call: earlier, fund: @fund, entity: @fund.entity, investor: cc.investor, capital_commitment: cc,
                               folio_id: cc.folio_id, folio_call_amount_cents: crore.to_d * CRORE_CENTS, status: "Pending", created_by: "Upload")
    expect(CapitalRemittanceCreate.call(capital_remittance: cr).success?).to be(true)
  end
end

Given("an equal fund of four investors with {string} each and investable capital {string}") do |crore, pct|
  @fund = exclusion_fund("Equal Fund")
  %w[P Q R S].each do |key|
    cc = create_exclusion_commitment(@fund, key, "Investor #{key}", crore, "First Close")
    create_icp_entry(cc, pct)
  end
end

Given("the Acme exclusions fund with Dev Ventures in USD {string} at {string} rupees per dollar") do |dollars, rate|
  @fund = exclusion_fund("Acme Growth Fund")
  ExchangeRate.create!(entity_id: @fund.entity_id, from: "USD", to: "INR", rate: rate.to_d, as_of: Date.new(2026, 11, 1))
  [["A", "Asha Investments", 40, "First Close"], ["B", "Bharat Holdings", 30, "First Close"],
   ["C", "Chitra Family Trust", 20, "Second Close"]].each do |key, name, crore, close|
    create_exclusion_commitment(@fund, key, name, crore, close)
  end
  create_exclusion_commitment(@fund, "D", "Dev Ventures", nil, "Second Close", folio_currency: "USD",
                                                                               folio_cents: dollars.delete(",").to_d * 100)
end

Given("another fund of the firm with commitment {string}") do |name|
  @other_fund = exclusion_fund("Acme Venture Fund")
  create_exclusion_commitment(@other_fund, name, name, 5, "First Close")
end

When("an exclusions call {string} is created") do |spec|
  @capital_call = build_exclusion_call(spec)
  @call_result = CapitalCallCreate.call(capital_call: @capital_call)
  @capital_call.reload if @capital_call.persisted?
end

Then("the call is created") do
  expect(@call_result.success?).to be(true), "Call not created: #{@capital_call.errors.full_messages}"
end

Then("the call is refused with {string}") do |message|
  expect(@call_result.success?).to be(false)
  expect(@capital_call.errors.full_messages).to include(message)
  expect(@capital_call).not_to be_persisted
end

Then("the remittances are {string}") do |list|
  @capital_call.reload
  exclusion_pairs(list).each do |key, expected|
    rem = exclusion_remittance(key)
    if expected == "none"
      expect(rem).to be_nil, "#{key} should have no remittance"
    else
      expect(rem).to be_present, "#{key} has no remittance"
      expect_crore(rem.computed_amount_cents, expected, key)
    end
  end
end

Then("the remittances in rupees are {string}") do |list|
  exclusion_pairs(list).each do |key, expected|
    rem = exclusion_remittance(key)
    if expected == "none"
      expect(rem).to be_nil
    else
      expect((rem.computed_amount_cents / 100).round(2)).to eq(expected.to_d), "#{key}: #{rem.computed_amount_cents / 100}"
    end
  end
end

Then("the remittance percentages are {string}") do |list|
  exclusion_pairs(list).each do |key, expected|
    expect(exclusion_remittance(key).percentage.round(4)).to eq(expected.to_d), "#{key} percentage"
  end
end

Then("the folio amount of {string} is {string} dollars") do |key, dollars|
  expect(exclusion_remittance(key).folio_call_amount_cents / 100).to eq(dollars.delete(",").to_d)
end

Then("the call has {int} remittances") do |count|
  expect(@capital_call.capital_remittances.count).to eq(count)
end

Then("the call shortfall is {string}") do |list|
  shortfall = @capital_call.reload.allocation_summary.fetch("shortfall")
  exclusion_pairs(list).each { |source, expected| expect_crore(shortfall.fetch(source), expected, "shortfall #{source}") }
end

Then("the call summary has target {string}, called {string} and {int} passes") do |target, called, passes|
  summary = @capital_call.reload.allocation_summary
  expect_crore(summary["target_cents"], target, "target")
  expect_crore(summary["called_cents"], called, "called")
  expect(summary["passes"]).to eq(passes)
end

Then("the call summary lists {string} as excluded with base {string}") do |key, base|
  row = @capital_call.reload.allocation_summary["excluded"].find { |r| r["commitment_id"] == exclusion_commitment(key).id }
  expect(row).to be_present
  expect_crore(row["base_cents"], base, "excluded base")
end

# "base=3.00;excluded=0.75;capped=0.30;cut=0;room=;capital=4.05;rounding_rupees=0.01"
Then("the breakdown of {string} is {string}") do |key, spec|
  b = exclusion_remittance(key).allocation_breakdown
  expect(b).to be_present, "#{key} has no breakdown"
  spec.split(";").each do |kv|
    field, expected = kv.split("=", 2)
    case field
    when "base" then expect_crore(b["base_cents"], expected, "base")
    when "excluded" then expect_crore(b["excluded_share_cents"], expected, "excluded share")
    when "capped" then expect_crore(b["capped_share_cents"].sum, expected, "capped share")
    when "cut" then expect_crore(b["cap_cut_cents"], expected, "cap cut")
    when "room" then expect_crore(b["room_cents"], expected, "room")
    when "capital" then expect_crore(b["capital_cents"], expected, "capital")
    when "rounding_rupees" then expect((b["rounding_cents"].to_d / 100).round(2)).to eq(expected.to_d)
    when "excluded_names" then expect(b["excluded_names"]).to eq(expected.split("|"))
    when "capped_names" then expect(b["capped_names"].flatten).to eq(expected.split("|"))
    end
  end
end

Then("no remittance has a breakdown") do
  expect(@capital_call.capital_remittances.where.not(allocation_breakdown: nil).count).to eq(0)
end

When("the call is recomputed") do
  @amounts_before = @capital_call.capital_remittances.order(:id).pluck(:computed_amount_cents)
  CapitalRemittancesRecomputeFeesJob.perform_now(@capital_call.id, @user.id)
  @capital_call.reload
end

Then("the amounts are unchanged") do
  expect(@capital_call.capital_remittances.order(:id).pluck(:computed_amount_cents)).to eq(@amounts_before)
end

# A call that existed before the release: cap_at_undrawn is false on every such row (D4)
Given("the call was created before the release") do
  # attr_readonly guards it in the app; the test sets it the way the migration left old rows
  CapitalCall.where(id: @capital_call.id).update_all(cap_at_undrawn: false)
  @capital_call.reload
end

Given("{string} has a zero folio commitment") do |key|
  # Seen on dev data: committed_amount_cents set, folio_committed_amount_cents 0 (a remittance can't be saved for it)
  exclusion_commitment(key).update_columns(folio_committed_amount_cents: 0)
end

Then("the breakdown of {string} adds up exactly") do |key|
  rem = exclusion_remittance(key)
  b = rem.allocation_breakdown
  lines = b["base_cents"].to_d + b["excluded_share_cents"].to_d - b["cap_cut_cents"].to_d +
          b["capped_share_cents"].sum(BigDecimal(0), &:to_d) + b["rounding_cents"].to_d
  expect(lines.round(2)).to eq(b["capital_cents"].to_d.round(2))
  expect(b["capital_cents"].to_d).to eq(rem.computed_amount_cents)
end

# ── Screens (phase 2) ─────────────────────────────────────────────────────────────────────────

module CapitalCallExclusionsUiHelpers
  # Select2 multi-select: pick options by their visible text, then fire jQuery's change (what Select2 does)
  def select2_pick(select_id, texts)
    page.execute_script(<<~JS)
      var sel = document.getElementById(#{select_id.to_json});
      var wanted = #{Array(texts).to_json};
      Array.from(sel.options).forEach(function (o) { if (wanted.indexOf(o.text) >= 0) o.selected = true; });
      if (window.jQuery) { window.jQuery(sel).trigger('change'); } else { sel.dispatchEvent(new Event('change', { bubbles: true })); }
    JS
  end

  def exclusion_option(key)
    cc = exclusion_commitment(key)
    "#{cc.investor_name} – #{cc.folio_id}"
  end

  def preview_frame
    find("turbo-frame#allocation_preview")
  end

  # An integration session signed in through the sign-in form, for direct requests that bypass the screens
  # (E18 and the security rows) — the same pattern as bank_detail_change_steps.rb
  def direct_session(user)
    session = ActionDispatch::Integration::Session.new(Rails.application)
    session.host! URI(Capybara.app_host.to_s).host if Capybara.app_host
    session.post("/users/sign_in", params: { user: { email: user.email, password: "password" } })
    session
  end

  def count_queries(&)
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &)
    count
  end

  # The query string the form's preview sends, from the same spec the model steps use
  def preview_query(spec)
    call = build_exclusion_call(spec)
    params = { fund_id: @fund.id, capital_call: {
      call_basis: call.call_basis, fund_closes: call.fund_closes, close_percentages: call.close_percentages,
      amount_to_be_called: call.amount_to_be_called_cents / 100, call_date: call.call_date, due_date: call.due_date,
      excluded_commitment_ids: call.excluded_commitment_ids, cover_shortfall: call.cover_shortfall.to_s
    } }
    allocation_preview_capital_calls_path(params)
  end
end
World(CapitalCallExclusionsUiHelpers)

When("I open the new call form for the fund") do
  allow(UpdateDocumentFolderPathJob).to receive(:perform_later).and_return(nil)
  visit(new_capital_call_path(capital_call: { fund_id: @fund.id }))
  click_on("Classic Form")
end

When("I choose the call basis {string}") do |basis|
  select basis, from: "capital_call[call_basis]"
end

When("I set the close percentages to {string}") do |pct|
  ['First Close', 'Second Close'].each { |close| fill_in "capital_call[close_percentages][#{close}]", with: pct }
end

When("I set the amount to be called to {string} rupees") do |rupees|
  fill_in "capital_call[amount_to_be_called]", with: rupees
end

When("I exclude {string}") do |keys|
  select2_pick("capital_call_excluded_commitment_ids", keys.split("|").map { |k| exclusion_option(k) })
end

Then("the allocation preview shows {string}") do |text|
  within(preview_frame) { expect(page).to have_content(text) }
end

Then("the allocation preview shows {string} for {string}") do |text, key|
  within(preview_frame) do
    row = find("tr", text: exclusion_commitment(key).folio_id)
    expect(row).to have_content(text)
  end
end

Then("the shortfall checkbox is shown and {word}") do |state|
  expect(page).to have_field("Other investors make up any shortfall", checked: state == "ticked")
end

Then("the shortfall checkbox is hidden") do
  expect(page).to have_no_field("Other investors make up any shortfall")
end

Then("the shortfall line reads {string}") do |text|
  expect(find("[data-call-allocation-preview-target='totalLine']")).to have_text(text)
end

When("I {word} the shortfall checkbox") do |action|
  action == "tick" ? check("Other investors make up any shortfall") : uncheck("Other investors make up any shortfall")
end

When("I name the call {string} and save it") do |name|
  fill_in "capital_call_name", with: name
  fill_in "capital_call_call_date", with: "2026-11-15"
  fill_in "capital_call_due_date", with: "2026-11-30"
  click_on("Save")
end

Then("the excluded investors field is hidden") do
  expect(page).to have_css("#excluded-investors-container.d-none", visible: :all)
end

When("I open the call's Allocation tab") do
  visit(capital_call_path(@capital_call))
  click_on("Allocation")
  expect(page).to have_css("turbo-frame#allocation_tab table")
end

Then("the Allocation tab shows {string} for {string}") do |text, key|
  # The tab's frame is lazy: wait for its table before reading rows
  unless page.has_css?("turbo-frame#allocation_tab table")
    puts "DBG url=#{page.current_url} active=#{page.evaluate_script("Array.from(document.querySelectorAll('.nav-link.active')).map(e => e.getAttribute('href')).join(',')")}"
    puts "DBG frame=#{page.evaluate_script("(function(){var f=document.querySelector('turbo-frame#allocation_tab'); return f ? (f.getAttribute('src')+' complete='+f.hasAttribute('complete')+' busy='+f.hasAttribute('busy')+' html='+f.innerHTML.slice(0,200)) : 'none'})()")}"
  end
  expect(page).to have_css("turbo-frame#allocation_tab table")
  within("turbo-frame#allocation_tab") do
    expect(find("tr", text: exclusion_commitment(key).folio_id)).to have_content(text)
  end
end

Then("the Allocation tab totals read {string}") do |text|
  within("turbo-frame#allocation_tab tfoot") { expect(page).to have_content(text) }
end

Then("the Allocation card {string} reads {string}") do |subtitle, value|
  within("turbo-frame#allocation_tab #allocation_stats") do
    expect(find(".card", text: subtitle)).to have_css("h2", text: value)
  end
end

When("I search the Allocation tab for the folio of {string}") do |key|
  within("turbo-frame#allocation_tab") { find(".dt-search input").fill_in(with: exclusion_commitment(key).folio_id) }
end

Then("the Allocation tab lists only {string}") do |key|
  within("turbo-frame#allocation_tab table#capital_call_allocation tbody") do
    expect(page).to have_css("tr", count: 1)
    expect(page).to have_css("td", text: exclusion_commitment(key).folio_id, exact_text: true)
  end
end

Then("the Allocation explanation includes {string}") do |text|
  within("turbo-frame#allocation_tab #allocation_explanation") { expect(page).to have_content(text) }
end

# The row's working is the tooltip title on its final amount (lines joined by <br>)
Then("the working for {string} includes {string}") do |key, text|
  within("turbo-frame#allocation_tab") do
    row = find("tr", text: exclusion_commitment(key).folio_id)
    title = row.find(".allocation-working-trigger", visible: :all)["data-bs-original-title"].presence ||
            row.find(".allocation-working-trigger", visible: :all)["title"]
    expect(CGI.unescapeHTML(title.to_s.gsub("<br>", " | "))).to include(text)
  end
end

Then("the call page has no Allocation tab") do
  visit(capital_call_path(@capital_call))
  expect(page).to have_no_link("Allocation")
end

When("I open the remittance of {string}") do |key|
  visit(capital_remittance_path(exclusion_remittance(key)))
end

Then("the remittance shows the line {string}") do |text|
  within(:xpath, "//h5[contains(.,'How this amount was worked out')]/ancestor::div[contains(concat(' ', normalize-space(@class), ' '), ' card ')][1]") do
    expect(page).to have_content(text)
  end
end

Then("the remittance has no breakdown card") do
  expect(page).to have_no_content("How this amount was worked out")
end

When("I open the edit form of the call") do
  visit(edit_capital_call_path(@capital_call))
  click_on("Classic Form")
end

Then("the edit form lists the excluded investors as {string}") do |text|
  expect(page).to have_content("Excluded investors")
  expect(page).to have_content(text)
  expect(page).to have_no_css("#capital_call_excluded_commitment_ids", visible: :all)
end

When("a direct request changes the call's excluded investors to {string}") do |keys|
  session = direct_session(@user)
  ids = keys.split("|").map { |k| exclusion_commitment(k).id }
  session.patch(capital_call_path(@capital_call), params: { capital_call: { excluded_commitment_ids: ids, cover_shortfall: "false" } })
end

Then("the call's excluded investors are still {string}") do |keys|
  expect(@capital_call.reload.excluded_commitment_ids).to eq(keys.split("|").map { |k| exclusion_commitment(k).id }.sort)
end

Given("the fund has {int} more commitments of {string} crore") do |count, crore|
  count.times { |i| create_exclusion_commitment(@fund, "M#{i + 1}", "More Investor #{format('%02d', i + 1)}", crore, "First Close") }
end

Given("a commitment named {string} of {string} crore") do |name, crore|
  create_exclusion_commitment(@fund, name, name, crore, "First Close")
end

Then("the allocation preview for {string} runs at most {int} database queries") do |spec, budget|
  path = preview_query(spec)
  visit("about:blank")
  count = count_queries { visit(path) }
  expect(page).to have_css("table")
  expect(count).to be <= budget, "preview: #{count} queries, budget #{budget}"
end

When("I apply the call to {string}") do |closes|
  select2_pick("capital_call_fund_closes", closes.split("|"))
end

Then("opening the Allocation tab runs at most {int} database queries") do |budget|
  # A blank page first, so frames the previous page reloads in the background aren't counted
  visit("about:blank")
  count = count_queries { visit(allocation_capital_call_path(@capital_call)) }
  expect(page).to have_css("table")
  expect(count).to be <= budget, "allocation tab: #{count} queries, budget #{budget}"
end

# ── Journey, notices, later changes and security (phase 3) ───────────────────────────────────

Given("commitment {string} of {string} named {string} joins the {string} later") do |key, crore, name, close|
  # CapitalCommitmentCreate runs CapitalCommitmentRemittanceJob (inline in tests), which adds the folio to existing calls
  create_exclusion_commitment(@fund, key, name, crore, close)
  @capital_call.reload
end

Given("every exclusions investor has a contact who receives capital call notices") do
  @exclusion_contacts = {}
  %w[A B C D].each do |key|
    investor = exclusion_commitment(key).investor
    user = FactoryBot.create(:user, entity: investor.investor_entity)
    InvestorAccess.create!(investor:, user:, entity_id: investor.entity_id, first_name: user.first_name,
                           last_name: user.last_name, email: user.email, approved: true)
    @exclusion_contacts[key] = user
  end
end

When("the call is approved and its notices and reminders are sent") do
  @capital_call.update_columns(approved: true, send_call_notice_flag: true)
  CapitalCallJob.perform_now(@capital_call.id, "Notify", @user.id)
  @capital_call.reload.reminder_capital_call(@user.id)
end

Then("{string} received call notices") do |keys|
  keys.split("|").each do |key|
    count = Noticed::Notification.where(recipient: @exclusion_contacts.fetch(key)).count
    expect(count).to be_positive, "#{key}'s contact got no notification"
  end
end

Then("{string} received nothing") do |key|
  expect(Noticed::Notification.where(recipient: @exclusion_contacts.fetch(key)).count).to eq(0)
end

When("{string}'s contact opens their remittance") do |key|
  log_in(@exclusion_contacts.fetch(key))
  visit(capital_remittance_path(exclusion_remittance(key)))
end

Then("the remittance does not name {string}") do |name|
  expect(page).to have_no_content(name)
end

# Security rows: direct requests through a signed-in integration session
Given("a user of another firm") do
  other = FactoryBot.create(:entity, entity_type: "Investment Fund", name: "Beacon Partners")
  @other_firm_user = FactoryBot.create(:user, entity: other)
  @other_firm_user.add_role(:company_admin)
  other_fund = FactoryBot.create(:fund, entity: other, name: "Beacon Fund I", currency: "INR", unit_types: "Series A")
  investor = FactoryBot.create(:investor, investor_entity_id: FactoryBot.create(:entity, entity_type: "Investor").id,
                                          entity_id: other.id, investor_name: "Zeta LP")
  cc = FactoryBot.build(:capital_commitment, fund: other_fund, entity: other, investor:, unit_type: "Series A", folio_id: "Z-001",
                                             fund_close: "First Close", orig_folio_committed_amount_cents: 5 * CapitalCallExclusionsHelpers::CRORE_CENTS,
                                             commitment_date: Date.new(2026, 11, 1))
  CapitalCommitmentCreate.call(capital_commitment: cc)
  exclusion_folios["Z"] = cc
end

Given("a read-only employee of the firm") do
  @readonly_user = FactoryBot.create(:user, entity: @entity)
  @readonly_user.add_role(:employee)
end

When("{word} requests the allocation preview for {string} directly") do |who, spec|
  user = { "outsider" => @other_firm_user, "readonly" => @readonly_user, "owner" => @user }.fetch(who)
  @direct = direct_session(user)
  @direct.get(preview_query(spec))
end

When("{word} requests the call's Allocation tab directly") do |who|
  user = { "outsider" => @other_firm_user, "readonly" => @readonly_user, "owner" => @user }.fetch(who)
  @direct = direct_session(user)
  @direct.get(allocation_capital_call_path(@capital_call))
end

Then("the request is refused and shows no figures") do
  body = @direct.response.body
  refused = @direct.response.redirect? || [401, 403, 404].include?(@direct.response.status)
  expect(refused).to be(true), "status #{@direct.response.status}"
  expect(body).not_to include("Allocation preview")
  expect(body).not_to include("₹")
end

Then("the request returns the allocation") do
  expect(@direct.response.status).to eq(200)
  expect(@direct.response.body).to include("allocation_")
end

When("the owner creates a call {string} directly with {string}") do |spec, extra|
  call = build_exclusion_call(spec)
  params = { capital_call: {
    entity_id: @fund.entity_id, fund_id: @fund.id, name: "Direct #{SecureRandom.hex(3)}", call_basis: call.call_basis, fund_closes: call.fund_closes,
    close_percentages: call.close_percentages, call_date: "2026-11-15", due_date: "2026-11-30", percentage_called: 0,
    excluded_commitment_ids: call.excluded_commitment_ids, cover_shortfall: call.cover_shortfall.to_s
  } }
  extra.split(";").each do |kv|
    k, v = kv.split("=", 2)
    params[:capital_call][k.to_sym] = (k == "allocation_summary" ? { "target_cents" => v } : v)
  end
  @calls_before = CapitalCall.count
  @direct = direct_session(@user)
  @direct.post(capital_calls_path, params:)
  @capital_call = CapitalCall.order(:id).last
end

Then("the direct call is created with the cap on and its own summary") do
  expect(CapitalCall.count).to eq(@calls_before + 1)
  @capital_call.reload
  expect(@capital_call.cap_at_undrawn).to be(true)
  expect(@capital_call.allocation_summary&.dig("target_cents")).not_to eq("1")
end

Then("the direct call is refused with {string}") do |message|
  expect(CapitalCall.count).to eq(@calls_before)
  expect(CGI.unescapeHTML(@direct.response.body)).to include(message)
end

When("I follow the link {string}") do |text|
  click_link(text)
end
