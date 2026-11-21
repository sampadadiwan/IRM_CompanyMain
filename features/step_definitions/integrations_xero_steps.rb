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
  def connect_simulated_xero(company, tenant_index: 0)
    provider = IntegrationProviders.fetch("xero")
    code = IntegrationSimulatedConsent.issue!(provider_key: "xero", entity_id: company.entity_id, user_id: nil,
                                              redirect_uri: provider.redirect_uri, choice: { "organisations" => 2 })
    grant = provider.exchange_code(code:, simulated: true, entity_id: company.entity_id)
    IntegrationOrganisationChoice.connect!(provider:, grant:, tenant: grant.settings["tenants"][tenant_index], owner: company, user: nil)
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
  @xero_connection = connect_simulated_xero(portfolio_company(name))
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
