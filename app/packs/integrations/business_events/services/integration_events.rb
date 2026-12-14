# The business events connectors can subscribe to (integration-connections, card ④). Each entry says
# which model fires it and the transition test, checked in after_save by IntegrationEventObserver.
# Business code never calls integrations code (D5).
module IntegrationEvents
  Event = Data.define(:key, :label, :description, :model, :test)

  CATALOGUE = [
    Event.new(key: "capital_call.approved", label: "Capital call approved",
              description: "A capital call is approved: its name, fund, amount and due date.",
              model: "CapitalCall", test: ->(r) { r.saved_change_to_approved?(from: false, to: true) }),
    Event.new(key: "capital_remittance.paid", label: "Investor payment received in full",
              description: "An investor's remittance becomes Paid: the call and how many investors have paid.",
              model: "CapitalRemittance", test: ->(r) { r.saved_change_to_status? && r.status == "Paid" }),
    Event.new(key: "capital_distribution.approved", label: "Distribution approved",
              description: "A distribution is approved: its title, fund and gross amount.",
              model: "CapitalDistribution", test: ->(r) { r.saved_change_to_approved?(from: false, to: true) })
  ].freeze

  module_function

  def keys = CATALOGUE.map(&:key)

  def fetch(key)
    CATALOGUE.find { |event| event.key == key.to_s }
  end

  # Not a business event: a connector's "Send all figures" delivery (salesforce-connector D2)
  # document-storage-sync ③ — the document events of storage connectors have their own catalogue
  def label(key) = key.to_s == "figures.all" ? "Send all figures" : fetch(key)&.label || IntegrationDocumentEvents.label(key)

  def for_model(model_name)
    CATALOGUE.select { |event| event.model == model_name }
  end
end
