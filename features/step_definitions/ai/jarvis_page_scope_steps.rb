# frozen_string_literal: true

# Steps for the "This page" limit (features/ai/jarvis/jarvis_page_scope.feature, features/security/jarvis_page_scope.feature).
module JarvisPageScopeSteps
  def jarvis_portfolio_investment(fund, company_name, fmv)
    firm = fund.entity
    company = Investor.find_by(entity_id: firm.id, investor_name: company_name) ||
              FactoryBot.create(:investor, entity: firm, investor_entity: FactoryBot.create(:entity, entity_type: "Company", name: company_name),
                                           investor_name: company_name, category: "Portfolio Company")
    instrument = FactoryBot.create(:investment_instrument, entity: firm, portfolio_company: company)
    aggregate = AggregatePortfolioInvestment.new(fund:, entity: firm, portfolio_company: company, investment_instrument: instrument)
    aggregate.save!(validate: false)
    investment = FactoryBot.build(:portfolio_investment, fund:, entity: firm, investment_instrument: instrument, portfolio_company: company,
                                                         aggregate_portfolio_investment: aggregate, quantity: 100, excused_folio_ids: [])
    investment.save!(validate: false)
    # Every money column the tool formats must hold a value (a blank one reads as nil and the tool answers "lookup failed")
    investment.update_columns(fmv_cents: fmv * 100, amount_cents: fmv * 80, ex_expenses_amount_cents: fmv * 80, net_amount_cents: fmv * 80,
                              net_bought_amount_cents: fmv * 80, cost_of_remaining_cents: fmv * 80, cost_of_sold_cents: 0,
                              transfer_amount_cents: 0, gain_cents: 0, unrealized_gain_cents: fmv * 20)
    investment
  end

  def jarvis_page_scope_start(fund_name)
    fund = jarvis_fund(fund_name)
    jarvis_start!(page: { page_type: "Fund", page_id: fund.id, page_path: "/funds/#{fund.id}", page_label: fund_name })
  end

  def jarvis_patch_scope(on, session = jarvis_session_of(@user))
    @jarvis_scope_session = session
    page.driver.browser.process(:patch, "/jarvis_sessions/#{session.id}/page_scope", { on: on }.to_json,
                                "CONTENT_TYPE" => "application/json", "HTTP_ACCEPT" => "application/json")
    @jarvis_status = jarvis_response.status
  end
end

World(JarvisPageScopeSteps)

Given("Demo Capital has the funds {string} and {string} with a portfolio investment each") do |first, second|
  @fund_one = jarvis_fund(first)
  @fund_other = jarvis_fund(second)
  @jarvis_investments = { first => jarvis_portfolio_investment(@fund_one, "Acme Robotics", 5_000_000),
                          second => jarvis_portfolio_investment(@fund_other, "Zeta Labs", 9_000_000) }
end

When("Meera starts Jarvis from the page of the fund {string}") { |name| jarvis_page_scope_start(name) }

When("Meera switches {string} off") { |_pill| jarvis_patch_scope(false) }
When("Meera switches {string} on") { |_pill| jarvis_patch_scope(true) }

Then("the page limit answers on {string}") do |value|
  expect(@jarvis_json["on"].to_s).to eq(value)
end

Then("the rows of the answer belong to the fund {string}") do |name|
  expect(jarvis_for_model["data"].pluck("id")).to eq([@jarvis_investments.fetch(name).id])
end

Then("the session counts {int} lookups") do |count|
  expect(jarvis_session_of(@user).lookups_count).to eq(count)
end

Then("the session has no page limit") do
  expect(jarvis_session_of(@user).page_scope).to be_nil
end

Then("the session is limited to the fund {string}") do |name|
  expect(jarvis_session_of(@user).page_scope).to include("type" => "Fund", "id" => @fund_one.id, "label" => name, "on" => true)
end

# ── Browser ──

Given("Meera visits the page of the fund {string}") do |_name|
  visit("/funds/#{@fund_one.id}")
  wait_for_page_to_settle
end

Then("the {string} pill is on and says {string}") do |_pill, words|
  expect(page).to have_css("#jarvis-include-page:checked", visible: :all)
  expect(page).to have_css("#jarvis-page-ref .aic-page-ref-on", text: words, visible: :visible)
end

When("Meera clicks the {string} pill") do |_pill|
  find("#jarvis-page-ref label.aic-page-ref-chip").click
end

Then("the {string} pill is off and says {string}") do |_pill, words|
  expect(page).to have_css("#jarvis-include-page:not(:checked)", visible: :all)
  expect(page).to have_css("#jarvis-page-ref .aic-page-ref-off", text: words, visible: :visible)
end

Then("the session's page limit is {word} on the server") do |state|
  # The click is answered by the server; wait for it to be stored
  expect(page).to have_css("#jarvis-page-ref")
  eventually { expect(jarvis_session_of(@user).page_scope["on"]).to eq(state == "on") }
end

Then("the fake Gemini was told {string}") do |text|
  eventually { expect(page.evaluate_script("window.__jarvisFakeNotes || []")).to include(text) }
end

Then("there is no {string} pill") do |_pill|
  expect(page).to have_no_css("#jarvis-page-ref")
end

# ── Security ──

Given("Arjun's session is limited to the fund {string}") do |name|
  @other_session.update!(page_scope: { "type" => "Fund", "id" => @fund_one.id, "label" => name, "on" => true })
end

When("Meera switches Arjun's page limit off") { jarvis_patch_scope(false, @other_session) }

Then("Arjun's page limit is still on") do
  expect(@other_session.reload.page_scope["on"]).to be(true)
end

When("Meera starts Jarvis claiming to be on the other firm's fund") do
  fund = Fund.find_by!(name: "Hidden Fund")
  jarvis_start!(page: { page_type: "Fund", page_id: fund.id, page_path: "/funds/#{fund.id}", page_label: "Hidden Fund" })
end

# E196 / E197 — companies reached through the fund's investments
Then("the answer's companies are {string}") do |names|
  expect(jarvis_for_model["data"].map { |row| row["name"] || row["investor_name"] }).to match_array(names.split(", "))
end

When("Meera asks for the snapshot of the company {string} as {string}") do |name, call_ref|
  company = Investor.find_by!(investor_name: name)
  step %(Meera forwards tool call "get_portfolio_company_snapshot" as "#{call_ref}" for turn 1 with:), %({"portfolio_company_id": #{company.id}})
end
