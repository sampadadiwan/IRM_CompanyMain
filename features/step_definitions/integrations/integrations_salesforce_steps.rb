# frozen_string_literal: true

# Salesforce connector and simulated Salesforce (openspec/changes/salesforce-connector/business-rules.md
# § 3–4). Reused: integrations_steps.rb (integration_entity, rack_browser, start/finish sign-in helpers,
# alerts_for), integrations_showcase_steps.rb ("the showcase is prepared"), integrations_pass_steps.rb.

module IntegrationsSalesforceSteps
  def sf_connection
    @sf_connection&.reload
  end

  def sf_records(type) = sf_connection.integration_simulated_records.live.of_type(type)
  def sf_calls = sf_connection.integration_simulated_api_calls.order(:id)
  def sf_deliveries = sf_connection.integration_sync_runs.where(kind: "event_delivery").order(:id)
  def sf_passes = sf_connection.integration_sync_runs.where(kind: "pass").order(:id)
  def showcase_fund = IntegrationShowcase.find_by!(entity_id: integration_entity.id).fund

  def match_investors(names)
    accounts = sf_records("Account").to_a.index_by { |a| a.fields["Name"] }
    Investor.where(entity_id: integration_entity.id, investor_name: names).find_each do |investor|
      IntegrationRecordLink.link!(sf_connection, investor, external_type: "Account", external_id: accounts.fetch(investor.investor_name).external_id,
                                                           origin: "external")
    end
  end

  def showcase_lp_names = Array.new(20) { |i| format("Showcase LP %02d", i + 1) }

  def win_opportunity!(record)
    record.update!(fields: record.fields.merge("StageName" => "Closed Won", "IsWon" => "true"))
  end
end
World(IntegrationsSalesforceSteps)

# Reuses the showcase's simulated org when the showcase is prepared
Given("my entity has a simulated Salesforce connection") do
  @sf_connection = IntegrationConnection.where(entity_id: integration_entity.id, provider: "salesforce").not_disconnected.find(&:simulated?) ||
                   IntegrationSimulation.new(execute: true, out: StringIO.new).connect("salesforce", integration_entity.id).connection
end

# ── Sign-in (real hosts, stubbed) ───────────────────────────────────────────────────────────────────

When("I connect Salesforce and Salesforce grants instance {string}") do |instance|
  stub_request(:post, "https://login.salesforce.com/services/oauth2/token").to_return(
    status: 200, headers: { "Content-Type" => "application/json" },
    body: { access_token: "00DALPHA!token", refresh_token: "5AepRefresh", instance_url: instance, token_type: "Bearer",
            id: "https://login.salesforce.com/id/00DALPHA0000001/005ALPHA0000001", scope: "api refresh_token" }.to_json
  )
  rack_browser.post "/integrations/salesforce/connect"
  location = rack_browser.last_response.headers["Location"].to_s
  expect(location).to start_with("https://login.salesforce.com/services/oauth2/authorize")
  state = Rack::Utils.parse_query(URI(location).query.to_s)["state"]
  visit "/integrations/oauth/salesforce/callback?#{URI.encode_www_form(code: 'sf-code', state:)}"
end

# ── Setup ─────────────────────────────────────────────────────────────────────────────────────────

Given("all showcase LPs are matched to their Salesforce Accounts") do
  match_investors(showcase_lp_names)
end

Given("all showcase LPs but {string} are matched to their Salesforce Accounts") do |left_out|
  match_investors(showcase_lp_names - [left_out])
end

Given("Showcase Fund I has an approved call with a remittance per LP") do
  showcase = IntegrationShowcase.find_by!(entity_id: integration_entity.id)
  @sf_call = ShowcaseSlackEvents.create_call!(showcase, @user, approved: true)
  ShowcaseSlackEvents.create_remittances!(@sf_call)
end

