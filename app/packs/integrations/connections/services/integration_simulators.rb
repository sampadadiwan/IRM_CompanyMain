# The tabs of the Simulators page (design D17): one per connectable connector that ships a simulator.
# A connector may contribute its own tab partial at
# app/packs/integrations/<key>/views/integration_simulators/_<key>_tab.html.erb; otherwise the generic
# tab is used. Worked examples H21, E47.
module IntegrationSimulators
  Tab = Data.define(:key, :label, :provider) do
    def frame_id = "integration_simulator_tab_#{key}"
    def custom_partial = "integration_simulators/#{key}_tab"
  end

  module_function

  # Simulators need no region credentials, so a connector is listed whether or not it is configured
  def tabs
    IntegrationProviders.registry.keys.filter_map do |key|
      provider = IntegrationProviders.fetch(key)
      next unless provider.simulatable? # has a mock vendor API (integration-simulated-systems)

      Tab.new(key:, label: provider.label, provider:)
    end
  end

  # X21 — Error case: an unknown key or a connector without a simulator is not a tab
  def fetch(key)
    tabs.find { |tab| tab.key == key.to_s } || raise(IntegrationProviders::Unknown, "No simulator for #{key.to_s.truncate(40)}")
  end
end
