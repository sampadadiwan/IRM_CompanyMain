# frozen_string_literal: true

# Xero connector (openspec/changes/xero-connector/business-rules.md). Reused: integrations_steps.rb
# (integration_entity, rack_browser, set_entity_flag), integrations_capture_steps.rb (make_investor),
# security_auth_b_steps.rb (impersonation_session_for), required_two_factor_sign_in.rb (integration_sign_in).

module IntegrationsXeroSteps
  def portfolio_company(name, entity = integration_entity)
    Investor.find_by!(entity_id: entity.id, investor_name: name)
  end

  def make_portfolio_company(entity, name)
    investor = make_investor(entity, name)
    investor.update_columns(category: "Portfolio Company")
    investor
  end

  def xero_connection_for(name)
    IntegrationConnection.where(provider: "xero", owner: portfolio_company(name)).not_disconnected.first
  end

  # A simulated Xero connection made headlessly, as the admin flow would (consent → exchange → organisation)
  def connect_simulated_xero(company, tenant_index: 0, user: @user)
    provider = IntegrationProviders.fetch("xero")
    code = IntegrationSimulatedConsent.issue!(provider_key: "xero", entity_id: company.entity_id, user_id: nil,
                                              redirect_uri: provider.redirect_uri, choice: { "organisations" => 2 })
    grant = provider.exchange_code(code:, simulated: true, entity_id: company.entity_id)
    IntegrationOrganisationChoice.connect!(provider:, grant:, tenant: grant.settings["tenants"][tenant_index], owner: company, user:)
  end

  def connect_link_token
    @connect_link_token || raise("no link token captured")
  end

  def founder(&)
    Capybara.using_session(:founder, &)
  end
end
World(IntegrationsXeroSteps)

Given("my entity has portfolio companies {string}") do |names|
  names.split(",").map(&:strip).each { |name| make_portfolio_company(integration_entity, name) }
end

Given("{string} has a portfolio company {string}") do |tenant, name|
  make_portfolio_company(Entity.find_by!(name: tenant), name)
end

Given("{string} is renamed {string}") do |from, to|
  portfolio_company(from).update_columns(investor_name: to)
end

Given("{string} has a simulated Xero connection") do |name|
  @xero_connection = @connection = connect_simulated_xero(portfolio_company(name))
end

# ── Sending links ─────────────────────────────────────────────────────────────────────────────────

When("I send a simulated Xero connect link for {string} to {string}") do |name, email|
  ActionMailer::Base.deliveries.clear
  visit investor_path(portfolio_company(name))
  within("#connect_xero_link_form") do
    fill_in "connect_xero_email", with: email
    check "connect_xero_simulated" if page.has_field?("connect_xero_simulated", visible: :all)
    click_button "connect_xero_send"
  end
end

Given("a simulated Xero connect link was sent for {string} to {string}") do |name, email|
  link, token = IntegrationConnectLink.issue!(entity: integration_entity, investor: portfolio_company(name), provider: "xero", email:, user: @user)
  link.update_columns(simulated: true)
  @connect_link = link
  @connect_link_token = token
end

Then("{string} receives one email with a connect link") do |email|
  mails = ActionMailer::Base.deliveries.select { |m| Array(m.to).include?(email) }
  expect(mails.size).to eq(1)
  body = mails.first.html_part&.body&.decoded || mails.first.body.decoded
  @connect_link_token = body[%r{/integrations/connect/([A-Za-z0-9_-]{20,100})}, 1]
  expect(@connect_link_token).to be_present
end

Then("the link for {string} was sent by Meera") do |name|
  expect(IntegrationConnectLink.where(investor: portfolio_company(name)).last.sent_by).to eq(@user)
end

# ── The founder ───────────────────────────────────────────────────────────────────────────────────

When("the founder opens the link") do
  founder { visit connect_link_path(connect_link_token) }
end

When(/^the founder (?:opens|opened) the link and allow(?:s|ed) Xero with "([^"]*)"$/) do |choice|
  founder do
    visit connect_link_path(connect_link_token)
    click_button "connect_link_start"
    select choice, from: "simulated_consent_channel"
    click_button "simulated_consent_allow"
  end
end

When("the founder opens the link and cancels at Xero") do
  founder do
    visit connect_link_path(connect_link_token)
    click_button "connect_link_start"
    click_button "simulated_consent_cancel"
  end
end

When("the founder picks {string}") do |name|
  founder do
    choose name
    click_button "organisation_choice_connect"
  end
