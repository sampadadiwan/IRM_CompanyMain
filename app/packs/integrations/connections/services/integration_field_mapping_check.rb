# Checks a field mapping against the other system's own description of the object before it is saved
# (integration-field-mapping card ④, D4, D5). Names are checked first, without calling the other system (X4);
# then each field must exist, be writable (outbound) and have a type that can take the CapHive value. Errors are
# plain sentences naming the field. Worked examples X1–X5, X9, X10.
module IntegrationFieldMappingCheck
  # Salesforce field types that can take each kind of CapHive value
  COMPATIBLE = {
    "amount" => %w[currency double int percent],
    "date" => %w[date datetime],
    "text" => %w[string textarea url picklist email phone],
    "fixed" => %w[string textarea picklist],
    "lookup" => %w[reference]
  }.freeze
  KIND_WORDS = { "amount" => "a number field", "date" => "a date field", "text" => "a text field", "fixed" => "a text field",
                 "lookup" => "a lookup to Account" }.freeze

  Result = Data.define(:errors, :description) do
    def ok? = errors.empty?
  end

  module_function

  # @param rows [Array<Hash>] { "key", "external_field", "transform", "fixed_value" } — blank external_field = not mapped
  # @param settings [Hash] "external_id_field" (outbound)
  def call(connection, direction, object, rows, settings = {})
    direction = direction.to_s
    pattern = direction == "inbound" ? IntegrationFieldMapping::INBOUND_NAME : IntegrationFieldMapping::NAME
    mapped = rows.select { |r| r["external_field"].present? }
    errors = name_errors(object, settings["external_id_field"], mapped, pattern, direction)
    return Result.new(errors:, description: nil) if errors.any? # X4 — never send a bad name to the other system

    description = connection.connector.describe_object(connection, object)
    return Result.new(errors: ["Salesforce has no object #{object}"], description: nil) unless description # X5

    fields = Array(description["fields"]).index_by { |f| f["name"] }
    errors += direction == "outbound" ? outbound_errors(object, fields, mapped, settings) : inbound_errors(object, fields, mapped)
    Result.new(errors:, description:)
  end

  def name_errors(object, external_id_field, mapped, pattern, direction)
    errors = []
    errors << "#{object.to_s.truncate(40)} isn't a Salesforce object name" unless object.to_s.match?(IntegrationFieldMapping::NAME)
    errors << "#{external_id_field.truncate(40)} isn't a Salesforce field name" if direction == "outbound" && external_id_field.present? && !external_id_field.match?(IntegrationFieldMapping::NAME)
    mapped.each do |r|
      errors << "#{r['external_field'].to_s.truncate(40)} isn't a Salesforce field name" unless r["external_field"].to_s.match?(pattern)
    end
    errors
  end

  def outbound_errors(object, fields, mapped, settings)
    errors = []
    external_id = settings["external_id_field"].to_s
    id_field = fields[external_id]
    if external_id.blank?
      errors << "Choose the field CapHive writes its id into (an external id field)"
    elsif id_field.nil?
      errors << "#{external_id} isn't a field of #{object}"
    elsif id_field["externalId"] != true
      errors << "#{external_id} isn't an external id field in Salesforce" # X3
    end
    errors << "Map at least one figure" if mapped.none? { |r| IntegrationFieldCatalogue.field(:outbound, r["key"])&.kind != "fixed" }
    used = mapped.pluck("external_field") + [external_id]
    used.tally.each { |name, n| errors << "#{name} is used more than once" if n > 1 && name.present? }
    mapped.each do |row|
      catalogue = IntegrationFieldCatalogue.field(:outbound, row["key"]) || next
      field = fields[row["external_field"]]
      next errors << "#{row['external_field']} isn't a field of #{object}" unless field # X1
      next errors << "#{row['external_field']} can't be written by CapHive" unless field["createable"] && field["updateable"]

      errors << type_error(row["external_field"], field, catalogue) if type_error(row["external_field"], field, catalogue)
    end
    errors
  end

  def inbound_errors(object, fields, mapped)
    mapped.filter_map do |row|
      name = row["external_field"].to_s
      next if name.include?(".") # a relationship (Owner.Name): Salesforce checks it on the query
      next "#{name} isn't a field of #{object}" unless fields[name] # X10
    end
  end

  # X2 — the field's Salesforce type must be able to take the CapHive value
  def type_error(name, field, catalogue)
    kind = catalogue.kind
    type = field["type"].to_s
    ok = COMPATIBLE.fetch(kind).include?(type) && (kind != "lookup" || Array(field["referenceTo"]).include?("Account"))
    return nil if ok

    words = { "string" => "a text field", "textarea" => "a text field", "currency" => "a number field", "double" => "a number field",
              "date" => "a date field", "reference" => "a lookup field", "boolean" => "a checkbox" }.fetch(type, "a #{type} field")
    "#{name} is #{words}; #{catalogue.label} needs #{KIND_WORDS.fetch(kind)}"
  end
end
