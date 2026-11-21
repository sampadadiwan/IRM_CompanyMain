# One CapHive field → one field in the other system, for one connection and direction (integration-field-mapping
# D1). The connection's object, external-id field, won rule and match keys live in its settings["field_mapping"].
# `effective` is what the connector uses: the saved mapping, or the catalogue's defaults, which reproduce the
# fields sent and read before this change (D3, worked examples H1, E1).
class IntegrationFieldMapping < ApplicationRecord
  DIRECTIONS = %w[outbound inbound].freeze
  NAME = /\A[A-Za-z][A-Za-z0-9_]{0,79}\z/ # D5 — a Salesforce API name
  INBOUND_NAME = /\A[A-Za-z][A-Za-z0-9_]{0,79}(\.[A-Za-z][A-Za-z0-9_]{0,79})?\z/ # one relationship level (Owner.Name)

  Row = Data.define(:key, :external_field, :transform, :fixed_value)
  Effective = Data.define(:object, :external_id_field, :rows, :won_field, :won_value, :match_keys, :saved) do
    def field_for(key) = rows.find { |r| r.key == key }&.external_field
  end

  belongs_to :entity
  belongs_to :integration_connection

  attr_readonly :entity_id, :integration_connection_id

  validates :direction, inclusion: { in: DIRECTIONS }
  validates :caphive_field, presence: true, length: { maximum: 40 }
  validates :external_field, length: { maximum: 80 }
  validates :fixed_value, length: { maximum: 255 }
  validate :known_field

  # @return [Effective]
  def self.effective(connection, direction)
    direction = direction.to_s
    settings = connection.settings_hash.fetch("field_mapping", {})
    saved = where(integration_connection_id: connection.id, direction:).order(:position, :id).to_a
    rows = if saved.any?
             saved.select { |m| m.external_field.present? }
                  .map { |m| Row.new(m.caphive_field, m.external_field, m.transform.presence || default_transform(direction, m.caphive_field), m.fixed_value) }
           else
             IntegrationFieldCatalogue.fields(direction).select(&:default).map do |f|
               Row.new(f.key, f.default, IntegrationFieldCatalogue::TRANSFORMS.fetch(f.kind), nil)
             end
           end
    if direction == "outbound"
      Effective.new(object: settings["outbound_object"].presence || IntegrationFieldCatalogue::OUTBOUND_OBJECT,
                    external_id_field: settings["external_id_field"].presence || IntegrationFieldCatalogue::OUTBOUND_EXTERNAL_ID,
                    rows:, won_field: nil, won_value: nil, match_keys: match_keys(settings), saved: saved.any?)
    else
      Effective.new(object: settings["inbound_object"].presence || IntegrationFieldCatalogue::INBOUND_OBJECT, external_id_field: nil,
                    rows:, won_field: settings["won_field"].presence || IntegrationFieldCatalogue::WON_FIELD,
                    won_value: settings["won_value"].presence || IntegrationFieldCatalogue::WON_VALUE,
                    match_keys: match_keys(settings), saved: saved.any?)
    end
  end

  # D6 — the order investors are paired with Accounts; exact name when none are saved
  def self.match_keys(settings)
    keys = Array(settings["match_keys"]).select { |k| k.is_a?(Hash) && k["key"].present? }
    keys.presence || [{ "key" => "name" }]
  end

  def self.default_transform(direction, key)
    field = IntegrationFieldCatalogue.field(direction, key)
    field ? IntegrationFieldCatalogue::TRANSFORMS.fetch(field.kind) : "text"
  end

  # A CapHive value as the mapping writes it (D2)
  def self.write(row, value)
    case row.transform
    when "fixed" then row.fixed_value.to_s
    when "major" then value.nil? ? nil : value.to_d.round(2).to_f
    when "date" then value.respond_to?(:iso8601) ? value.to_date.iso8601 : value
    else value&.to_s
    end
  end

  private

  def known_field
    errors.add(:caphive_field, "isn't a CapHive field") unless IntegrationFieldCatalogue.field(direction, caphive_field)
    pattern = direction == "inbound" ? INBOUND_NAME : NAME
    errors.add(:external_field, "isn't a Salesforce field name") if external_field.present? && !external_field.match?(pattern)
  end
end