end

Then("the founder sees {string}") do |text|
  founder { expect(page).to have_text(text) }
end

Then("{string} has a Xero connection to {string}, connected via the link") do |name, organisation|
  connection = xero_connection_for(name)
  expect(connection.external_account_name).to eq(organisation)
  expect(connection.settings_hash["connected_via_link"]).to eq(@connect_link.id)
end

Then("{string} has a Xero connection to {string}, connected by Meera") do |name, organisation|
  connection = xero_connection_for(name)
  expect([connection.external_account_name, connection.connected_by]).to eq([organisation, @user])
end

Then("{string} has no Xero connection") do |name|
  expect(xero_connection_for(name)).to be_nil
end

Then("the link is used") do
  expect(@connect_link.reload.used_at).to be_present
end

Then("the link can still be used") do
  expect(@connect_link.reload.usable?).to be(true)
end

Given("the link is {int} days old") do |days|
  @connect_link.update_columns(expires_at: (days - IntegrationConnectLink::VALID_FOR.in_days.to_i).days.ago)
end

# ── Admin connects directly (real hosts stubbed) ─────────────────────────────────────────────────

When("I connect Xero for {string} myself and Xero grants the organisation {string}") do |name, organisation|
  stub_request(:post, "https://identity.xero.com/connect/token").to_return(
    status: 200, headers: { "Content-Type" => "application/json" },
    body: { access_token: "xero-access", refresh_token: "xero-refresh", expires_in: 1800, token_type: "Bearer",
            scope: XeroProvider::SCOPES }.to_json
  )
  stub_request(:get, "https://api.xero.com/connections").to_return(
    status: 200, headers: { "Content-Type" => "application/json" },
    body: [{ id: "conn-1", tenantId: "tenant-rhea", tenantType: "ORGANISATION", tenantName: organisation }].to_json
  )
  rack_browser.post integration_connect_path("xero", owner_id: portfolio_company(name).id)
  location = rack_browser.last_response.headers["Location"].to_s
  expect(location).to start_with("https://login.xero.com/identity/connect/authorize")
  state = Rack::Utils.parse_query(URI(location).query.to_s)["state"]
  visit "/integrations/oauth/xero/callback?#{URI.encode_www_form(code: 'xero-code', state:)}"
end

# ── Simulated Xero reports ────────────────────────────────────────────────────────────────────────

When("the Xero client reads the profit and loss for last month with {int} earlier periods") do |periods|
  connection = @xero_connection.reload
  @xero_report = connection.connector.client(connection).profit_and_loss(Time.zone.today.prev_month, periods:)
end

Then("the report has {int} month columns, latest first") do |count|
  header = @xero_report["Rows"].find { |r| r["RowType"] == "Header" }
  months = header["Cells"].drop(1).map { |c| Date.parse(c["Value"]) }
  expect(months.size).to eq(count)
  expect(months).to eq(months.sort.reverse)
  expect(months.first).to eq(Time.zone.today.prev_month.beginning_of_month)
end

Then("the parser finds {int} accounts with amounts for each of the {int} months") do |accounts, months|
  totals = XeroReportParser.totals(@xero_report)
  expect(totals.size).to eq(accounts)
  expect(totals.values.map(&:size).uniq).to eq([months])
end

Then("no request left CapHive for Xero") do
  expect(a_request(:any, /xero\.com/)).not_to have_been_made
end

# ── Security ──────────────────────────────────────────────────────────────────────────────────────

Then("the founder's page shows {string} and {string} as text and nothing else of the firm") do |fund, company|
  founder do
    text = find("#connect_link_request").text
    expect(text).to include(fund, company)
    expect(page).to have_no_css("#connect_link_request b")
    expect(page).to have_no_css("nav, #sidebarnav")
  end
end

When("an employee of my firm posts a connect link for {string} directly") do |name|
  employee = FactoryBot.create(:user, entity: integration_entity)
  employee.add_role :employee
  session = ActionDispatch::Integration::Session.new(Rails.application)
  integration_sign_in(session, employee)
  session.post integration_connect_links_path, params: { investor_id: portfolio_company(name).id, email: "x@y.example", provider: "xero" }
end

Then("no connect link exists for {string}") do |name|
  company = Investor.find_by!(investor_name: name)
  expect(IntegrationConnectLink.where(investor_id: company.id)).to be_none
end

When("someone opens a made-up connect link") do
  @connect_link_token = SecureRandom.urlsafe_base64(32)
  founder { visit connect_link_path(@connect_link_token) }
