# frozen_string_literal: true

# Plaid bank feed (openspec/changes/plaid-bank-feed/business-rules.md). Every When drives the real screens in Playwright:
# the call's Reconciliation tab › Bank feed card, CapHive's simulated Link page, the connection page. Plaid itself is the
# in-process mock (PlaidMockApi) behind every simulated connection; transactions are the mock's simulator records.
# Reused: features/common.rb ("I should see …"), integrations_steps.rb ("a security event … is recorded"),
# capital_remittance_reconciliation_agent_steps.rb (create_remittance_candidate), security_auth_b_steps.rb
# (impersonation_session_for), shared/login.rb (log_in).

module PlaidSteps
  CALL3_DATE = Date.new(2026, 12, 1)

  def plaid_fund = @plaid_funds.fetch("Alpha Growth Fund I")
  def plaid_call(name = "Call #3") = @plaid_calls.fetch(name)

  def plaid_connection(fund = plaid_fund)
    IntegrationConnection.where(provider: "plaid", owner: fund).not_disconnected.order(:id).last
  end

  # A fund of the firm, in its currency, with an approved call and (optionally) the shared remittances
  def plaid_create_fund(name, currency)
    @plaid_funds ||= {}
    @plaid_funds[name] = FactoryBot.create(:fund, entity: @entity, name:, currency:)
  end

  def plaid_create_call(fund, name, call_date)
    @plaid_calls ||= {}
    call = FactoryBot.create(:capital_call, entity: @entity, fund:, name:, call_date:, due_date: call_date + 14.days,
                                            close_percentages: { "First Close" => 10 }, fund_closes: ["All"])
    CapitalCall.where(id: call.id).update_all(approved: true)
    @plaid_calls[name] = call.reload
  end

  # The call's Reconciliation tab, opened the way a person opens it
  def plaid_open_reconciliation(call)
    @open_call = call
    visit capital_call_path(call)
    click_link "Reconciliation", exact: true
    expect(page).to have_css("#reconciliation-tab.active")
  end

  # Through the card's "Try a simulated bank" and CapHive's copy of Link
  def plaid_simulated_connect(masks, bank: "Chase")
    plaid_open_simulated_link
    plaid_share_and_approve(masks, bank:)
  end

  def plaid_open_simulated_link
    within("#bank_feed_card") { click_on "Try a simulated bank" }
    expect(page).to have_css("#plaid_simulated_link")
  end

  # On CapHive's copy of Link: the bank, exactly these accounts ticked, Approve
  def plaid_share_and_approve(masks, bank: "Chase")
    choose bank
    PlaidMockApi::ACCOUNTS.each do |mask, _name, _subtype|
      box = find("#plaid_simulated_account_#{mask}")
      masks.include?(mask) ? box.check : box.uncheck
    end
    click_on "Approve"
  end
end
World(PlaidSteps)

# ── Setup ─────────────────────────────────────────────────────────────────────────────────────────

# Shared setup (business-rules.md): Orbit Capital, Dana (company admin), Alpha Growth Fund I (USD), Call #3 with the
# three remittances, the Remittance Reconciliation agent, Integrations on with every connector enabled
Given("Orbit Capital has Alpha Growth Fund I with Call #3 for the bank feed") do
  @entity = FactoryBot.create(:entity, name: "Orbit Capital", entity_type: "Investment Fund", currency: "USD")
  @user = FactoryBot.create(:user, entity: @entity, first_name: "Dana", last_name: "Ortiz")
  @user.add_role :company_admin
  @dana = @user
  set_entity_flag(@entity, :enable_integrations)
  @entity.support_agents.set!(:capital_remittance_reconciliation_agent)
  @remit_agent = FactoryBot.create(:support_agent, entity: @entity, agent_type: "RemittanceReconciliationAgent", name: "Remittance Reconciliation",
                                                   enabled: true, llm_model: "gemini-3.8-flash",
                                                   json_fields: { "auto_apply_exact" => "Yes", "send_report" => "Yes", "notify_email" => "ops@orbit.example",
                                                                  "tolerance_amount" => "0" })
  @fund = plaid_create_fund("Alpha Growth Fund I", "USD")
  @capital_call = plaid_create_call(@fund, "Call #3", PlaidSteps::CALL3_DATE)
  create_remittance_candidate(investor_name: "Smith Family Trust", call_amount: 250_000, bank_account_number: "4417889210")
  create_remittance_candidate(investor_name: "Rivera Holdings LLC", call_amount: 500_000, bank_account_number: "7700112233")
  create_remittance_candidate(investor_name: "Lee Family Office", call_amount: 100_000)
