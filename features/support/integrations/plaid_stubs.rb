# frozen_string_literal: true

# plaid-bank-feed — Plaid's app credentials while an @integration_stubs scenario runs, so the region counts as "set up"
# (real Connect button shown). Scenarios connect through the simulated Link only: nothing ever reaches Plaid.
Around("@integration_stubs") do |_scenario, block|
  PlaidProvider.test_credentials = { client_id: "test-plaid-client", secret: "test-plaid-secret" }
  block.call
ensure
  PlaidProvider.test_credentials = nil
end
