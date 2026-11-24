# Checks a field mapping against the other system's own description of the object before it is saved
# (integration-field-mapping card ④, D4, D5). Names are checked first, without calling the other system (X4);
# then each field must exist, be writable (outbound) and have a type that can take the CapHive value. Errors are
# plain sentences naming the field and the CRM. Every CRM's description comes in one common shape with Salesforce's
# type words (crm-connectors-hubspot-dynamics ①), and the connector says which of those types take each kind.
# Worked examples X1–X5, X9, X10; crm-connectors X1, X5, X11.
module IntegrationFieldMappingCheck
  # The field types (common words) that can take each kind of CapHive value; a connector may narrow them
  COMPATIBLE = {
    "amount" => %w[currency double int percent],
    "date" => %w[date datetime],
    "text" => %w[string textarea url picklist email phone],
    "fixed" => %w[string textarea picklist],
    "lookup" => %w[reference]
  }.freeze
  KIND_WORDS = { "amount" => "a number field", "date" => "a date field", "text" => "a text field", "fixed" => "a text field",
                 "lookup" => "a lookup to Account" }.freeze
  TYPE_WORDS = { "string" => "a text field", "textarea" => "a text field", "currency" => "a number field", "double" => "a number field",
                 "int" => "a number field", "date" => "a date field", "reference" => "a lookup field", "boolean" => "a checkbox",
                 "picklist" => "a picklist field" }.freeze

  Result = Data.define(:errors, :description) do
    def ok? = errors.empty?
  end

  module_function

  # @param rows [Array<Hash>] { "key", "external_field", "transform", "fixed_value" } — blank external_field = not mapped
  # @param settings [Hash] "external_id_field" (outbound)
  def call(connection, direction, object, rows, settings = {})
    direction = direction.to_s
    label = connection.provider_label
    pattern = direction == "inbound" ? IntegrationFieldMapping::INBOUND_NAME : IntegrationFieldMapping::NAME
    mapped = rows.select { |r| r["external_field"].present? }
    errors = name_errors(object, settings["external_id_field"], mapped, pattern, direction, label)
    return Result.new(errors:, description: nil) if errors.any? # X4 — never send a bad name to the other system

    description = connection.connector.describe_object(connection, object)
    return Result.new(errors: ["#{label} has no object #{object}"], description: nil) unless description # X5

    fields = Array(description["fields"]).index_by { |f| f["name"] }
    errors += if direction == "outbound"
                outbound_errors(connection, object, fields, mapped, settings)
              else
                inbound_errors(object, fields, mapped, settings, label)
              end
    Result.new(errors:, description:)
  end

  # FM X9 — match keys: at least one; external id and tax id name a text field of the CRM's account object
  def match_keys(connection, keys)
    return ["Choose at least one match key"] if keys.empty?

    connector = connection.connector
    named = keys.select { |k| IntegrationMatcher::FIELD_KEYS.include?(k["key"]) }
    missing = named.select { |k| k["field"].blank? }
    return missing.map { |k| "Choose the #{connector.account_word} field for #{IntegrationMatcher::KEY_LABELS[k['key']]}" } if missing.any?

    bad = named.reject { |k| k["field"].match?(IntegrationFieldMapping::NAME) }
    return bad.map { |k| "#{k['field'].truncate(40)} isn't a #{connection.provider_label} field name" } if bad.any? # never sent to the CRM
    return [] if named.empty?

    account = connector.account_object
    fields = Array(connector.describe_object(connection, account)&.dig("fields")).index_by { |f| f["name"] }
    text = connector.compatible_types.fetch("text")
    named.filter_map do |k|
      field = fields[k["field"]]
      next "#{k['field']} isn't a field of #{account}" unless field
      next "#{k['field']} is #{field['type']}; #{IntegrationMatcher::KEY_LABELS[k['key']]} needs a text field" unless text.include?(field["type"])
    end
  end

  def name_errors(object, external_id_field, mapped, pattern, direction, label)
    errors = []
    errors << "#{object.to_s.truncate(40)} isn't a #{label} object name" unless object.to_s.match?(IntegrationFieldMapping::NAME)
    errors << "#{external_id_field.truncate(40)} isn't a #{label} field name" if direction == "outbound" && external_id_field.present? && !external_id_field.match?(IntegrationFieldMapping::NAME)
    mapped.each do |r|
      errors << "#{r['external_field'].to_s.truncate(40)} isn't a #{label} field name" unless r["external_field"].to_s.match?(pattern)
    end
    errors
  end

  def outbound_errors(connection, object, fields, mapped, settings)
    errors = []
    external_id = settings["external_id_field"].to_s
    id_field = fields[external_id]
    if external_id.blank?
      errors << "Choose the field CapHive writes its id into (an external id field)"
    elsif id_field.nil?
      errors << "#{external_id} isn't a field of #{object}"
    elsif id_field["externalId"] != true
      errors << "#{external_id} isn't an external id field in #{connection.provider_label}" # X3
    end
    errors << "Map at least one figure" if mapped.none? { |r| IntegrationFieldCatalogue.field(:outbound, r["key"])&.kind != "fixed" }
    used = mapped.pluck("external_field") + [external_id]
    used.tally.each { |name, n| errors << "#{name} is used more than once" if n > 1 && name.present? }
    compatible = connection.connector.compatible_types
    mapped.each do |row|
      catalogue = IntegrationFieldCatalogue.field(:outbound, row["key"]) || next
      field = fields[row["external_field"]]
      next errors << "#{row['external_field']} isn't a field of #{object}" unless field # X1
      next errors << "#{row['external_field']} can't be written by CapHive" unless field["createable"] && field["updateable"]

      error = type_error(row["external_field"], field, catalogue, compatible)
      errors << error if error
    end
    errors
  end

  def inbound_errors(object, fields, mapped, settings = {}, label = "Salesforce")
    errors = []
    won = settings["won_field"].to_s
    if won.blank? || settings["won_value"].blank?
      errors << "Choose what marks a deal as won (a field and its value)"
    elsif !won.match?(IntegrationFieldMapping::NAME)
      errors << "#{won.truncate(40)} isn't a #{label} field name"
    elsif fields[won].nil?
      errors << "#{won} isn't a field of #{object}"
    elsif fields[won]["type"] == "boolean" && %w[true false].exclude?(settings["won_value"].to_s)
      errors << "#{won} is a checkbox; its value is true or false" # FM X11
    elsif (values = Array(fields[won]["picklistValues"]).pluck("value")).any? && values.exclude?(settings["won_value"])
      errors << "#{settings['won_value']} isn't a value of #{won} (#{values.join(', ')})"
    end
    %w[name amount].each do |key|
      errors << "Choose the field for the deal's #{key}" if mapped.none? { |r| r["key"] == key }
    end
    errors + mapped.filter_map do |row|
      name = row["external_field"].to_s
      next if name.include?(".") # a relationship (Owner.Name, company.name): the CRM checks it on the query
      next "#{name} isn't a field of #{object}" unless fields[name] # X10
    end
  end

  # X2 — the field's type must be able to take the CapHive value; a lookup must point to the CRM's account
  def type_error(name, field, catalogue, compatible = COMPATIBLE)
    kind = catalogue.kind
    type = field["type"].to_s
    ok = compatible.fetch(kind).include?(type) && (kind != "lookup" || Array(field["referenceTo"]).include?("Account"))
    return nil if ok

    "#{name} is #{TYPE_WORDS.fetch(type, "a #{type} field")}; #{catalogue.label} needs #{KIND_WORDS.fetch(kind)}"
  end
end