end

Given("I am logged in as Dana for the bank feed") do
  log_in(@dana)
end

Given("Orbit Capital also has a USD fund {string} with a call") do |name|
  fund = plaid_create_fund(name, "USD")
  plaid_create_call(fund, "#{name} call", PlaidSteps::CALL3_DATE)
end

Given("Orbit Capital also has an INR fund {string} with a call") do |name|
  fund = plaid_create_fund(name, "INR")
  plaid_create_call(fund, "#{name} call", PlaidSteps::CALL3_DATE)
end

Given("Plaid is not enabled for Orbit Capital") do
  @entity.reload.enabled_integrations.unset(:plaid)
  Entity.where(id: @entity.id).update_all(enabled_integrations: @entity.read_attribute(:enabled_integrations))
end

Given("Plaid is not set up on this site") do
  PlaidProvider.test_credentials = nil
end

Given("Alpha Growth Fund I has a simulated bank feed on {string}") do |masks|
  fund = plaid_fund
  connection = IntegrationSimulation.new(execute: true, out: StringIO.new, actor: @dana).connect("plaid", @entity.id, owner_id: fund.id).connection
  # The simulation shares ****4521; a scenario naming other accounts narrows the connection to them
  if masks != "4521"
    accounts = masks.split(",").map(&:strip).map { |m| { "id" => PlaidMockApi.account_id(m, connection.inbound_account_key), "mask" => m, "name" => "Account", "subtype" => "checking" } }
    connection.update!(settings: connection.settings_hash.merge("accounts" => accounts))
  end
  @plaid_connection = connection.reload
end

Given("the bank feed needs reconnecting") do
  plaid_connection.mark_needs_reconnect!("Plaid refused CapHive's access (ITEM_LOGIN_REQUIRED)")
end

# X1 — a fund-side user who can run the agent on the fund (so the tab shows) but is not a company admin
Given("Sam Lee works on Alpha Growth Fund I without being a company admin") do
  @sam = FactoryBot.create(:user, entity: @entity, first_name: "Sam", last_name: "Lee")
  @sam.add_role :employee
  AccessRight.create!(entity: @entity, owner: plaid_fund, user_id: @sam.id, notify: false, permissions: %i[read update])
end

Given("I am logged in as Sam") do
  log_in(@sam)
end

# X3 — the investor's own user (the Trust contact)
Given("I am logged in as the Trust contact") do
  investor = @remittances_by_investor.fetch("Smith Family Trust").investor
  @trust_contact = FactoryBot.create(:user, entity: investor.investor_entity, first_name: "Trust", last_name: "Contact")
  @trust_contact.add_role :investor
  log_in(@trust_contact)
end

# ── When ──────────────────────────────────────────────────────────────────────────────────────────

When("I open {string}'s Reconciliation tab") do |call_name|
  plaid_open_reconciliation(plaid_call(call_name))
end

When("I open the Reconciliation tab of {string}'s call") do |fund_name|
  plaid_open_reconciliation(plaid_call("#{fund_name} call"))
end

When("I connect a simulated bank sharing {string}") do |masks|
  plaid_simulated_connect(masks.split(",").map(&:strip))
end

When("I connect the simulated {string} sharing {string}") do |bank, masks|
  plaid_simulated_connect(masks.split(",").map(&:strip), bank:)
end

When("I open the simulated bank") do
  plaid_open_simulated_link
end

When("I share {string} and approve") do |masks|
  plaid_share_and_approve(masks.split(",").map(&:strip))
end

# E41 — the simulated Link names the fund that already reads an account
Then("the simulated bank shows account {string} connected to {string}") do |mask, fund_name|
  expect(page).to have_css("#plaid_simulated_account_#{mask}_taken", text: "connected to #{fund_name}")
