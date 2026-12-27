# Covenants of a loan: adding, recording, correcting and waiving (features/funds/debt/loan_covenants.feature).
# Setup reuses loan_steps.rb and loan_sample_steps.rb and goes through the services; every When drives the real screens.
# Worked examples: openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanCovenantSteps
  # Row of the table => how the field of the Add covenant popup is filled
  COVENANT_FIELDS = {
    "Name" => [:fill, "loan_covenant_name"], "Must be" => [:select, "loan_covenant_compare"], "Limit" => [:fill, "loan_covenant_limit_value"],
    "Warn from" => [:fill, "loan_covenant_warning_value"], "First test date" => [:date, "loan_covenant_next_test_on"], "Days to fix" => [:fill, "loan_covenant_cure_days"]
  }.freeze

  def lcv_covenant(name) = LoanCovenant.where(entity_id: @fund.entity_id).find_by!(name:)

  # The result that counts now
  def lcv_result(name) = lcv_covenant(name).loan_covenant_tests.where(current: true).order(:test_on).last

  def lcv_make(borrower, name, **fields)
    loan = ln_loan_of(borrower)
    sent = { kind: "figure", compare: "at_most", unit: "x", frequency: "quarterly", name:, **fields }
    ln_ok(LoanCovenantEditor.save(LoanCovenant.new(loan:, entity_id: loan.entity_id), sent, user: @meera)).covenant
  end

  def lcv_open(loan)
    visit loan_path(loan, tab: "credit-tab")
    expect(page).to have_css("#loan_covenants_panel")
  end

  # The covenant's box on the loan page, opening the page when another is showing
  def lcv_box(name)
    covenant = lcv_covenant(name)
    lcv_open(covenant.loan) unless page.has_css?("#loan_covenant_#{covenant.id} [data-next]", wait: 0)
    find("#loan_covenant_#{covenant.id}")
  end

  # What a person has typed, once the popup's form is there
  def lcv_popup(form = "loan_covenant_test_form", &) = within("#loan_covenant_modal.show ##{form}", &)

  def lcv_open_result(name)
    covenant = lcv_covenant(name)
    # Always the page as it is now: a job or another person may have changed it
    lcv_open(covenant.loan)
    find("#record_loan_covenant_#{covenant.id}").click
    expect(page).to have_css("#loan_covenant_modal.show #loan_covenant_test_form")
  end

  def lcv_save
    find("#save_covenant_test").click
  end

  def lcv_saved
    expect(page).to have_content("Result recorded")
    expect(page).to have_no_css("#loan_covenant_modal.show")
  end

  def lcv_correct(name, value, reason)
    covenant = lcv_covenant(name)
    lcv_open(covenant.loan)
    box = lcv_box(name)
    box.find("summary").click unless box.has_css?("details[open]", wait: 0)
    box.click_on("Correct")
    lcv_popup do
      expect(page).to have_css("#covenant_replaced", text: "4.3x")
      fill_in("loan_covenant_test_value", with: value.to_s)
      fill_in("loan_covenant_test_note", with: reason) if reason
      lcv_save
    end
  end

  # The history table's rows as { header => text on one line }
  def lcv_history(name)
    id = "results_loan_covenant_#{lcv_covenant(name).id}"
    box = lcv_box(name)
    box.find("summary").click unless box.has_css?("details[open]", wait: 0)
    ln_rows(id).each { |row| row.transform_values! { |text| text.lines.first.to_s.squish } }
  end

  def lcv_file(borrower, name)
    loan = ln_loan_of(borrower)
    Document.create!(entity_id: loan.entity_id, name:, user: @meera, owner: loan, folder: loan.document_folder, file: Rails.public_path.join("img/whatsappQR.png").open("rb"))
  end

  def lcv_decide_waiver(name, until_on)
    test = lcv_result(name)
    loan = lcv_covenant(name).loan
    ln_ok(LoanCreditDecider.request(loan, kind: "waiver", user: @meera, attrs: { effective_on: Time.zone.today, until_on: Date.parse(until_on), reason: "One-off fleet purchase", loan_covenant_test_id: test.id })).decision
  end
