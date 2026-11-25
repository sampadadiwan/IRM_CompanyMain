# The in-process mock vendor APIs, by connector key (openspec/changes/integration-simulated-systems, ③).
# A fixed table of classes — never constantized from data.
module IntegrationMockApis
  class Unknown < StandardError; end

  REGISTRY = { "slack" => "SlackMockApi", "salesforce" => "SalesforceMockApi", "xero" => "XeroMockApi",
               "webhook" => "WebhookMockApi", "hubspot" => "HubspotMockApi", "dynamics" => "DynamicsMockApi",
               "xero_ledger" => "XeroLedgerMockApi",
               "quickbooks" => "QuickbooksMockApi", "zoho_books" => "ZohoBooksMockApi", "tally" => "TallyMockApi" }.freeze

  module_function

  def for(key)
    name = REGISTRY[key.to_s] || raise(Unknown, "No mock API for #{key.to_s.truncate(40)}")
    { "SlackMockApi" => SlackMockApi, "SalesforceMockApi" => SalesforceMockApi, "XeroMockApi" => XeroMockApi,
      "WebhookMockApi" => WebhookMockApi, "HubspotMockApi" => HubspotMockApi, "DynamicsMockApi" => DynamicsMockApi,
      "XeroLedgerMockApi" => XeroLedgerMockApi,
      "QuickbooksMockApi" => QuickbooksMockApi, "ZohoBooksMockApi" => ZohoBooksMockApi, "TallyMockApi" => TallyMockApi }.fetch(name).new
  end

  def keys = REGISTRY.keys
end