end

When("CapHive support signed in as me posts a connect link for {string}") do |name|
  @support_session = impersonation_session_for(@user)
  @support_session.post integration_connect_links_path, params: { investor_id: portfolio_company(name).id, email: "x@y.example", provider: "xero" }
  @support_session.follow_redirect! while @support_session.response.redirect?
end

When("I post a connect link for {string} directly") do |name|
  company = Investor.find_by!(investor_name: name)
  rack_browser.post integration_connect_links_path, investor_id: company.id, email: "x@y.example", provider: "xero"
end

# ── Phase 2: mapping and the daily fetch (business-rules §2, §3) ─────────────────────────────────

module IntegrationsXeroFetchSteps
  def xero_conn = (@xero_connection || raise("no Xero connection")).reload

  def xero_records(type) = xero_conn.integration_simulated_records.live.of_type(type)

  def account_row(code) = IntegrationAccountMapping.find_by!(integration_connection_id: xero_conn.id, code:)

  def month_of(label) = Date.parse("1 #{label}")

  def kpis_for(company_name, kpi_name, month_label)
    company = portfolio_company(company_name)
    Kpi.joins(:kpi_report).where(name: kpi_name, portfolio_company_id: company.id,
                                 kpi_reports: { as_of: month_of(month_label).end_of_month, period: "Month", tag_list: "Actual" })
  end

  def xero_imports = ImportUpload.where(import_type: "Kpi").where("name LIKE ?", "Xero · %").order(:id)

  def token_calls = xero_conn.integration_simulated_api_calls.where("url LIKE ?", "%connect/token%")

  def run_xero_fetch
    IntegrationPassJob.perform_now(xero_conn.id, "manual", @user&.id)
    run = IntegrationSyncRun.where(integration_connection_id: xero_conn.id, kind: "pass").order(:id).last
    # The import runs in its own job (not run automatically in test): run it, as Sidekiq would
    ImportUploadJob.perform_now(run.subject_id) if run&.subject_type == "ImportUpload"
  end
end
World(IntegrationsXeroFetchSteps)

After { travel_back }

Given("today is Nov 20, 2026") do
  travel_to Time.zone.local(2026, 11, 20, 9)
end

Given("{string} has KPIs {string}") do |company_name, names|
  company = portfolio_company(company_name)
  names.split(",").map(&:strip).each do |name|
    InvestorKpiMapping.create!(entity_id: company.entity_id, investor: company, reported_kpi_name: name, standard_kpi_name: name,
                               category: name == "Cash" ? "Balance Sheet" : "Income Statement", data_type: "numeric")
  end
end

# Shared setup (business-rules.md): the same amounts in every month
Given("{string} has a simulated Xero connection with the shared amounts") do |name|
  @xero_connection = @connection = connect_simulated_xero(portfolio_company(name))
  base = XeroProvider::STANDARD_ACCOUNTS.to_h { |code, *, amount| [code, amount] }
  xero_records("MonthlyAmount").each do |record|
    record.update!(fields: record.fields.merge("Amount" => base.fetch(record.fields["AccountCode"]).to_s))
  end
end

Given("{string} has a second simulated Xero connection") do |name|
  @xero_connection = @connection = connect_simulated_xero(portfolio_company(name), tenant_index: 1)
  run_xero_fetch
end

When(/^a Xero fetch (?:runs|ran)$/) do
  xero_conn.update_columns(sync_started_at: nil)
  run_xero_fetch
end

Given("the Xero accounts are mapped by suggestion") do
  suggestions = IntegrationAccountMapping.suggest(xero_conn)
  IntegrationAccountMapping.confirm!(xero_conn, suggestions.to_h { |s| [s.mapping_id, s.kpi_mapping_id] })
end

Given("only the Revenue accounts are mapped") do
  IntegrationAccountMapping.where(integration_connection_id: xero_conn.id).where.not(code: %w[200 260]).find_each { |row| row.set!("unmapped") }
end

When("I open the Mapping tab of the Xero connection") do
  visit integration_connection_account_mappings_path(xero_conn)
end

When("I click Suggest on the Mapping tab") do
  click_button "integration_suggest_mapping"
end

Then("{int} accounts are suggested") do |count|
  expect(page).to have_css("#integration_mapping_suggestions input[type=checkbox][checked]", count:)
  expect(IntegrationAccountMapping.where(integration_connection_id: xero_conn.id, status: "mapped")).to be_none
end

