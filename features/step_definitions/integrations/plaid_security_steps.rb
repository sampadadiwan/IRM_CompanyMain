# frozen_string_literal: true

# plaid-bank-feed § 4 (S1–S4): requests the screens never make, sent signed in as the user, and the cross-firm read check.
# Builds on plaid_steps.rb (Orbit Capital, Alpha Growth Fund I, Sam) and capital_call_bank_feed_steps.rb (the feed run).

module PlaidSecuritySteps
  # A signed-in request session for the user (password + the required second factor), as a browser would hold
  def plaid_session_for(user)
    integration_sign_in(ActionDispatch::Integration::Session.new(Rails.application), user)
  end

  # Remember what came back, for "the bank feed request was refused"
  def plaid_direct_post(user, path, params)
    @plaid_session = plaid_session_for(user)
    @plaid_session.post(path, params:)
    @plaid_response = @plaid_session.response
  end

  def plaid_link_token_attempt(user)
    @plaid_calls_before = IntegrationSimulatedApiCall.count
    plaid_direct_post(user, plaid_link_token_path, { fund_id: plaid_fund.id })
  end

  def plaid_connect_attempt(user)
    @plaid_calls_before = IntegrationSimulatedApiCall.count
    plaid_direct_post(user, plaid_connections_path, { fund_id: plaid_fund.id, public_token: "public-sandbox-#{SecureRandom.hex(4)}",
                                                      institution_name: "Chase", account_ids: ["acc-1"], capital_call_id: plaid_call.id })
  end
end
World(PlaidSecuritySteps)

# S1 — another firm with integrations switched on and its own company admin
Given("Kai is a company admin of Nova Partners with integrations on") do
  @nova = FactoryBot.create(:entity, name: "Nova Partners", entity_type: "Investment Fund")
  set_entity_flag(@nova, :enable_integrations)
  @kai = FactoryBot.create(:user, entity: @nova, first_name: "Kai", last_name: "Ng")
  @kai.add_role :company_admin
end

# S4 — the investor's own user, as in X3
Given("the Trust contact has a login") do
  investor = @remittances_by_investor.fetch("Smith Family Trust").investor
  @trust_contact = FactoryBot.create(:user, entity: investor.investor_entity, first_name: "Trust", last_name: "Contact")
  @trust_contact.add_role :investor
end

# S2 — Nova's own USD fund, Plaid connection and one kept deposit that would match the Trust on Alpha's Call #3
Given("Nova Partners' fund has a kept $250,000 deposit from {string} on 03\\/12\\/2026") do |name|
  nova = FactoryBot.create(:entity, name: "Nova Partners", entity_type: "Investment Fund")
  fund = FactoryBot.create(:fund, entity: nova, name: "Nova Fund", currency: "USD")
  connection = IntegrationConnection.create!(entity: nova, owner: fund, provider: "plaid", name: "Chase · ****9911 (simulated)", status: "connected",
                                             external_account_id: "plaid:nova", external_account_name: "Chase · ****9911 (simulated)",
                                             credentials: { "access_token" => "access-nova" }.to_json, settings: { "item_id" => "item-nova" },
                                             subscribed_events: [], connected_at: 2.days.ago)
  BankFeedDeposit.create!(entity: nova, fund:, integration_connection: connection, transaction_id: "txn-nova-1", account_mask: "9911",
                          date: Date.new(2026, 12, 3), amount_cents: 25_000_000, currency: "USD",
                          description: "FEDWIRE CREDIT VIA: CITIBANK/021000089 B/O: #{name}", counterparty_name: name)
end

When("Kai asks for a Plaid link token for Alpha Growth Fund I directly") { plaid_link_token_attempt(@kai) }
When("Kai posts a bank connection for Alpha Growth Fund I directly") { plaid_connect_attempt(@kai) }
When("Sam posts a bank connection for Alpha Growth Fund I directly") { plaid_connect_attempt(@sam) }
When("the Trust contact asks for a Plaid link token for Alpha Growth Fund I directly") { plaid_link_token_attempt(@trust_contact) }

# Refused: no link token handed out and no "connected" redirect — a 404/403, or a redirect with the not-authorised alert
Then("the bank feed request was refused") do
  expect(@plaid_response.body).not_to include("link_token")
  expect(@plaid_response.status).not_to eq(200)
  expect(@plaid_session.flash[:notice].to_s).not_to include("connected") if @plaid_response.redirect?
end

Then("Alpha Growth Fund I has no bank connection") do
  expect(IntegrationConnection.where(provider: "plaid", owner: plaid_fund)).to be_empty
end

Then("nothing was sent to Plaid") do
  expect(IntegrationSimulatedApiCall.count).to eq(@plaid_calls_before)
end
