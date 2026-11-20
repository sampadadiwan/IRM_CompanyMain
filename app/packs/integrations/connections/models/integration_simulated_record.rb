# One record of a simulated connection's fake vendor product (a Slack channel or message now;
# Salesforce accounts later). Written by mock APIs and the console, always through the connector's
# record rules (IntegrationSimulatorSchema). openspec/changes/integration-simulated-systems, card ⑥.
# Worked examples H1, H5, E5–E7, E13.
class IntegrationSimulatedRecord < ApplicationRecord
  ORIGINS = %w[seed mock console].freeze

  belongs_to :entity
  belongs_to :integration_connection
  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :updated_by, class_name: "User", optional: true

  attr_readonly :entity_id, :integration_connection_id, :record_type, :external_id

  validates :record_type, presence: true, length: { maximum: 60 }
  validates :external_id, presence: true, length: { maximum: 64 }
  validates :origin, inclusion: { in: ORIGINS }
  validate :fields_within_size

  scope :live, -> { where(deleted_at: nil) }
  scope :of_type, ->(type) { where(record_type: type.to_s) }

  # Writes one record after checking the connector's rules and the system's limits (E1–E5)
  def self.write!(connection, type, attrs, origin:, user: nil, external_id: nil)
    schema = IntegrationSimulatorSchema.for(connection.provider)
    fields = schema.validate!(type, attrs)
    raise IntegrationSimulatorSchema::Invalid, "This simulated system is full (5,000 records). Reset it or delete records." if live.where(integration_connection_id: connection.id).count >= IntegrationSimulatorSchema::MAX_RECORDS # E5

    create!(entity_id: connection.entity_id, integration_connection: connection, record_type: type.to_s,
            external_id: external_id || schema.new_external_id(type), fields:, origin:, created_by: user, updated_by: user)
  end

  # H1 — starting data for a new simulated system
  def self.seed!(connection)
    schema = IntegrationSimulatorSchema.for(connection.provider)
    schema.seed_records.each do |row|
      write!(connection, row["record_type"], row["fields"], origin: "seed", external_id: row["external_id"])
    end
  end

  # H5 — delete this simulated system's records and log, reload starting data, clear any fault
  def self.reset!(connection)
    transaction do
      where(integration_connection_id: connection.id).delete_all
      IntegrationSimulatedApiCall.where(integration_connection_id: connection.id).delete_all
      seed!(connection)
      connection.update!(settings: connection.settings_hash.except("simulator_fault"))
    end
  end

  private

  def fields_within_size
    return if fields.to_json.bytesize <= IntegrationSimulatorSchema::MAX_FIELDS_BYTES

    errors.add(:fields, "are larger than 16 KB")
  end
end
