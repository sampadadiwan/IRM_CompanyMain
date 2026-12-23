# The in-process mock vendor APIs, by connector key (openspec/changes/integration-simulated-systems, ③).
# A fixed table of classes — never constantized from data.
module IntegrationMockApis
  class Unknown < StandardError; end

  REGISTRY = { "slack" => "SlackMockApi", "salesforce" => "SalesforceMockApi", "xero" => "XeroMockApi",
               "webhook" => "WebhookMockApi", "hubspot" => "HubspotMockApi", "dynamics" => "DynamicsMockApi",
               "xero_ledger" => "XeroLedgerMockApi", "teams" => "TeamsMockApi",
               # document-storage-sync ⑧
               "sharepoint" => "SharepointMockApi", "google_drive" => "GoogleDriveMockApi", "box" => "BoxMockApi",
               "quickbooks" => "QuickbooksMockApi", "zoho_books" => "ZohoBooksMockApi", "tally" => "TallyMockApi",
               # plaid-bank-feed
               "plaid" => "PlaidMockApi",
               # granola-notes-sync
               "granola" => "GranolaMockApi" }.freeze

  module_function

  def for(key)
    name = REGISTRY[key.to_s] || raise(Unknown, "No mock API for #{key.to_s.truncate(40)}")
    { "SlackMockApi" => SlackMockApi, "SalesforceMockApi" => SalesforceMockApi, "XeroMockApi" => XeroMockApi,
      "WebhookMockApi" => WebhookMockApi, "HubspotMockApi" => HubspotMockApi, "DynamicsMockApi" => DynamicsMockApi,
      "XeroLedgerMockApi" => XeroLedgerMockApi, "TeamsMockApi" => TeamsMockApi, "SharepointMockApi" => SharepointMockApi,
      "GoogleDriveMockApi" => GoogleDriveMockApi, "BoxMockApi" => BoxMockApi,
      "QuickbooksMockApi" => QuickbooksMockApi, "ZohoBooksMockApi" => ZohoBooksMockApi, "TallyMockApi" => TallyMockApi, "PlaidMockApi" => PlaidMockApi,
      "GranolaMockApi" => GranolaMockApi }.fetch(name).new
  end

  def keys = REGISTRY.keys
end