end
World(LoanCovenantSteps)

# ---------- Setup ----------

Given(/^the loan of "([^"]*)" has the covenant "([^"]*)" of at (most|least) ([\d.]+) from "([^"]*)"(?:, with (\d+) days to fix a breach)?(?:, warning from ([\d.]+))?(?:, filled in from the KPI "([^"]*)")?$/) do |borrower, name, side, limit, from, cure, warning, kpi|
  # The KPI is offered only in a firm that uses KPIs, by someone who may see them
  if kpi
    @fund.entity.permissions.set(:enable_kpis)
    @fund.entity.save!
    @meera.reload.permissions.set(:enable_kpis)
    @meera.save!
  end
  lcv_make(borrower, name, compare: "at_#{side}", limit_value: limit, warning_value: warning, next_test_on: from, cure_days: cure, kpi_name: kpi)
end

Given('the loan of {string} has the {string} promise {string}, due {string} from {string}') do |borrower, kind, name, frequency, from|
  lcv_make(borrower, name, kind:, frequency:, next_test_on: from)
end

Given('the loan of {string} has the file {string}') { |borrower, name| lcv_file(borrower, name) }

Given('{float} was recorded for the covenant {string}') do |value, name|
  covenant = lcv_covenant(name)
  attrs = { test_on: covenant.next_test_on.iso8601, answer: "figure", value: value.to_s, fix_by: (Time.zone.today + 15).iso8601 }
  ln_ok(LoanCovenantRecorder.call(covenant, attrs, user: @meera))
end

Given('{string} has an approved KPI report for {string} with {string} of {float}') do |borrower, date, name, value|
  company = ln_loan_of(borrower).portfolio_company
  mapping = InvestorKpiMapping.create!(entity_id: company.entity_id, investor: company, reported_kpi_name: name, standard_kpi_name: name, category: "Other", data_type: "numeric")
  report = KpiReport.create!(entity_id: company.entity_id, portfolio_company: company, user: @meera, as_of: Date.parse(date), period: "Quarter", tag_list: "Actual")
  Kpi.create!(kpi_report: report, entity_id: company.entity_id, portfolio_company: company, name:, value:, status: :approved, investor_kpi_mapping: mapping)
end

Given("Meera can't see KPIs") do
  @meera.reload.permissions.unset(:enable_kpis)
  @meera.save!
end

Given('Meera asked for a waiver of {string} to {string}') { |name, until_on| lcv_decide_waiver(name, until_on) }

Given('Rahul approved a waiver of {string} to {string}') do |name, until_on|
  ln_ok(LoanCreditDecider.approve(lcv_decide_waiver(name, until_on), user: @rahul))
end

# ---------- Adding and changing ----------

When('I open the covenants of the loan of {string}') { |borrower| lcv_open(ln_loan_of(borrower)) }

When('I add this covenant to the loan of {string}:') do |borrower, table|
  lcv_open(ln_loan_of(borrower))
  find("#add_covenant").click
  fields = table.rows_hash
  lcv_popup("loan_covenant_form") do
    fields.slice(*LoanCovenantSteps::COVENANT_FIELDS.keys).each do |label, value|
      kind, id = LoanCovenantSteps::COVENANT_FIELDS.fetch(label)
      case kind
      when :fill then fill_in(id, with: value)
      when :date then ln_set_date(id, value)
      when :select then select(value, from: id)
      end
    end
    if fields["New limit"]
      find("#add_limit_step").click
      lcv_fill_step(fields["New limit"], fields["New limit from"])
    end
    find("#save_covenant").click
  end
  expect(page).to have_content("Covenant added.")
end

