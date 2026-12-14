# frozen_string_literal: true

# Matching a fund's bank feed to its open capital calls (openspec/changes/plaid-bank-feed/business-rules.md § 3).
# Builds on plaid_steps.rb (Orbit Capital, the simulated bank, Sync now, the Reconciliation tab) and
# capital_remittance_reconciliation_agent_steps.rb (build_bank_statement_xlsx, the run modal's ids).

module BankFeedMatchSteps
  def smith_remittance(call_name = "Call #3")
    call = plaid_call(call_name)
    return @remittances_by_investor.fetch("Smith Family Trust") if call_name == "Call #3"

    CapitalRemittance.find_by!(capital_call_id: call.id, investor_id: @remittances_by_investor.fetch("Smith Family Trust").investor_id)
  end

  # Every payment on any of the Trust's remittances in the fund (Call #3 and Call #4)
  def smith_payments
    investor_id = @remittances_by_investor.fetch("Smith Family Trust").investor_id
    CapitalRemittancePayment.where(capital_remittance_id: CapitalRemittance.where(fund_id: plaid_fund.id, investor_id:).select(:id))
  end

  def newest_results_id = newest_results&.id.to_i

  # The run happens inside the modal's request (inline jobs); wait for a newer results row. By id, not by count: a manual
  # run's progress record reuses the previous results row (SupportAgentsController#run), so the count can stay flat.
  def wait_for_new_results
    deadline = Time.current + 30
    sleep 0.25 until newest_results_id > @results_before || Time.current > deadline
    expect(newest_results_id).to be > @results_before
  end

  def call_reports(call_name = "Call #3")
    SupportAgentReport.where(owner: plaid_call(call_name), support_agent: @remit_agent).select { |r| r.json_fields.key?("deposits") }
  end

  def newest_results(call_name = "Call #3") = call_reports(call_name).max_by(&:id)

  # A results row on the call whose tab is open
  def results_row(text)
    within("##{(@open_call || plaid_call).reconciliation_frame_id}") { find("tr[id^='reconciliation_deposit_']", text:) }
  end

  # The run modal, from the results panel's button when results exist, else the Actions menu
  def open_run_modal
    if page.has_css?("button[data-bs-target='#run-remittance-reconciliation-modal']", wait: 1)
      find("button[data-bs-target='#run-remittance-reconciliation-modal']").click
    else
      find("#capital_call_actions_btn").click
      find("#capital_call_run_reconciliation_btn").click
    end
    expect(page).to have_css("#run-remittance-reconciliation-modal", visible: true)
  end

  # A JPMorgan Access statement row for the Trust wire with its own Bank Reference (E36), dated 03/12/2026 (month first)
  def jpmc_trust_statement
    header = ["As Of Date", "Account Number", "Bank Reference", "Customer Reference", "Description", "Credit Amount", "Debit Amount"]
    wire = PlaidFeedSteps::WIRES.fetch("Trust wire")
    build_bank_statement_xlsx([{ name: "JPMC", aba: "021000021", table: [header, ["12/03/2026", "000000004521", "JPM-77001", nil, wire["Description"], 250_000.0, nil]] }])
  end
end
World(BankFeedMatchSteps)

# ── Given ─────────────────────────────────────────────────────────────────────────────────────────

# E43 — the demo data task (rake plaid:demo_feed) on the shared setup: one deposit of each kind, read at once
Given("the Plaid demo feed is added for Orbit Capital") do
  PlaidDemoFeed.new(entity_id: @entity.id, fund_id: plaid_fund.id, call_id: plaid_call.id, execute: true, out: StringIO.new).call
end

Then("the demo feed's read skipped {int} transactions") do |count|
  run = plaid_connection.integration_sync_runs.where(kind: "pass").order(:id).last
  expect(run.status).to eq("succeeded")
  expect(run.skipped_count).to eq(count)
end

Given("auto-apply of Matched deposits is off") do
  @remit_agent.update!(json_fields: @remit_agent.json_fields.merge("auto_apply_exact" => "No"))
end

Given("the Remittance Reconciliation agent is switched off") do
  @remit_agent.update!(enabled: false)
end

# H11 — Call #4 (05/12/2026), on which the Trust owes too
Given("Call #4 is also open and the Trust owes on it") do
  call = plaid_create_call(plaid_fund, "Call #4", Date.new(2026, 12, 5))
  smith = @remittances_by_investor.fetch("Smith Family Trust")
  remittance = FactoryBot.build(:capital_remittance, capital_call: call, fund: plaid_fund, entity: @entity, investor: smith.investor,
                                                     capital_commitment: smith.capital_commitment, folio_id: smith.folio_id,
                                                     call_amount: 250_000, collected_amount: 0, status: "Pending")
  remittance.save(validate: false)
end