When("{string}'s remittance becomes Paid") do |name|
  remittance = CapitalRemittance.where(capital_call_id: @sf_call.id).find_by!(investor_name: name)
  remittance.collected_amount_cents = remittance.call_amount_cents
  remittance.verified = true # the fund has received and verified the payment (only then is it in the commitment's paid figure)
  remittance.status = "Paid"
  remittance.save!(validate: false)
  @paid_commitment_id = remittance.capital_commitment_id
end

When("a call on Showcase Fund I is approved") do
  showcase = IntegrationShowcase.find_by!(entity_id: integration_entity.id)
  call = ShowcaseSlackEvents.create_call!(showcase, @user)
  call.approved = true
  call.save!(validate: false)
end

Given("all figures were sent") do
  IntegrationSendAll.call(sf_connection, @user)
end

When("I click {string} on the Salesforce connection") do |label|
  visit integration_connection_path(sf_connection)
  click_button label
end

When("I click Sync now on the Salesforce connection") do
  visit integration_connection_path(sf_connection)
  click_button "Sync now"
end

When(/^a Salesforce pass (?:runs|ran)$/) do
  IntegrationPassJob.perform_now(sf_connection.id, "manual", @user.id)
end

Given("the Salesforce opportunity {string} is Closed Won") do |name|
  win_opportunity!(sf_records("Opportunity").find { |r| r.fields["Name"] == name })
end

Given("the Salesforce opportunity {string} moves to {string}") do |name, stage|
  record = sf_records("Opportunity").find { |r| r.fields["Name"] == name }
  record.update!(fields: record.fields.merge("StageName" => stage))
end

Given("{int} Salesforce opportunities are Closed Won") do |count|
  account = sf_records("Account").first || IntegrationSimulatedRecord.write!(sf_connection, "Account", { "Name" => "Prospect" }, origin: "seed")
  now = Time.current
  rows = Array.new(count) do |i|
    { entity_id: sf_connection.entity_id, integration_connection_id: sf_connection.id, record_type: "Opportunity",
      external_id: format("006OPP%09dSIM", i), origin: "seed", created_at: now, updated_at: now + i.seconds,
      fields: { "Name" => "Opportunity #{i + 1}", "AccountId" => account.external_id, "Amount" => "1000000", "StageName" => "Closed Won",
                "IsWon" => "true", "CloseDate" => "2026-12-01", "OwnerName" => "Anika Rao" } }
  end
  IntegrationSimulatedRecord.insert_all!(rows)
end

Given("the Salesforce session has expired") do
  sf_connection.update!(settings: sf_connection.settings_hash.merge("simulated_expired_token" => sf_connection.credentials_hash["access_token"]))
end

When("two jobs renew the Salesforce session after the same failed call") do
  provider = sf_connection.connector
  failed = sf_connection.credentials_hash["access_token"]
  2.times { IntegrationOauthSession.new(IntegrationConnection.find(sf_connection.id), provider).renew!(failed) }
end

Given("the Salesforce org has used {int} of {int} API calls today") do |used, max|
  sf_connection.update!(settings: sf_connection.settings_hash.merge("api_usage" => { "used" => used, "max" => max }))
end

Given("the simulated Salesforce answers {string} on the next call") do |kind|
  IntegrationSimulatorFault.set!(sf_connection, kind:, scope: "next")
end

Given("the simulated Salesforce answers {string} on every call") do |kind|
  IntegrationSimulatorFault.set!(sf_connection, kind:, scope: "every")
end

Given("the simulated Salesforce rejects field {string} on the next call") do |field|
  IntegrationSimulatorFault.set!(sf_connection, kind: "field_rejected", scope: "next", field:)
end

Given("the Salesforce org doesn't have the CapHive commitment object") do
  sf_connection.update!(settings: sf_connection.settings_hash.merge("simulated_missing_objects" => ["CapHive_Commitment__c"]))
end

# ── Outcomes ──────────────────────────────────────────────────────────────────────────────────────