end

# E42 — the first account no fund reads yet is ticked, and only that one
Then("the simulated bank ticks only account {string}") do |mask|
  PlaidMockApi::ACCOUNTS.each do |m, _name, _subtype|
    box = find("#plaid_simulated_account_#{m}", visible: :all)
    m == mask ? expect(box).to(be_checked) : expect(box).not_to(be_checked)
  end
end

When("I open the simulated bank and cancel") do
  within("#bank_feed_card") { click_on "Try a simulated bank" }
  expect(page).to have_css("#plaid_simulated_link")
  click_on "Cancel"
end

When("I reconnect the bank feed from the card") do
  within("#bank_feed_card") { click_on "Reconnect" }
  expect(page).to have_css("#plaid_simulated_link")
  expect(page).to have_content("Sign in to")
  click_on "Approve"
end

When("I open the bank feed connection and click Sync now") do
  within("#bank_feed_card") { click_on "Open connection" }
  expect(page).to have_current_path(integration_connection_path(plaid_connection), ignore_query: true)
  @runs_before = plaid_connection.integration_sync_runs.count
  find("##{ActionView::RecordIdentifier.dom_id(plaid_connection, :sync_now)}").click
  expect(page).to have_content("Sync started")
end

When("I open the bank feed connection") do
  within("#bank_feed_card") { click_on "Open connection" }
  expect(page).to have_current_path(integration_connection_path(plaid_connection), ignore_query: true)
end

# X2 — support has started a Login as session for Dana (the real flow) and posts a real Link result
When("CapHive support signed in as Dana posts a bank connection for Alpha Growth Fund I") do
  session = impersonation_session_for(@dana)
  session.post plaid_connections_path, params: { fund_id: plaid_fund.id, capital_call_id: plaid_call.id, public_token: "public-sandbox-#{SecureRandom.hex(16)}" }
  @support_response = session.response
  session.follow_redirect! if session.response.redirect?
  @support_flash = session.flash[:alert].to_s.presence || session.response.body.to_s
end

When("I visit Call #3's page") do
  visit capital_call_path(plaid_call)
end

# ── Then ──────────────────────────────────────────────────────────────────────────────────────────

Then("the Bank feed card says {string}") do |text|
  expect(page).to have_css("#bank_feed_card", text:)
end

Then("the Bank feed card offers {string}") do |label|
  expect(page).to have_css("#bank_feed_card", text: label)
end

Then("the Bank feed card does not offer {string}") do |label|
  expect(page).to have_css("#bank_feed_card")
  expect(page).to have_no_css("#bank_feed_card a, #bank_feed_card button", text: label)
end

Then("there is no Bank feed card") do
  expect(page).to have_no_css("#bank_feed_card")
end

Then("there is no Connect bank button") do
  expect(page).to have_no_css("#bank_feed_connect")
  expect(page).to have_no_css("#bank_feed_simulate")
end

Then("Alpha Growth Fund I has a Connected Plaid connection {string}") do |name|
  connection = plaid_connection
  expect(connection).to be_present
  expect(connection.name).to eq(name)
  expect(connection.status).to eq("connected")
  expect(connection.owner).to eq(plaid_fund)
  expect(connection.connected_by_id).to eq(@dana.id)
end

# E41, E42 — a fund other than Alpha, with its own account
Then("{string} has a Connected Plaid connection {string}") do |fund_name, name|
  connection = plaid_connection(@plaid_funds.fetch(fund_name))
  expect(connection).to be_present
  expect(connection.name).to eq(name)
  expect(connection.status).to eq("connected")
  expect(connection.connected_by_id).to eq(@dana.id)
end

Then("the connection reads accounts {string}") do |masks|
  expect(Array(plaid_connection.settings_hash["accounts"]).pluck("mask").sort).to eq(masks.split(",").map(&:strip).sort)
end

Then("the first read of the bank feed has run") do
  run = plaid_connection.integration_sync_runs.where(kind: "pass").order(:id).last
  expect(run).to be_present
  expect(run.status).to eq("succeeded")
end