When("I confirm the mapping suggestions") do
  click_button "integration_mapping_confirm"
end

Then("the Xero accounts are mapped:") do |table|
  table.raw.each do |code, kpi|
    row = account_row(code)
    expect([row.status, row.target&.standard_kpi_name]).to eq(["mapped", kpi])
  end
end

When("I set account {string} to {string} on the Mapping tab") do |code, choice|
  visit integration_connection_account_mappings_path(xero_conn)
  row = account_row(code)
  # The row's form submits on change (JavaScript); rack_test posts the chosen option's value itself
  value = find("#integration_account_target_#{row.id}").find("option", text: choice, exact_text: true).value
  page.driver.submit :patch, integration_connection_account_mapping_path(xero_conn, row), target: value
end

Then("account {string} is {string}") do |code, status|
  expect(account_row(code).status).to eq(status)
end

Given("the accountant adds account {string} {string} of type {string} with {int} a month") do |code, name, type, amount|
  IntegrationSimulatedRecord.write!(xero_conn, "Account", { "Code" => code, "Name" => name, "Type" => type, "Class" => "REVENUE" }, origin: "console")
  months = xero_records("MonthlyAmount").map { |r| r.fields["Month"] }.uniq
  months.each { |month| IntegrationSimulatedRecord.write!(xero_conn, "MonthlyAmount", { "AccountCode" => code, "Month" => month, "Amount" => amount.to_s }, origin: "console") }
end

Then("account {string} is {string} with a latest amount of {int}") do |code, status, amount|
  row = account_row(code)
  expect([row.status, row.latest_amount.to_i]).to eq([status, amount])
end

When("I click Add standard KPIs on the Mapping tab of {string}") do |_name|
  visit integration_connection_account_mappings_path(xero_conn)
  click_button "integration_standard_kpis"
end

Then("{string} now has KPIs {string}") do |company_name, names|
  have = InvestorKpiMapping.unscope(:order).where(investor: portfolio_company(company_name)).pluck(:standard_kpi_name)
  expect(have).to match_array(names.split(",").map(&:strip))
end

Then("{string}'s {string} is computed as {string}") do |company_name, kpi, formula|
  mapping = InvestorKpiMapping.unscope(:order).find_by!(investor: portfolio_company(company_name), standard_kpi_name: kpi)
  expect([mapping.autofill, mapping.compute_formula]).to eq(["compute", formula])
end

Then("{string} has {string} for {string} of {int} {string}") do |company, kpi, month, value, status|
  expect(kpis_for(company, kpi, month).where(status:).pluck(:value).map(&:to_i)).to eq([value])
end

Then("{string} has {int} unapproved {string} for {string}") do |company, count, kpi, month|
  expect(kpis_for(company, kpi, month).where(status: "unapproved").count).to eq(count)
end

Then("{string} has no monthly report for {string}") do |company, month|
  expect(KpiReport.where(portfolio_company: portfolio_company(company), period: "Month", as_of: month_of(month).end_of_month)).to be_none
end

Then("one KPI import {string} of {int} rows for {string} by Meera") do |name, rows, company|
  expect(xero_imports.count).to eq(1)
  upload = xero_imports.last
  expect([upload.name, upload.owner, upload.user, upload.status, upload.processed_row_count]).to eq([name, portfolio_company(company), @user, "Completed", rows])
end

Then("{string} has monthly reports {string} with {int} unapproved KPIs each") do |company, months, count|
  months.split(",").map(&:strip).each do |month|
    report = KpiReport.find_by!(portfolio_company: portfolio_company(company), period: "Month", tag_list: "Actual", as_of: month_of(month).end_of_month)
    expect(report.kpis.where(status: "unapproved").count).to eq(count)
  end
end

Then("the newest pass links to its import on the Activity tab") do
  visit activity_integration_connection_path(xero_conn)
  expect(page).to have_link("View import", href: import_upload_path(xero_imports.last))
end

Given("the accountant changes {string} Sales to {int}") do |month, amount|
  record = xero_records("MonthlyAmount").find { |r| r.fields["AccountCode"] == "200" && r.fields["Month"] == month_of(month).strftime("%Y-%m") }
  record.update!(fields: record.fields.merge("Amount" => amount.to_s))
end

Given("the {string} KPIs of {string} are approved") do |month, company|
  report = KpiReport.find_by!(portfolio_company: portfolio_company(company), period: "Month", as_of: month_of(month).end_of_month)
  report.kpis.where(status: "unapproved").pluck(:id).each { |id| KpiApprover.call(id, @user.id) }
