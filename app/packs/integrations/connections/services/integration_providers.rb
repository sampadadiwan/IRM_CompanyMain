# The fixed catalogue of connectors. A firm chooses from it; nothing is loaded from data — keys are
# looked up in a frozen hash of classes, never constantized (security item 4).
# openspec/changes/integration-connections — design card ① and D2. Worked examples H1, E9, X7.
module IntegrationProviders
  class Unknown < StandardError; end

  # Listed on the Integrations page so the roadmap is visible; label-only, never connectable.
  class ComingSoon < IntegrationProvider
    attr_reader :key, :label, :description

    def initialize(key:, label:, description:)
      super()
      @key = key
      @label = label
      @description = description
    end

    def coming_soon? = true
  end

  # Empty since HubSpot and Dynamics 365 were built (crm-connectors-hubspot-dynamics); kept for the next roadmap system
  COMING_SOON = [].freeze

  module_function

  def registry
    { "slack" => SlackProvider, "salesforce" => SalesforceProvider, "xero" => XeroProvider,
      "webhook" => WebhookProvider, "hubspot" => HubspotProvider, "dynamics" => DynamicsProvider,
      "xero_ledger" => XeroLedgerProvider, "teams" => TeamsProvider,
      # document-storage-sync ①
      "sharepoint" => SharepointProvider, "google_drive" => GoogleDriveProvider, "box" => BoxProvider,
      # accounting-connectors — portfolio company books, like Xero
      "quickbooks" => QuickbooksProvider, "zoho_books" => ZohoBooksProvider, "tally" => TallyProvider, "plaid" => PlaidProvider,
      # granola-notes-sync ①
      "granola" => GranolaProvider }.merge(test_registry).freeze
  end

  # X7 — Error case: an unknown key is refused (404), never constantized
  def fetch(key)
    klass = registry[key.to_s]
    raise Unknown, "Unknown integration #{key.to_s.truncate(40)}" unless klass

    klass.new
  end

  def all
    registry.values.map(&:new) + COMING_SOON.map { |attrs| ComingSoon.new(**attrs) }
  end

  # E9 — Edge case: a connector without region credentials shows "Coming soon"
  # integration-entitlements D1 — whether the firm may use this connector for real (Entity#enabled_integrations,
  # switched by CapHive support). Simulated connections don't need it: trying one is how a firm finds out.
  # Connectors with no flag (test stand-ins) are always enabled.
  def enabled?(entity, provider)
    key = (provider.respond_to?(:key) ? provider.key : provider).to_s
    return false if entity.nil?
    return true unless Entity.enabled_integrations.keys.map(&:to_s).include?(key)

    entity.enabled_integrations.public_send(:"#{key}?")
  end

  # The words shown when a connector is off for the firm
  def not_enabled_message(provider)
    "#{provider.label} isn't enabled for your firm. A company admin can ask CapHive to enable it from the Integrations page."
  end

  def connectable?(provider)
    !provider.coming_soon? && provider.configured?
  end

  # Test-only stand-in connectors (design D13); refuses outside the test environment.
  def register_for_test!(key, klass)
    raise "register_for_test! is only for the test environment" unless Rails.env.test?

    test_registry[key.to_s] = klass
  end

  def clear_test_registry!
    test_registry.clear if Rails.env.test?
  end

  def test_registry
    @test_registry ||= {}
  end
end