Then("a new read of the bank feed completed") do
  runs = plaid_connection.integration_sync_runs.where(kind: "pass")
  expect(runs.count).to be > @runs_before
  expect(runs.order(:id).last.status).to eq("succeeded")
end

Then("Orbit Capital has {int} Plaid connection(s)") do |count|
  expect(IntegrationConnection.where(entity_id: @entity.id, provider: "plaid").not_disconnected.count).to eq(count)
end

Then("the bank feed is Connected again with no error") do
  connection = plaid_connection.reload
  expect(connection.status).to eq("connected")
  expect(connection.last_error).to be_blank
end

# E8 — what CapHive told Plaid when asking for a Link token, as the simulator logged it
Then("Plaid was given the webhook address and Dana's user number, not her email") do
  call = IntegrationSimulatedApiCall.where(entity_id: @entity.id).where("url LIKE ?", "%/link/token/create").order(:id).last
  expect(call).to be_present
  body = JSON.parse(call.request_body)
  expect(body["webhook"]).to eq(PlaidProvider.webhook_url)
  expect(body.dig("user", "client_user_id")).to eq("u#{@dana.id}")
  expect(call.request_body).not_to include(@dana.email)
end

Then("support's bank connection is refused with {string}") do |message|
  expect(@support_flash).to include(message)
  expect(IntegrationConnection.where(entity_id: @entity.id, provider: "plaid").count).to eq(0)
end

# X5 — the access token is on no page and in no audit
Then("the bank's access token is nowhere on the page or in the audit trail") do
  token = plaid_connection.credentials_hash["access_token"]
  expect(token).to start_with("access-sandbox-")
  expect(page.html).not_to include(token)
  audits = Audited::Audit.where(auditable_type: "IntegrationConnection", auditable_id: plaid_connection.id)
  expect(audits.map { |a| a.audited_changes.to_json }.join).not_to include(token)
end

# ── Phase 2: the feed (features/integrations/plaid_feed.feature) ─────────────────────────────────

module PlaidFeedSteps
  # The shared wires (business-rules.md › Shared setup), in Plaid's sign: money in is negative
  WIRES = {
    "Trust wire" => { "Description" => "FEDWIRE CREDIT VIA: WELLS FARGO BANK/121000248 B/O: SMITH FAMILY TRUST ORG=/4417889210 SMITH FAMILY TRUST OBI=ALPHA CALL 3",
                      "Amount" => "-250000.00", "Date" => "2026-12-03" },
    "Rivera wire" => { "Description" => "FEDWIRE CREDIT VIA: CITIBANK/021000089 B/O: RIVERA HOLDINGS LLC OBI=CALL 3",
                       "Amount" => "-499975.00", "Date" => "2026-12-02" }
  }.freeze

  # The scenario's connection, disconnected or not
  def feed_connection = IntegrationConnection.find((@plaid_connection || plaid_connection).id)

  # A transaction at the simulated bank (the mock's record), as the Simulators console would add one
  def bank_transaction!(fields)
    attrs = { "Account" => "4521", "Currency" => "USD" }.merge(fields.compact_blank)
    IntegrationSimulatedRecord.write!(feed_connection, "Transaction", attrs, origin: "console", user: @dana)
  end

  def bank_item!(fields)
    record = IntegrationSimulatedRecord.live.where(integration_connection_id: feed_connection.id).of_type("Item").first
    return IntegrationSimulatedRecord.write!(feed_connection, "Item", fields, origin: "console", user: @dana) unless record

    record.update!(fields: record.fields.merge(fields))
    record
  end

  def bank_record(description_start)
    IntegrationSimulatedRecord.live.where(integration_connection_id: feed_connection.id).of_type("Transaction")
                              .find { |r| r.fields["Description"].to_s.start_with?(description_start) }
  end

  def kept_deposits = BankFeedDeposit.where(integration_connection_id: feed_connection.id)

  def newest_read = feed_connection.integration_sync_runs.where(kind: "pass").order(:id).last

  # Plaid's message as Plaid sends it: JSON body, ES256 Plaid-Verification header (unless a step says otherwise)
  def plaid_webhook!(body, header: :sign, iat: Time.now.to_i)
    signature = case header
                when :sign then PlaidMockApi.verification_header(body, iat:)
                when :none then nil
                else header
                end
    session = ActionDispatch::Integration::Session.new(Rails.application)
    headers = { "CONTENT_TYPE" => "application/json" }
    headers["Plaid-Verification"] = signature if signature
    session.post plaid_webhook_path, params: body, headers: headers
    @webhook_response = session.response
  end

  def plaid_message(item_id: feed_connection.inbound_account_key, code: "SYNC_UPDATES_AVAILABLE")
    { "webhook_type" => "TRANSACTIONS", "webhook_code" => code, "item_id" => item_id, "initial_update_complete" => true,
      "historical_update_complete" => true, "environment" => "sandbox" }.to_json
  end

  # Sync now as Dana does it: the call's Reconciliation tab › Bank feed › Open connection › Sync now
  def plaid_sync_now!
    log_in(@dana) unless @plaid_logged_in
    @plaid_logged_in = true
    plaid_open_reconciliation(plaid_call)
    steps %(When I open the bank feed connection and click Sync now)
  end
