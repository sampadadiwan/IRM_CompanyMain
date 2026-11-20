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

  COMING_SOON = [
    { key: "salesforce", label: "Salesforce", description: "Keep LP figures in step with Salesforce" },
    { key: "dynamics", label: "Dynamics 365", description: "Keep LP figures in step with Dynamics 365" },
    { key: "hubspot", label: "HubSpot", description: "Keep LP figures in step with HubSpot" },
    { key: "xero", label: "Xero", description: "Bring in fund books and portfolio company figures" }
  ].freeze

  module_function

  def registry
    { "slack" => SlackProvider }.merge(test_registry).freeze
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

  # D16 — the simulator for a connectable key (E46: every connectable connector has one)
  def simulator(key)
    klass = fetch(key).simulator_class
    raise Unknown, "No simulator for #{key.to_s.truncate(40)}" unless klass

    klass.new
  end

  # E9 — Edge case: a connector without region credentials shows "Coming soon"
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
