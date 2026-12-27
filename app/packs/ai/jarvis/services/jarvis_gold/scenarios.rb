# frozen_string_literal: true

module JarvisGold
  # Builds the records the ready gold items are about, on the demo firm (task 1.3). The builders live on JarvisDemoSeed; this lists
  # which scenarios the ready items need and runs each once. Idempotent: a second run changes nothing.
  module Scenarios
    module_function

    # @return [String] "30 scenarios ready" (the count of ready items whose scenario exists)
    # @raise [JarvisDemoSeed::Refused] in production and on the production-data copy
    def call
      JarvisDemoSeed.refuse_unless_safe!
      JarvisDemoSeed.new.seed
      # A question with no scenario is about a standing demo firm (Item#validate!): that firm already has the records
      items = Item.ready.reject { |item| item.scenario.empty? }
      unknown = items.map(&:scenario).uniq - JarvisDemoSeed::SCENARIO_BUILDERS.keys
      raise ArgumentError, "unknown scenario #{unknown.join(', ')}" if unknown.any?

      items.map(&:scenario).uniq.each { |key| JarvisDemoSeed.new.build_scenario(key) }
      "#{items.size} scenarios ready"
    end
  end
end
