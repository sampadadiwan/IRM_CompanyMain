# frozen_string_literal: true

# App credentials for the accounting connectors while an @integration_stubs scenario runs (accounting-connectors), beside
# slack_stubs.rb's for the others. Tally needs none.
Around("@integration_stubs") do |_scenario, block|
  QuickbooksProvider.test_credentials = { client_id: "test-quickbooks-client", client_secret: "test-quickbooks-secret" }
  ZohoBooksProvider.test_credentials = { client_id: "test-zoho-client", client_secret: "test-zoho-secret" }
  block.call
ensure
  QuickbooksProvider.test_credentials = nil
  ZohoBooksProvider.test_credentials = nil
end