# The last of the dated limits
def lcv_fill_step(limit, from)
  row = all("#limit_steps [data-covenant-row]", minimum: 1).last
  date = row.find("input[data-locale-date-target='display']")
  date.set(from)
  date.send_keys(:tab)
  row.find("input[aria-label='New limit']").set(limit)
end

When('I add a limit of {float} from {string} to the covenant {string}') do |limit, from, name|
  lcv_box(name).click_on("Edit covenant")
  lcv_popup("loan_covenant_form") do
    # What the result was judged by isn't offered
    expect(page).to have_css("#covenant_locked", text: "At most 4.0x")
    expect(page).to have_no_css("#loan_covenant_limit_value")
    find("#add_limit_step").click
    lcv_fill_step(limit.to_s, from)
    find("#save_covenant").click
  end
end

When('I raise the first limit of {string} to {float} by direct request') do |name, limit|
  browser_submit("patch", loan_covenant_path(lcv_covenant(name)), { loan_covenant: { limit_value: limit } })
  expect(page).to have_content("Results are already recorded, so the first limit")
end

Then('the covenant is refused with {string}') { |message| expect(page).to have_css("#covenant_errors li", text: message) }

Then('the first limit of {string} is still {float}') { |name, limit| expect(lcv_covenant(name).limit_value).to eq(limit) }

# ---------- Recording ----------

When('I open the result popup of the covenant {string}') { |name| lcv_open_result(name) }

When('I type the figure {float}') { |value| lcv_popup { fill_in("loan_covenant_test_value", with: value.to_s) } }

When('I save the covenant result') do
  lcv_popup { lcv_save }
  lcv_saved
end

When('I record {float} for the covenant {string}') do |value, name|
  lcv_open_result(name)
  lcv_popup do
    fill_in("loan_covenant_test_value", with: value.to_s)
    # Needed only for a breach; the popup suggests one when the covenant has days to fix
    ln_set_date("loan_covenant_test_fix_by", I18n.l(Time.zone.today + 15)) if find_by_id("loan_covenant_test_fix_by").value.blank?
    lcv_save
  end
  lcv_saved
end