end
World(PlaidFeedSteps)

Given("the bank has the {string}") do |wire|
  bank_transaction!(PlaidFeedSteps::WIRES.fetch(wire))
end

Given("the bank has the {string} still pending") do |wire|
  bank_transaction!(PlaidFeedSteps::WIRES.fetch(wire).merge("Pending" => "true"))
end

# | account | date | amount | description | currency | counterparty |
Given("the bank has these transactions:") do |table|
  table.hashes.each do |row|
    bank_transaction!("Account" => row["account"], "Date" => Date.strptime(row["date"], "%d/%m/%Y").iso8601, "Amount" => row["amount"],
                      "Description" => row["description"], "Currency" => row["currency"], "Counterparty" => row["counterparty"])
  end
end

Given("the pending {string} has posted") do |wire|
  pending = bank_record(PlaidFeedSteps::WIRES.fetch(wire)["Description"])
  pending.update!(deleted_at: Time.current)
  bank_transaction!(PlaidFeedSteps::WIRES.fetch(wire).merge("PendingTransactionId" => pending.external_id))
end

Given("the bank withdraws the {string}") do |wire|
  bank_record(PlaidFeedSteps::WIRES.fetch(wire)["Description"]).update!(deleted_at: Time.current)
end

Given("the bank's consent ends in {int} days") do |days|
  bank_item!("ConsentExpiresAt" => days.days.from_now.utc.iso8601)
end

Given("the bank pages {int} transaction(s) at a time and changes them during page {int}") do |size, page|
  bank_item!("PageSize" => size, "MutateOnPage" => page)
end

Given("the bank pages {int} transaction(s) at a time") do |size|
  bank_item!("PageSize" => size)
end

Given("Plaid answers {string} to the next call") do |kind|
  IntegrationSimulatorFault.set!(feed_connection, kind:, scope: "next")
end

Given("Plaid answers {string} to every call") do |kind|
  IntegrationSimulatorFault.set!(feed_connection, kind:, scope: "every")
end

Given("Plaid refuses access with {string}") do |code|
  bank_item!("RefusalCode" => code)
  IntegrationSimulatorFault.set!(feed_connection, kind: "refused", scope: "next")
end

Given("Plaid's fault is cleared") do
  IntegrationSimulatorFault.clear!(feed_connection)
end

Given("the bank feed is read from the start again") do
  connection = feed_connection
  connection.update_columns(settings: connection.settings_hash.except("sync_cursor"))
end

Given("the bank feed has been read") do
  IntegrationPassJob.perform_now(feed_connection.id, "manual", @dana.id)
end

# E22 — the kept Trust deposit recorded as a payment the way the agent records one (its PLD- reference)
Given("the kept {string} is recorded as a payment") do |wire|
  deposit = kept_deposits.live.find_by!(description: PlaidFeedSteps::WIRES.fetch(wire)["Description"])
  remittance = @remittances_by_investor.fetch("Smith Family Trust")
  outcome = RemittanceDepositPaymentApplier.call(deposit: deposit.to_deposit_hash("Bank feed", PlaidNarrationParser.parse(deposit, "Chase"), "Chase"),
                                                 capital_remittance: remittance, fund: plaid_fund)
  @recorded_payment = CapitalRemittancePayment.find(outcome.fetch(:payment_id))
