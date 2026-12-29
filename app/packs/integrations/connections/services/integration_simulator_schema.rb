# Record rules, id formats and starting data of a connector's simulated system, read from
# app/packs/integrations/<key>/simulator/{schema,seed}.yml (design D6, card ⑤). Every write to a
# simulated record — from a mock API or the console — is checked here.
# Worked examples E1–E5, E13.
class IntegrationSimulatorSchema
  class Invalid < StandardError
    attr_reader :messages

    def initialize(messages)
      @messages = Array(messages)
      super(@messages.join(" "))
    end
  end

  TYPES = %w[string text integer decimal boolean date datetime picklist json].freeze
  MAX_RECORDS = 5_000
  MAX_FIELDS_BYTES = 16.kilobytes
  ID_FORMATS = %w[slack_ts slack_channel slack_user salesforce_id hubspot_id guid graph_item google_drive_id box_id quickbooks_id
                  zoho_id plaid_id granola_id].freeze

  def self.for(key)
    @cache ||= {}
    @cache.delete(key.to_s) if Rails.env.development?
    @cache[key.to_s] ||= new(key.to_s)
  end

  attr_reader :key

  def initialize(key)
    @key = key
    dir = Rails.root.join("app/packs/integrations/#{key}/simulator")
    @schema = YAML.safe_load_file(dir.join("schema.yml"))
    @seed = YAML.safe_load_file(dir.join("seed.yml"))
    check_schema!
  end

  def record_types
    @schema.fetch("record_types").keys
  end

  def record_type!(type)
    @schema.fetch("record_types")[type.to_s] || raise(Invalid, "Unknown record type #{type.to_s.truncate(40)}")
  end

  def label(type) = record_type!(type)["label"]
  def fields(type) = record_type!(type).fetch("fields")
  def display(type) = record_type!(type).fetch("display")

  # A connector's own console tools for this record type (a partial path), e.g. Slack's Save to CapHive
  def console_partial(type) = record_type!(type)["console_partial"]

  def seed_records
    Array(@seed["records"])
  end

  # E1–E4 — Edge cases: required, too long, not allowed, undeclared. Returns the cleaned fields.
  def validate!(type, attrs)
    spec = fields(type)
    attrs = attrs.to_h.transform_keys(&:to_s)
    errors = (attrs.keys - spec.keys).map { |name| "#{name.humanize} is not a field of #{type}." } # E4
    spec.each do |name, rule|
      value = attrs[name]
      label = name.humanize
      if value.blank?
        errors << "#{label} is required." if rule["required"]
        next
      end
      errors << "#{label} is too long (at most #{rule['max_length']} characters)." if rule["max_length"] && value.to_s.length > rule["max_length"]
      errors << "#{label} must be one of: #{rule['values'].join(', ')}." if rule["type"] == "picklist" && rule["values"].exclude?(value.to_s)
    end
    raise Invalid, errors if errors.any?

    attrs.slice(*spec.keys).compact_blank
  end

  # E13 — vendor-format ids
  def new_external_id(type)
    case record_type!(type)["id_format"]
    when "slack_ts" then format("%<sec>d.%<usec>06d", sec: Time.current.to_i, usec: SecureRandom.random_number(1_000_000))
    when "slack_channel" then "C#{SecureRandom.alphanumeric(8).upcase}"
    when "slack_user" then "U#{SecureRandom.alphanumeric(8).upcase}"
    # Salesforce: an 18-character id whose first 3 characters name the object (001 Account, 006 Opportunity)
    when "salesforce_id" then "#{record_type!(type).fetch('id_prefix')}#{SecureRandom.alphanumeric(12)}SIM"
    # HubSpot: a numeric id (crm-connectors-hubspot-dynamics ⑥)
    when "hubspot_id" then (10_000_000_000 + SecureRandom.random_number(89_999_999_999)).to_s
    # document-storage-sync — Graph drive item ids (34 base32 characters), Drive file ids (33), Box ids (numeric)
    when "graph_item" then "01#{SecureRandom.base58(32).upcase.tr('0O1IL', 'ABCDE')}"
    when "google_drive_id" then "1#{SecureRandom.alphanumeric(32)}"
    when "box_id" then (100_000_000_000 + SecureRandom.random_number(899_999_999_999)).to_s
    # QuickBooks Online: a small number per company; Zoho Books: a long number (accounting-connectors ②③)
    when "quickbooks_id" then (100 + SecureRandom.random_number(900_000)).to_s
    when "zoho_id" then (460_000_000_000_000 + SecureRandom.random_number(999_999_999)).to_s
    # plaid-bank-feed — Plaid's transaction / account ids: 37 letters and digits
    when "plaid_id" then SecureRandom.alphanumeric(37)
    # granola-notes-sync — Granola's note ids: not_ and 14 letters and digits
    when "granola_id" then "not_#{SecureRandom.alphanumeric(14)}"
    else SecureRandom.uuid
    end
  end

  private

  # A malformed schema file fails loudly (and the catalogue check in features)
  def check_schema!
    @schema.fetch("record_types").each do |type, spec|
      raise "#{key} simulator: #{type} has an unknown id_format" unless ID_FORMATS.include?(spec["id_format"])

      spec.fetch("fields").each do |name, rule|
        raise "#{key} simulator: #{type}.#{name} has an unknown type" unless TYPES.include?(rule["type"])
      end
    end
  end
end