# E28 — every remittance of Call #3 fully paid
Given("Call #3 is fully paid") do
  CapitalRemittance.where(capital_call_id: plaid_call.id).update_all("collected_amount_cents = call_amount_cents")
end

# E35 — the Trust's payment recorded earlier from an uploaded statement (a synthetic reference, the same day and amount)
Given("the Trust's $250,000 was recorded from an uploaded statement on 03\\/12\\/2026") do
  wire = PlaidFeedSteps::WIRES.fetch("Trust wire")
  deposit = { "sheet" => "JPMC", "row" => 7, "raw_narration" => wire["Description"], "amount" => 250_000.0, "value_date" => "2026-12-03" }
  outcome = RemittanceDepositPaymentApplier.call(deposit:, capital_remittance: smith_remittance, fund: plaid_fund)
  @upload_payment = CapitalRemittancePayment.find(outcome.fetch(:payment_id))
end

Given("the bank feed has been read and matched") do
  IntegrationPassJob.perform_now(feed_connection.id, "manual", @dana.id)
  ActionMailer::Base.deliveries.clear
  @reports_before = call_reports.size
end

Given("the bank feed needs reconnecting before the run") do
  feed_connection.mark_needs_reconnect!("Plaid refused CapHive's access (ITEM_LOGIN_REQUIRED)")
end

Given("the bank feed is disconnected") do
  feed_connection.disconnect!(@dana)
end

Given("I note the reconciliation results and emails") do
  @reports_before = call_reports.size
  ActionMailer::Base.deliveries.clear
end

# ── When ──────────────────────────────────────────────────────────────────────────────────────────

When("I run reconciliation from the bank feed") do
  plaid_open_reconciliation(plaid_call) unless page.has_css?("#reconciliation-tab.active", wait: 1)
  @results_before = newest_results_id
  open_run_modal
  within("#run-remittance-reconciliation-modal") do
    choose "Use the bank feed"
    click_on "Run Reconciliation"
  end
  wait_for_new_results
  expect(page).to have_css("#reconciliation_source", text: "Bank feed", wait: 30)
end

When("I run reconciliation uploading the JPMorgan statement with the Trust wire") do
  @statement_xlsx = jpmc_trust_statement
  plaid_open_reconciliation(plaid_call) unless page.has_css?("#reconciliation-tab.active", wait: 1)
  @results_before = newest_results_id
  open_run_modal
  within("#run-remittance-reconciliation-modal") do
    choose "Upload a statement"
    attach_file "bank_statement_upload", @statement_xlsx.path
    click_on "Run Reconciliation"
  end
  wait_for_new_results
  expect(page).to have_css("#reconciliation_source", text: "Uploaded statement", wait: 30)
end

When("I open the run modal") do
  plaid_open_reconciliation(plaid_call)
  open_run_modal
end

When("I confirm the {string} row") do |text|
  within(results_row(text)) { click_on "Confirm" }
  expect(page).to have_css("#confirmModal", visible: true)
  within("#confirmModal") { click_on "Proceed" }
  expect(page).to have_css("#reconciliation-tab.active")
end

# X12 — a request the screens never make (the modal offers no feed once it is disconnected), signed in as Dana
When("Dana posts a bank feed run for Call #3 directly") do
  session = ActionDispatch::Integration::Session.new(Rails.application)
  integration_sign_in(session, @dana)
  session.post run_support_agents_path, params: { agent_type: "RemittanceReconciliationAgent", target_type: "CapitalCall",
                                                  target_id: plaid_call.id, source: "bank_feed" }
end

# E44, E45 — the row's "View deposit" opens the popup with the deposit as the bank sent it
When("I view the deposit of the {string} row") do |text|
  within(results_row(text)) { click_link "View deposit" }
  expect(page).to have_css("#bank_feed_deposit_popup.show")
end

When("I open the connection from the deposit popup") do
  within("#bank_feed_deposit_popup") { click_link "Open connection" }
end

# S6 — a deposit of another firm's fund, asked for on this call by id
When("Dana asks for Nova Partners' deposit on Call #3 directly") do
  deposit = BankFeedDeposit.find_by!(transaction_id: "txn-nova-1")
  @plaid_session = plaid_session_for(@dana)
  @plaid_session.get bank_feed_deposit_capital_call_path(plaid_call, deposit_id: deposit.id)
  @plaid_response = @plaid_session.response
end

# ── Then ──────────────────────────────────────────────────────────────────────────────────────────

Then("the deposit popup shows {string}") do |text|
  within("#bank_feed_deposit_popup") { expect(page).to have_text(text) }
end

Then("the deposit popup offers no Open connection") do
  within("#bank_feed_deposit_popup") { expect(page).to have_no_link("Open connection") }
end

Then("I am on the bank feed's connection page") do
  expect(page).to have_current_path(integration_connection_path(plaid_connection))