end

Then("the newest KPI import {string} has {int} row(s)") do |name, rows|
  expect([xero_imports.last.name, xero_imports.last.processed_row_count]).to eq([name, rows])
end

Given("{string} uploaded {string} for {string} of {int}, not approved") do |company_name, kpi, month, value|
  company = portfolio_company(company_name)
  report = KpiReport.create!(entity_id: company.entity_id, portfolio_company: company, as_of: month_of(month).end_of_month, period: "Month",
                             tag_list: "Actual", user: @user)
  mapping = InvestorKpiMapping.unscope(:order).find_by!(investor: company, standard_kpi_name: kpi)
  Kpi.create!(entity_id: company.entity_id, kpi_report: report, portfolio_company: company, name: kpi, value:, display_value: value.to_s,
              status: "unapproved", investor_kpi_mapping: mapping)
end

Then(/^there (?:is|are) (\d+) Xero KPI imports?$/) do |count|
  expect(xero_imports.count).to eq(count.to_i)
end

Then("the Xero KPIs of {string} are only {string}") do |company, name|
  expect(Kpi.where(portfolio_company: portfolio_company(company)).distinct.pluck(:name)).to eq([name])
end

Given("the Xero session has expired") do
  @token_calls_before = token_calls.count
  @refresh_before = xero_conn.credentials_hash["refresh_token"]
  xero_conn.update!(settings: xero_conn.settings_hash.merge("simulated_expired_token" => xero_conn.credentials_hash["access_token"]))
end

Given("the Xero renewal token has been revoked") do
  xero_conn.update!(settings: xero_conn.settings_hash.merge("simulated_refresh_revoked" => true))
end

When("two jobs renew the Xero session after the same failed call") do
  failed = xero_conn.credentials_hash["access_token"]
  2.times { IntegrationOauthSession.new(IntegrationConnection.find(xero_conn.id), XeroProvider.new).renew!(failed) }
end

Then("Xero's token endpoint was called {int} time(s) since then") do |count|
  expect(token_calls.count - @token_calls_before).to eq(count)
end

Then("the Xero renewal token was rotated") do
  expect(xero_conn.credentials_hash["refresh_token"]).to be_present
  expect(xero_conn.credentials_hash["refresh_token"]).not_to eq(@refresh_before)
end

Given("Xero's daily allowance has {int} calls left") do |left|
  xero_conn.update_columns(settings: xero_conn.settings_hash.merge("day_remaining" => left, "day_remaining_on" => Time.zone.today.iso8601))
end

Given("the Xero connection is paused and its fetch is due") do
  xero_conn.pause!(@user)
  xero_conn.update_columns(last_pass_started_at: 2.days.ago)
end

Then("the connection has {int} pass(es) in all") do |count|
  expect(passes.count).to eq(count)
end

Given("the simulated Xero answers {string} on every call") do |kind|
  IntegrationSimulatorFault.set!(xero_conn, kind:, scope: "every")
end

Given("the simulated Xero answers {string} on the next call") do |kind|
  IntegrationSimulatorFault.set!(xero_conn, kind:, scope: "next")
end

# Security X6, X7
When("I post a mapping of account {string} to {string}'s {string} directly") do |code, company, kpi|
  target = InvestorKpiMapping.unscope(:order).find_by!(investor: portfolio_company(company), standard_kpi_name: kpi)
  rack_browser.patch integration_connection_account_mapping_path(xero_conn, account_row(code)), target: target.id.to_s
end

When("an employee of my firm posts a confirm of account {string} to {string} directly") do |code, kpi|
  employee = FactoryBot.create(:user, entity: integration_entity)
  employee.add_role :employee
  session = ActionDispatch::Integration::Session.new(Rails.application)
  integration_sign_in(session, employee)
  target = InvestorKpiMapping.unscope(:order).find_by!(investor: xero_conn.owner, standard_kpi_name: kpi)
  session.post confirm_integration_connection_account_mappings_path(xero_conn),
               params: { pairs: { "0" => { mapping_id: account_row(code).id, kpi_mapping_id: target.id } } }
end

# ── Phase 3: corrections and the agent (business-rules §4, §5) ───────────────────────────────────

When("the waiting {string} for {string} of {string} is approved") do |kpi, month, company|
  kpis_for(company, kpi, month).where(status: "unapproved").pluck(:id).each { |id| KpiApprover.call(id, @user.id) }