Then("Salesforce holds a CapHive commitment record for {string} with CapHive's current figures") do |name|
  commitment = CapitalCommitment.find(@paid_commitment_id)
  expect(commitment.investor.investor_name).to eq(name)
  record = sf_records("CapHive_Commitment__c").find { |r| r.fields["CapHive_Id__c"] == "CH-#{commitment.id}" }
  expect(record).to be_present
  expect(BigDecimal(record.fields["Paid__c"])).to eq((commitment.collected_amount_cents.to_d / 100).round(2))
  expect(BigDecimal(record.fields["Unfunded__c"])).to eq(((commitment.committed_amount_cents - commitment.call_amount_cents).to_d / 100).round(2))
  account = IntegrationRecordLink.find_for_local(sf_connection, commitment.investor, "Account")
  expect(record.fields["Account__c"]).to eq(account.external_id)
end

Then("the newest delivery is {string} with {int} sent") do |result, sent|
  run = sf_deliveries.last
  expect([run.display_status, run.written_count]).to eq([result, sent])
end

Then("the newest delivery is {string} with {int} sent and {int} skipped") do |result, sent, skipped|
  run = sf_deliveries.last
  expect([run.display_status, run.written_count, run.skipped_count]).to eq([result, sent, skipped])
end

Then("the newest delivery is {string} with {int} sent and detail {string}") do |result, sent, detail|
  run = sf_deliveries.last
  expect([run.display_status, run.written_count, run.error_message]).to eq([result, sent, detail])
end

Then("the newest delivery is {string} after {int} attempts") do |result, attempts|
  run = sf_deliveries.last
  expect([run.display_status, run.attempts]).to eq([result, attempts])
end

Then("the newest delivery is {string} with detail {string}") do |result, detail|
  run = sf_deliveries.last
  expect([run.display_status, run.error_message]).to eq([result, detail])
end

Then("Salesforce received {int} upsert request(s)") do |count|
  expect(sf_calls.where(http_method: "PATCH").where("url LIKE ?", "%/composite/sobjects/%").count).to eq(count)
end

Then("every CapHive commitment record links to the commitment on {string}") do |sub_domain|
  records = sf_records("CapHive_Commitment__c").to_a
  expect(records.size).to eq(20)
  records.each do |record|
    id = record.fields["CapHive_Id__c"].delete_prefix("CH-")
    expect(record.fields["CapHive_URL__c"]).to end_with("/capital_commitments/#{id}")
    expect(record.fields["CapHive_URL__c"]).to include("#{sub_domain}.") if ENV["BASE_DOMAIN"].present?
  end
end

Then("the review list holds {string} for {string} with amount {int}, close date {string} and owner {string}") do |name, account, amount, close, owner|
  item = sf_connection.integration_review_items.find { |i| i.fields["name"] == name }
  expect(item).to be_present
  expect(item.status).to eq("pending")
  expect(item.fields.values_at("account_name", "close_date", "owner")).to eq([account, close, owner])
  expect(item.fields["amount"].to_d).to eq(amount)
end

