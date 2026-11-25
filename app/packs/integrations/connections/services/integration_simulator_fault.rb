# Faults: make a simulated connection's next call (or every call until cleared) fail the way the real
# vendor fails (integration-simulated-systems, card ⑦, D7). Stored on the connection; consumed under a
# row lock so two concurrent calls can't both use one "next call" fault.
# Worked examples E10, E11, X5, X7.
module IntegrationSimulatorFault
  KINDS = {
    "refused" => "Access refused",
    "rate_limited" => "Too many requests",
    "unavailable" => "Temporarily down",
    "field_rejected" => "Field rejected"
  }.freeze
  SCOPES = { "next" => "Next call only", "every" => "Every call until cleared" }.freeze

  class Invalid < StandardError; end

  module_function

  def current(connection)
    connection.settings_hash["simulator_fault"]
  end

  def set!(connection, kind:, scope:, field: nil)
    raise Invalid, "Pick a fault" unless KINDS.key?(kind.to_s)
    raise Invalid, "Pick next call or every call" unless SCOPES.key?(scope.to_s)

    fault = { "kind" => kind.to_s, "scope" => scope.to_s }
    fault["field"] = field.to_s.first(60) if kind.to_s == "field_rejected" && field.present?
    connection.update!(settings: connection.settings_hash.merge("simulator_fault" => fault))
    fault
  end

  def clear!(connection)
    connection.update!(settings: connection.settings_hash.except("simulator_fault"))
  end

  # The fault that applies to this call, or nil. A "next" fault is used up by the first caller.
  def consume!(connection)
    return nil unless connection&.persisted? && current(connection)

    connection.with_lock do
      fault = current(connection)
      clear!(connection) if fault && fault["scope"] == "next"
      fault
    end
  end

  def describe(fault)
    return nil unless fault

    label = KINDS.fetch(fault["kind"], fault["kind"]).downcase
    label += " (#{fault['field']})" if fault["field"].present?
    "#{label} (#{fault['scope'] == 'next' ? 'next call' : 'every call'})"
  end
end