end

Given("the admin who connected Xero no longer exists") do
  xero_conn.update_columns(connected_by_id: nil)
end

Given("a Portfolio Company Agent that checks monthly") do
  @support_agent = FactoryBot.create(:support_agent, entity: integration_entity, json_fields: { "due_period" => "Month" })
end

When("the agent checks {string} for {string}") do |company, month|
  PortfolioCompanyAgent.run_batch_with_check_date(support_agent_id: @support_agent.id, targets: [portfolio_company(company)], user_id: @user.id,
                                                  entity_id: integration_entity.id, check_as_on_date: month_of(month).end_of_month)
end

Then("the agent reports {string} for {string}") do |text, company|
  report = SupportAgentReport.where(support_agent: @support_agent, owner: portfolio_company(company)).order(:id).last
  issues = Array(report.json_fields.with_indifferent_access[:kpi_issues])
  expect(issues.map { |i| i.with_indifferent_access[:message] }.join(" ")).to include(text)
  expect(issues.map { |i| i.with_indifferent_access[:severity].to_s }).not_to include("blocking")
end

Then("Alpha's showcase has {string} with the standard KPIs and a simulated Xero connection") do |name|
  showcase = IntegrationShowcase.find_by!(entity: integration_entity)
  connection = showcase.xero_connection
  expect([connection.owner.investor_name, connection.simulated?, connection.status]).to eq([name, true, "connected"])
  expect(InvestorKpiMapping.unscope(:order).where(investor: connection.owner).pluck(:standard_kpi_name))
    .to match_array(IntegrationAccountMapping::STANDARD_KPIS.map(&:first))
end

# H11 — the shared amounts for the three months the fetch reads (whatever months the seed made)
Given("the Xero amounts are the shared ones for the last three closed months") do
  base = XeroProvider::STANDARD_ACCOUNTS.to_h { |code, *, amount| [code, amount] }
  existing = xero_records("MonthlyAmount").index_by { |r| [r.fields["AccountCode"], r.fields["Month"]] }
  (1..XeroProvider::MONTHS).map { |i| (Time.zone.today << i).strftime("%Y-%m") }.each do |month|
    base.each do |code, amount|
      if (record = existing[[code, month]])
        record.update!(fields: record.fields.merge("Amount" => amount.to_s))
      else
        IntegrationSimulatedRecord.write!(xero_conn, "MonthlyAmount", { "AccountCode" => code, "Month" => month, "Amount" => amount.to_s }, origin: "console")
      end
    end
  end
end

When("I change {string} Sales to {int} in the Xero console") do |month, amount|
  record = xero_records("MonthlyAmount").find { |r| r.fields["AccountCode"] == "200" && r.fields["Month"] == month_of(month).strftime("%Y-%m") }
  # Open the console page that holds the record, in the grid's own order. The Background seeds the four
  # months up to the real date, so after "today is …" the grid can pass one page (25) and the record
  # is not on page 1 (seen in December 2026).
  ordered_ids = xero_records("MonthlyAmount").order(updated_at: :desc, id: :desc).pluck(:id)
  page_no = (ordered_ids.index(record.id) / IntegrationSimulatorConsoleController::PAGE) + 1
  visit integration_simulator_console_records_path(xero_conn, record_type: "MonthlyAmount", edit: record.id, page: page_no)
  find("#console_#{record.id}_Amount").set(amount.to_s)
  click_button "console_save_#{record.id}"
end

When("I click Sync now on the Xero connection") do
  xero_conn.update_columns(sync_started_at: nil)
  visit integration_connection_path(xero_conn)
  click_button "Sync now"
  run = IntegrationSyncRun.where(integration_connection_id: xero_conn.id, kind: "pass").order(:id).last
  # The import's own job (not run automatically in test), as Sidekiq would run it
  ImportUploadJob.perform_now(run.subject_id) if run&.subject_type == "ImportUpload"
end

Then("a security event {string} is recorded via the connect link") do |kind|
  event = SecurityEvent.where(kind:).order(:id).last
  expect([event.details["via"], event.user]).to eq(["connect link", @user])
end

# Showcase E4 — as Demo Fund was: prepared in M1/M2, before Xero existed
Given("the showcase was prepared before Xero") do
  showcase = IntegrationShowcase.find_by!(entity: integration_entity)
  connection = showcase.xero_connection
  connection&.update_columns(status: "disconnected")
  showcase.update!(data: showcase.data.except("xero_connection_id", "portco_id"))
end
