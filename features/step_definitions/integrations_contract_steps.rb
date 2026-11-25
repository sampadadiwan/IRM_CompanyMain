# frozen_string_literal: true

# Simulator contract checks (openspec/changes/integration-simulated-systems/business-rules.md H7, E12, X11).

module IntegrationsContractSteps
  def contract_connection(key)
    @contract_connections ||= {}
    @contract_connections[key] ||= begin
      owner = if key == "xero_ledger" then contract_ledger_fund.id
              # a portfolio company's books (Xero; accounting-connectors: QuickBooks, Zoho Books, Tally)
              elsif IntegrationProviders.fetch(key).owner_types.include?("Investor")
                make_portfolio_company(integration_entity, "Contract Portco").id
              end
      IntegrationSimulation.new(execute: true, out: StringIO.new).connect(key, integration_entity.id, owner_id: owner).connection
    end
  end

  def contract_ledger_fund
    entity = integration_entity
    entity.permissions.set(:enable_fund_ledger)
    Entity.where(id: entity.id).update_all(permissions: entity.read_attribute(:permissions))
    fund = Fund.create!(entity:, name: "Contract Ledger Fund", currency: "INR", unit_types: "A", category: "Category II",
                        start_date: Date.new(2026, 1, 1), first_close_date: Date.new(2026, 1, 1), details: "contracts")
    FundLedgerSetting.create!(entity_id: entity.id, fund_id: fund.id, go_live_date: Date.new(2026, 4, 1)).update_columns(enabled: true)
    fund
  end
end
World(IntegrationsContractSteps)

When("the {string} contract checks run against its mock") do |key|
  @contract_results = IntegrationContractChecks.new(key, contract_connection(key)).run
end

Then("every contract passes") do
  expect(@contract_results).not_to be_empty
  failures = @contract_results.reject(&:ok).map { |r| "#{r.name}: #{r.problems.join('; ')}" }
  expect(failures).to be_empty, failures.join("\n")
end

Then("the contract catalogue has no gaps") do
  expect(IntegrationContractChecks.catalogue_problems).to eq([])
end

When("a Slack contract expects {string} to be a number") do |key|
  contract = { "name" => "drift", "request" => { "method" => "POST", "url" => "https://slack.com/api/auth.revoke",
                                                 "headers" => { "Authorization" => "Bearer {{credentials.access_token}}" } },
               "expect" => { "status" => 200, "body_shape" => { key => "number" } } }
  @contract_result = IntegrationContractChecks.new("slack", contract_connection("slack")).check_one(contract)
end

Then("the contract fails with {string}") do |problem|
  expect(@contract_result.ok).to be(false)
  expect(@contract_result.problems).to include(problem)
end

When("the Slack contract checks run against the sandbox") do
  @contract_results = IntegrationContractChecks.live("slack")
end

# X11 — live checks need the region's sandbox credentials; without them the scenario is skipped, not failed
Before("@contract_live") do
  skip_this_scenario("No Slack sandbox credentials") if IntegrationContractChecks.sandbox_credentials("slack").blank?
end