end

Given("the bank feed is paused") do
  feed_connection.pause!(@dana)
end

When("Dana clicks Sync now on the bank feed") do
  plaid_sync_now!
end

When("Dana clicks Sync now on the bank feed again") do
  @plaid_logged_in = true
  plaid_sync_now!
end

When("the scheduled read of the bank feed runs") do
  IntegrationPassJob.perform_now(feed_connection.id, "schedule", nil)
end

When("Plaid posts a signed message for the bank login") do
  plaid_webhook!(plaid_message)
end

When("Plaid posts {int} signed messages for the bank login") do |count|
  @runs_before = feed_connection.integration_sync_runs.where(kind: "pass").count
  count.times { plaid_webhook!(plaid_message) }
end

# E17 — the reads the messages ask for, captured rather than run (the inline adapter would run every delayed one at once)
When("Plaid posts {int} signed messages for the bank login within a minute") do |count|
  original = IntegrationPassJob.queue_adapter
  adapter = ActiveJob::QueueAdapters::TestAdapter.new
  IntegrationPassJob.queue_adapter = adapter
  begin
    count.times { plaid_webhook!(plaid_message) }
    @enqueued_reads = adapter.enqueued_jobs.select { |j| j["job_class"] == "IntegrationPassJob" || j[:job] == IntegrationPassJob }
  ensure
    IntegrationPassJob.queue_adapter = original
  end
end

Then("{int} read was started at once and {int} a minute later") do |now, later|
  expect([@enqueued_reads.count { |j| j[:at].nil? }, @enqueued_reads.count { |j| j[:at].present? }]).to eq([now, later])
end

# E24 — the firm's switch binds real connections only (a simulated one ignores it), so the feed stands in for a real one;
# nothing reaches the network: with Plaid switched off, the read is skipped before any request
Given("the bank feed is a real bank login") do
  connection = feed_connection
  connection.update_columns(settings: connection.settings_hash.except("simulated"))
end

When("Plaid posts a signed message for a bank login CapHive doesn't have") do
  @runs_before = feed_connection.integration_sync_runs.where(kind: "pass").count
  plaid_webhook!(plaid_message(item_id: "itm#{SecureRandom.hex(16)}"))
end

When("someone posts an unsigned message for the bank login") do
  @runs_before = feed_connection.integration_sync_runs.where(kind: "pass").count
  plaid_webhook!(plaid_message, header: :none)
end

When("someone changes a signed message's body before posting it") do
  @runs_before = feed_connection.integration_sync_runs.where(kind: "pass").count
  body = plaid_message
  plaid_webhook!(plaid_message(code: "DEFAULT_UPDATE"), header: PlaidMockApi.verification_header(body))
end

When("someone replays a message signed {int} minutes ago") do |minutes|
  @runs_before = feed_connection.integration_sync_runs.where(kind: "pass").count
  plaid_webhook!(plaid_message, iat: minutes.minutes.ago.to_i)
end

When("Dana disconnects the bank feed") do
  log_in(@dana)
  plaid_open_reconciliation(plaid_call)
  steps %(When I open the bank feed connection)
  find("##{ActionView::RecordIdentifier.dom_id(feed_connection, :disconnect_btn)}").click
  click_button "confirm_disconnect_#{feed_connection.id}"
  expect(page).to have_content("disconnected", wait: 15)
end

Then("the fund has {int} kept deposit(s)") do |count|
  expect(kept_deposits.live.count).to eq(count)
end

Then("the kept deposit is {string} dated {string} on ****{int}") do |amount, date, mask|
  deposit = kept_deposits.live.sole
  expect(deposit.amount_cents).to eq(BigDecimal(amount.delete("$,")) * 100)
  expect(deposit.date).to eq(Date.strptime(date, "%d/%m/%Y"))
  expect(deposit.account_mask).to eq(mask.to_s)
  expect(deposit.reference_no).to match(/\APLD-\h{32}\z/)
end