When('I answer {string} for the covenant {string} with the file {string}') do |answer, name, file|
  lcv_open_result(name)
  lcv_popup do
    find("#covenant_answers label", text: /\A#{Regexp.escape(answer)}/).click
    select("#{file} (#{I18n.l(Document.find_by!(name: file).created_at.to_date)})", from: "loan_covenant_test_document_id")
    lcv_save
  end
  lcv_saved
end

When("I say {string} can't be tested, with the note {string}") do |name, note|
  lcv_open_result(name)
  lcv_popup do
    find_by_id("answer_untestable").click
    # The box for the figure goes, so nobody wonders what to type
    expect(page).to have_no_css("#loan_covenant_test_value")
    fill_in("loan_covenant_test_note", with: note)
    lcv_save
  end
  lcv_saved if note.present?
end

When('I correct the result of {string} to {float} without a reason') { |name, value| lcv_correct(name, value, nil) }

When('I correct the result of {string} to {float} because {string}') do |name, value, reason|
  lcv_correct(name, value, reason)
  lcv_saved
end

When('I accept the file {string} for {string} by direct request') do |file, name|
  covenant = lcv_covenant(name)
  browser_submit("post", loan_covenant_loan_covenant_tests_path(covenant), { loan_covenant_test: { test_on: covenant.next_test_on.iso8601, answer: "accepted", document_id: Document.find_by!(name: file).id } })
  expect(page).to have_content("Choose a document of this loan")
end

# ---------- Waivers ----------

When('I ask for a waiver of {string} to {string} because {string}') do |name, until_on, reason|
  lcv_box(name).click_on("Ask for a waiver")
  within("#loan_credit_decision_modal.show") do
    ln_set_date("waiver_until_on", until_on)
    fill_in("loan_credit_decision_reason", with: reason)
    find("#send_decision").click
  end
  expect(page).to have_content("Covenant waiver sent for approval.")
end

When('Rahul approves the covenant waiver') do
  loan = LoanCreditDecision.find_by!(kind: "waiver", status: "requested").loan
  ln_sign_in("Rahul")
  lcv_open(loan)
  within("#loan_open_decisions") { click_on("Approve") }
  within("#loan_credit_decision_modal.show") do
    expect(page).to have_content("One-off fleet purchase")
    find("#approve_decision").click
  end
  expect(page).to have_content("Covenant waiver approved.")
end

# ---------- What the screens say ----------

Then('the covenant {string} is {string}') do |name, state|
  @lcv_name = name
  expect(lcv_box(name)).to have_css(".badge", text: state)
end

Then('the covenant {string} is {string}, with {string}') do |name, state, room|
  @lcv_name = name
  box = lcv_box(name)
  # The first badge is where the covenant stands; the others are its history
  expect(box.first(".badge")).to have_text(state)
  expect(box).to have_text(room)
end

Then('its next step says {string}') { |text| expect(lcv_box(@lcv_name).find("[data-next]")).to have_text(text) }

Then('the popup says the result will be {string}, {string}') do |state, room|
  outcome = find("#loan_covenant_modal.show #covenant_outcome")
  expect(outcome).to have_css(".badge", text: state)
  expect(outcome).to have_text(room)
end

Then('the figure is filled in with {string}, from {string}') do |value, source|
  lcv_popup do
    expect(find_by_id("loan_covenant_test_value").value).to eq(value)
    expect(page).to have_css("#covenant_kpi", text: source)
  end
end

Then('the figure is empty, and the popup says {string}') do |message|
  lcv_popup do
    expect(find_by_id("loan_covenant_test_value").value).to be_blank
    expect(page).to have_css("#covenant_kpi", text: message)
  end
end

Then('the figure is empty, and the popup says nothing about a KPI') do
  lcv_popup do
    expect(find_by_id("loan_covenant_test_value").value).to be_blank
    expect(page).to have_no_css("#covenant_kpi")
    expect(page).to have_no_text("DSCR")
  end
end

Then('the covenant result is refused with {string}') { |message| expect(page).to have_css("#covenant_test_errors li", text: message) }

Then('the results of {string} are:') do |name, table|
  rows = lcv_history(name).map { |row| row.slice(*table.headers) }
  expect(rows).to eq(table.hashes)
end

Then('the results of {string} name the KPI report for {string}') do |name, date|
  lcv_history(name)
  expect(lcv_box(name)).to have_link("KPI report for #{date}")
end

Then('the results of {string} link the file {string}') do |name, file|
  lcv_history(name)
  expect(lcv_box(name)).to have_link(file)
end

Then('the result of {string} is still stored as a breach') do |name|
  result = lcv_result(name)
  expect([result.result, result.value, result.limit_used]).to eq(["breach", 4.3.to_d, 4.to_d])
end

Then('no result is recorded for {string}') { |name| expect(lcv_covenant(name).loan_covenant_tests.count).to eq(0) }

Then('the Credit tab suggests Watch, because {string}') do |reason|
  lcv_open(lcv_covenant(@lcv_name).loan)
  within("#loan_open_decisions") do
    expect(page).to have_text("CapHive suggests Watch")
    expect(page).to have_text(reason)
  end
end

Then('the Overview lists {string} for {string}') do |text, borrower|
  visit fund_loan_overview_path(@fund)
  expect(page).to have_css("#loan_attention_rows > li", text: /#{Regexp.escape(borrower)}.*#{Regexp.escape(text)}/m)
end

Then('the loan of {string} is still performing') { |borrower| expect(ln_loan_of(borrower).credit_status).to eq("performing") }

Then('no Watch suggestion or waiver request is left on the loan of {string}') do |borrower|
  expect(ln_loan_of(borrower).loan_credit_decisions.where(status: %w[suggested requested]).pluck(:kind)).to eq([])
end