Then("the review list holds {string} for {string} with amount {int}, closed today and owner {string}") do |name, account, amount, owner|
  step %(the review list holds "#{name}" for "#{account}" with amount #{amount}, close date "#{Time.zone.today.iso8601}" and owner "#{owner}")
end

Then("the review list holds {int} item(s)") do |count|
  expect(sf_connection.integration_review_items.count).to eq(count)
end

Then("the review list is empty") do
  expect(sf_connection.integration_review_items).to be_none
end

Then("Meera gets {int} alert {string}") do |count, text|
  events = alerts_for(sf_connection, "new_items")
  expect(events.sum { |event| event.notifications.where(recipient: @user).count }).to eq(count)
  expect(events.last.notifications.where(recipient: @user).last.message).to eq(text)
end

Then("the newest Salesforce pass is {string} with detail {string}") do |result, detail|
  run = sf_passes.last
  expect([run.display_status, run.error_message]).to eq([result, detail])
end

Then("the newest Salesforce pass is {string} with read {int}") do |result, read|
  run = sf_passes.last
  expect([run.display_status, run.read_count]).to eq([result, read])
end

Then("the newest Salesforce pass is {string} with read {int}, written {int}, skipped {int}") do |result, read, written, skipped|
  run = sf_passes.last
  expect([run.display_status, run.read_count, run.written_count, run.skipped_count]).to eq([result, read, written, skipped])
end

Then("Salesforce's token endpoint was called {int} time(s)") do |count|
  expect(sf_calls.where("url LIKE ?", "%/services/oauth2/token%").count).to eq(count)
end

Then("the Salesforce connection is {string} with {int} alert to Meera") do |status, count|
  expect(sf_connection.status).to eq(status)
  expect(alerts_for(sf_connection, status).sum { |event| event.notifications.where(recipient: @user).count }).to eq(count)
end

Then("the Salesforce connection is {string}") do |status|
  expect(sf_connection.status).to eq(status)
end

# ── Simulated Salesforce ──────────────────────────────────────────────────────────────────────────

When("I mark {string} Closed Won in the Salesforce console") do |name|
  visit integration_simulator_console_records_path(sf_connection, record_type: "Opportunity")
  find("#salesforce_sim_opportunity option", text: name).select_option
  click_button "salesforce_sim_mark_won"
end

Then("the Salesforce API log shows a query on Opportunity") do
  expect(sf_calls.where("url LIKE ?", "%/query?%FROM+Opportunity%").count).to be >= 1
end

Then("the Salesforce API log shows {int} query pages") do |count|
  expect(sf_calls.where("url LIKE ?", "%/query%").count).to eq(count)
end

When("the Salesforce client queries {string}") do |soql|
  provider = sf_connection.connector
  client = SalesforceClient.new(http: provider.http_for(sf_connection), session: IntegrationOauthSession.new(sf_connection, provider))
  begin
    client.query(soql)
  rescue IntegrationProvider::Error => e
    @sf_error = e
  end
end

Then("the client is told {string}") do |plain|
  expect(@sf_error.plain).to eq(plain)
end

Then("the simulated Salesforce answered {int} {string}") do |status, code|
  call = sf_calls.last
  expect(call.status).to eq(status)
  expect(JSON.parse(call.response_body).first["errorCode"]).to eq(code)
end

When("a request reaches the simulated Salesforce with an unknown token") do
  http = sf_connection.connector.http_for(sf_connection)
  http.get("https://#{SalesforceMockApi::INSTANCE}/services/data/v62.0/query", { q: "SELECT Id FROM Account" }, "Authorization" => "Bearer nope")
end

Then("no request left CapHive for Salesforce") do
  expect(a_request(:any, /salesforce\.com/)).not_to have_been_made
end

# ── Matches and review (§ 2) ──────────────────────────────────────────────────────────────────────

When("I open the Matches tab of the Salesforce connection") do
  visit integration_connection_matches_path(sf_connection)
end

When("I click Suggest matches") do
  click_button "integration_suggest_matches"
end

Then("{int} showcase LPs are suggested and none are matched yet") do |count|
  names = all("#integration_suggestions tbody tr td:nth-child(2)").map(&:text)
  expect(names.count { |n| n.start_with?("Showcase LP") }).to eq(count)
  expect(IntegrationMatcher.links(sf_connection)).to be_none
end

When("I confirm the suggestions") do
  click_button "integration_confirm_matches"
end

Then("{int} investors are matched to Salesforce Accounts") do |count|
  expect(IntegrationMatcher.links(sf_connection).count).to be >= count
  expect(IntegrationMatcher.links(sf_connection).where(local_id: Investor.where(entity_id: integration_entity.id).where("investor_name LIKE 'Showcase LP%'").select(:id)).count).to eq(count)
end

Given("the Salesforce org has an Account {string}") do |name|
  IntegrationSimulatedRecord.write!(sf_connection, "Account", { "Name" => name, "Type" => "Investor" }, origin: "console")
end

When("I search Salesforce Accounts for {string} on {string}'s row") do |query, investor|
  id = Investor.find_by!(entity_id: integration_entity.id, investor_name: investor).id
  visit integration_connection_matches_path(sf_connection, q: investor)
  within("#integration_pick_#{id}") do
    fill_in "integration_pick_q_#{id}", with: query
    click_button "Pick Account"
  end
end

When("I pick the Account {string}") do |name|
  click_button name, exact: true
end

Then("{string} is matched to the Account {string}") do |investor, account|
  inv = Investor.find_by!(entity_id: integration_entity.id, investor_name: investor)
  link = IntegrationRecordLink.find_for_local(sf_connection, inv, "Account")
  expect(link).to be_present
  expect(sf_records("Account").find { |a| a.external_id == link.external_id }&.fields&.dig("Name")).to eq(account)
end

Then("{string} is not suggested") do |name|
  expect(all("#integration_suggestions tbody tr td:nth-child(2)").map(&:text)).not_to include(name)
end

When("I unmatch {string}") do |name|
  id = Investor.find_by!(entity_id: integration_entity.id, investor_name: name).id
  visit integration_connection_matches_path(sf_connection, q: name)
  click_button "integration_unmatch_#{id}"
end

When("I open the Review tab of the Salesforce connection") do
  visit integration_connection_review_items_path(sf_connection)
end

When("I open the Review tab of the Salesforce connection with {string}") do |status|
  visit integration_connection_review_items_path(sf_connection, status:)
end

Then("I see the review item {string} for {string}") do |name, account|
  row = find("#integration_review tbody tr", text: name)
  expect(row).to have_text(account)
end

def review_item_named(name) = sf_connection.integration_review_items.find { |i| i.fields["name"] == name }

def accept_item(name, values)
  item = review_item_named(name)
  visit accept_form_integration_connection_review_item_path(sf_connection, item)
  values.each do |field, value|
    if %i[investor_id fund_id].include?(field)
      find("[name='accept[#{field}]']").find("option", text: value, exact_text: true).select_option
    else
      find("[name='accept[#{field}]']").set(value)
    end
  end
  click_button "Save"
end

When(/^I accept(?:ed)? "([^"]*)" as a new investor "([^"]*)" with email "([^"]*)" into "([^"]*)" for (\d+) with folio "([^"]*)"$/) do |name, investor, email, fund, amount, folio|
  accept_item(name, investor_name: investor, primary_email: email, fund_id: fund, amount:, folio_id: folio)