end

Then("the results' Source links to the bank feed's connection") do
  expect(page).to have_css("#reconciliation_source_link[href='#{integration_connection_path(plaid_connection)}']")
end

Then("the results' Source is not a link") do
  expect(page).to have_css("#reconciliation_source", text: "Bank feed · Chase · ****4521")
  expect(page).to have_no_css("#reconciliation_source_link")
end

Then("the deposit was not found") do
  expect(@plaid_response.status).to eq(404)
  expect(@plaid_response.body).not_to include("SMITH FAMILY TRUST")
end

Then("the {string} row shows {string}") do |text, tag|
  expect(results_row(text)).to have_text(tag)
end

Then("the {string} row does not show {string}") do |text, tag|
  expect(results_row(text)).to have_no_text(tag)
end

Then("there is no {string} row") do |text|
  within("##{(@open_call || plaid_call).reconciliation_frame_id}") { expect(page).to have_no_css("tr[id^='reconciliation_deposit_']", text:) }
end

Then("the results say {string}") do |text|
  expect(page).to have_css("#reconciliation_source", text:)
end

Then("the Trust has {int} payment(s)") do |count|
  expect(smith_payments.count).to eq(count)
end

Then("the Trust's payment is {string} dated {string} with a bank feed reference") do |amount, date|
  payment = smith_payments.sole
  expect(payment.amount_cents).to eq(BigDecimal(amount.delete("$,")) * 100)
  expect(payment.payment_date).to eq(Date.strptime(date, "%d/%m/%Y"))
  expect(payment.reference_no).to match(/\APLD-\h{32}\z/)
end

Then("the Trust's payment is on {string}") do |call_name|
  expect(smith_payments.sole.capital_remittance.capital_call).to eq(plaid_call(call_name))
end

Then("Rivera has no payment") do
  expect(CapitalRemittancePayment.where(capital_remittance_id: @remittances_by_investor.fetch("Rivera Holdings LLC").id)).to be_empty
end

Then("Rivera has a payment of {string}") do |amount|
  payment = CapitalRemittancePayment.where(capital_remittance_id: @remittances_by_investor.fetch("Rivera Holdings LLC").id).sole
  expect(payment.amount_cents).to eq(BigDecimal(amount.delete("$,")) * 100)
end

Then("{string} got the reconciliation report") do |email|
  expect(ActionMailer::Base.deliveries.flat_map(&:to)).to include(email)
end

Then("no reconciliation report was emailed") do
  expect(ActionMailer::Base.deliveries.flat_map(&:to)).not_to include("ops@orbit.example")
end

Then("no new reconciliation results were saved") do
  expect(call_reports.size).to eq(@reports_before)
end

Then("new reconciliation results were saved") do
  expect(newest_results_id).to be > @results_before
end

Then("the newest results were read from the bank feed") do
  expect(newest_results.json_fields["source"]).to eq("bank_feed")
  expect(Document.where(owner: plaid_call, name: "Bank Statement")).to be_empty
end

Then("the newest results note {string} on the {string} row") do |note, text|
  row = newest_results.json_fields["deposits"].find { |d| d["raw_narration"].to_s.include?(text) }
  expect(row).to be_present
  expect([row["notes"], *row["reasoning"]].join(" ")).to include(note)
end

Then("the {string} row's reason says {string}") do |text, reason|
  row = newest_results.json_fields["deposits"].find { |d| d["raw_narration"].to_s.include?(text) }
  expect(Array(row["reasoning"]).join(" ")).to include(reason)
end

Then("the Trust's uploaded payment is the one it may duplicate") do
  row = newest_results.json_fields["deposits"].find { |d| d["raw_narration"].to_s.include?("SMITH FAMILY TRUST") }
  expect(Array(row["reasoning"]).join(" ")).to include("payment ##{@upload_payment.id}")
end

Then("the row shows the narration {string} as text") do |text|
  expect(results_row(text)).to have_css(".reconciliation-narration", text:)
  expect(results_row(text)).to have_no_css(".reconciliation-narration b")
end

Then("the run modal offers {string} disabled with {string}") do |label, reason|
  within("#run-remittance-reconciliation-modal") do
    expect(page).to have_field(label, disabled: true)
    expect(page).to have_text(reason)
    expect(page).to have_checked_field("Upload a statement")
  end
end

Then("the run modal offers only an upload") do
  within("#run-remittance-reconciliation-modal") do
    expect(page).to have_no_css("#remittance_source_choice")
    expect(page).to have_css("#bank_statement_upload")
  end
end

Then("the newest results are blocked with {string}") do |text|
  results = newest_results
  expect(results.json_fields["issues"].pluck("message").join(" ")).to include(text)
  expect(smith_payments).to be_empty
end
