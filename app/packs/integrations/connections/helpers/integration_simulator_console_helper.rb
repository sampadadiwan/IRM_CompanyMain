# Console labels and inputs from the record rules (integration-simulated-systems card ⑧)
module IntegrationSimulatorConsoleHelper
  # "AccountId" → "Account Id", "close_date" → "Close date"; Salesforce custom fields (…__c) keep their API name
  def console_field_label(name, rule = {})
    return rule["label"] if rule["label"].present?
    return name if name.end_with?("__c")

    name.match?(/[A-Z]/) ? name.gsub(/([a-z\d])([A-Z])/, '\\1 \\2') : name.humanize
  end
end