end

When("I accept {string} onto {string} into {string} for {int} with folio {string}") do |name, investor, fund, amount, folio|
  accept_item(name, investor_id: investor, fund_id: fund, amount: amount.to_s, folio_id: folio)
end

Then("{string} has a commitment {string} in {string} with onboarding not completed") do |investor, folio, fund|
  commitment = CapitalCommitment.joins(:investor, :fund).find_by!(investors: { investor_name: investor }, funds: { name: fund }, folio_id: folio)
  expect(commitment.onboarding_completed).to be(false)
  @accepted_commitment = commitment
end

Then("the review item {string} is {string} by Meera") do |name, status|
  item = review_item_named(name)
  expect([item.status, item.reviewed_by]).to eq([status, @user])
end

Then("the review item {string} is {string}") do |name, status|
  expect(review_item_named(name).status).to eq(status)
end

Then("the opportunity {string} is linked to that commitment") do |name|
  item = review_item_named(name)
  expect(IntegrationRecordLink.find_for_external(sf_connection, "Opportunity", item.external_id).local).to eq(@accepted_commitment)
  expect(item.record).to eq(@accepted_commitment)
end

Given("the Salesforce has a won opportunity {string} for the Account {string}") do |name, account|
  acc = sf_records("Account").find { |a| a.fields["Name"] == account }
  IntegrationSimulatedRecord.write!(sf_connection, "Opportunity", { "Name" => name, "AccountId" => acc.external_id, "Amount" => "1000000",
                                                                    "CloseDate" => "2026-12-01", "StageName" => "Closed Won", "IsWon" => "true",
                                                                    "OwnerName" => "Anika Rao" }, origin: "console")