Then("the newest read counts read {int}, written {int}, skipped {int}") do |read, written, skipped|
  run = newest_read
  expect([run.read_count, run.written_count, run.skipped_count]).to eq([read, written, skipped])
end

Then("the newest read is {string}") do |status|
  expect(newest_read.display_status).to eq(status)
end

Then("the newest read is {string} after {int} attempts") do |status, attempts|
  expect([newest_read.display_status, newest_read.attempts]).to eq([status, attempts])
end

Then("the newest read says {string}") do |text|
  expect([newest_read.error_message, newest_read.error_detail].join(" ")).to include(text)
end

Then("the bank feed is {string}") do |status|
  expect(feed_connection.status).to eq(status)
end

Then("the bank feed kept its cursor") do
  expect(feed_connection.settings_hash["sync_cursor"]).to eq(@cursor_before)
end

Given("the bank feed's cursor is noted") do
  @cursor_before = feed_connection.settings_hash["sync_cursor"]
end

Then("Plaid's message was {int} {string}") do |status, answer|
  expect(@webhook_response.status).to eq(status)
  expect(@webhook_response.body).to include(answer) if answer.present?
end

# S5 — forged: signed with a key Plaid never issued, each under a new key id, so each would need a key lookup
When("someone posts {int} forged messages for the bank login within a minute") do |count|
  @key_lookups_before = IntegrationSimulatedApiCall.where(integration_connection_id: feed_connection.id).where("url LIKE ?", "%webhook_verification_key%").count
  forger = OpenSSL::PKey::EC.generate("prime256v1")
  body = plaid_message
  # The limit counts per calendar minute: start at the top of the next minute so all the posts land in one window
  # (a run that crossed a minute boundary split them and never reached the limit)
  travel_to(1.minute.from_now.beginning_of_minute + 1.second) do
    count.times do
      header = JWT.encode({ "iat" => Time.now.to_i, "request_body_sha256" => Digest::SHA256.hexdigest(body) }, forger, "ES256", { "kid" => SecureRandom.hex(8) })
      plaid_webhook!(body, header:)
    end
  end
end

Then("the last forged message was turned away as too many") do
  expect(@webhook_response.status).to eq(429)
end

Then("CapHive asked Plaid for at most {int} signing keys") do |limit|
  lookups = IntegrationSimulatedApiCall.where(integration_connection_id: feed_connection.id).where("url LIKE ?", "%webhook_verification_key%").count
  expect(lookups - @key_lookups_before).to be_between(1, limit)
end

Then("Plaid's message was refused") do
  expect(@webhook_response.status).to eq(401)
  expect(feed_connection.integration_sync_runs.where(kind: "pass").count).to eq(@runs_before)
end

Then("no read ran") do
  expect(feed_connection.integration_sync_runs.where(kind: "pass").count).to eq(@runs_before)
end

Then("at most {int} reads ran") do |count|
  expect(feed_connection.integration_sync_runs.where(kind: "pass").count - @runs_before).to be <= count
end

Then("the admins got {int} {string} alert(s)") do |count, kind|
  expect(alerts_for(feed_connection, kind).size).to eq(count)
end

Then("the newest {string} email says {string}") do |kind, text|
  subjects = ActionMailer::Base.deliveries.map(&:subject)
  expect(subjects.join("\n")).to include(text), "no #{kind} email saying #{text.inspect} in #{subjects.inspect}"
end

Then("the bank was asked to forget the login") do
  call = IntegrationSimulatedApiCall.where(integration_connection_id: feed_connection.id).where("url LIKE ?", "%/item/remove").last
  expect(call).to be_present
end

Then("the bank feed holds no credentials") do
  expect(feed_connection.status).to eq("disconnected")
  expect(feed_connection.credentials_hash).to be_blank
end

Then("the recorded payment is still there") do
  expect(CapitalRemittancePayment.exists?(@recorded_payment.id)).to be(true)
end

Then("the kept {string} is marked withdrawn") do |wire|
  deposit = kept_deposits.find_by!(description: PlaidFeedSteps::WIRES.fetch(wire)["Description"])
  expect(deposit.withdrawn_at).to be_present
end

Then("the connection's settings are kept") do
  expect(feed_connection.settings_hash["accounts"]).to be_present
end