end

When("I dismiss {string}") do |name|
  visit integration_connection_review_items_path(sf_connection)
  click_button dom_id_for(review_item_named(name), :dismiss)
end

When("{string} is touched in Salesforce without changes") do |name|
  sf_records("Opportunity").find { |r| r.fields["Name"] == name }.touch
end

When("the amount of {string} changes to {int} in Salesforce") do |name, amount|
  record = sf_records("Opportunity").find { |r| r.fields["Name"] == name }
  record.update!(fields: record.fields.merge("Amount" => amount.to_s))
end

Then("{string}'s commitment {string} is still {int}") do |investor, folio, amount|
  commitment = CapitalCommitment.joins(:investor).find_by!(investors: { investor_name: investor }, folio_id: folio)
  expect(commitment.orig_folio_committed_amount_cents.to_d / 100).to eq(amount)
end

Then("the accept form shows an error") do
  expect(page).to have_css("#integration_accept_errors")
end

Then("there is no investor {string}") do |name|
  expect(Investor.where(investor_name: name)).to be_none
end

When("an admin of another firm posts Accept for {string}") do |name|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund")
  set_entity_flag(other, :enable_integrations)
  admin = FactoryBot.create(:user, entity: other)
  admin.add_role :company_admin
  session = ActionDispatch::Integration::Session.new(Rails.application)
  integration_sign_in(session, admin)
  item = review_item_named(name)
  session.post accept_integration_connection_review_item_path(sf_connection, item),
               params: { accept: { investor_name: "Zeta Capital", primary_email: "x@zeta.example", fund_id: showcase_fund_or_nil&.id, amount: "1", folio_id: "X" } }
  @foreign_status = session.response.status
end

def showcase_fund_or_nil = IntegrationShowcase.find_by(entity_id: integration_entity.id)&.fund || Fund.where(entity_id: integration_entity.id).first

When("an employee of my firm posts Accept, Dismiss and Confirm matches directly") do
  employee = FactoryBot.create(:user, entity: integration_entity)
  employee.add_role :employee
  session = ActionDispatch::Integration::Session.new(Rails.application)
  integration_sign_in(session, employee)
  item = review_item_named("Zeta — Fund II")
  session.post accept_integration_connection_review_item_path(sf_connection, item), params: { accept: { investor_name: "Zeta Capital", primary_email: "x@zeta.example", amount: "1" } }
  session.post dismiss_integration_connection_review_item_path(sf_connection, item)
  investor = Investor.where(entity_id: integration_entity.id).first
  account = sf_records("Account").first
  session.post confirm_integration_connection_matches_path(sf_connection), params: { pairs: [{ investor_id: investor&.id, account_id: account&.external_id }] }
end

Then("no investor is matched on the Salesforce connection") do
  expect(IntegrationMatcher.links(sf_connection)).to be_none
end

# E27 — the connection page, scrolled to its tabs so the lazy frame loads (Turbo loads lazy frames in view)
When("I open the Matches tab of the Salesforce connection in the browser") do
  visit integration_connection_path(sf_connection, tab: "matches")
  page.execute_script("document.querySelector('.tab-content').scrollIntoView()")
  expect(page).to have_css("#integration_match_stats", wait: 15)
end

Then("the page alert says {string}") do |text|
  expect(page).to have_css("#user_alert", text:, wait: 10)
end

Then("the matches grid shows {int} {string}") do |count, label|
  expect(page).to have_css("#integration_matches .badge", text: label, count:, wait: 10)
end

Given("the opportunity {string} is already linked to another commitment") do |name|
  item = review_item_named(name)
  other = CapitalCommitment.where(entity_id: sf_connection.entity_id).first
  IntegrationRecordLink.link!(sf_connection, other, external_type: "Opportunity", external_id: item.external_id, origin: "external")
end

Then("{string} has no commitment {string}") do |investor, folio|
  expect(CapitalCommitment.joins(:investor).where(investors: { investor_name: investor }, folio_id: folio)).to be_none
end
