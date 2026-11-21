# A CapHive record matched to its twin in another system, per connection, with the fingerprint of
# what was last exchanged and who created the twin. Every lookup is scoped by connection, so a
# match never crosses firms (E21). openspec/changes/integration-connections — card ⑦, D10.
class IntegrationRecordLink < ApplicationRecord
  ORIGINS = %w[caphive external].freeze

  # X10 — the external id (or the local record) is already matched to something else
  class Conflict < StandardError; end

  belongs_to :entity
  belongs_to :integration_connection
  belongs_to :local, polymorphic: true

  attr_readonly :entity_id, :integration_connection_id

  validates :origin, inclusion: { in: ORIGINS }
  validates :external_type, presence: true, length: { maximum: 60 }
  validates :external_id, presence: true, length: { maximum: 255 }

  def self.find_for_local(connection, record, external_type)
    find_by(integration_connection_id: connection.id, local_type: record.class.base_class.name, local_id: record.id,
            external_type: external_type.to_s)
  end

  def self.find_for_external(connection, external_type, external_id)
    find_by(integration_connection_id: connection.id, external_type: external_type.to_s, external_id: external_id.to_s)
  end

  def self.link!(connection, record, external_type:, external_id:, origin:, fingerprint: nil)
    create!(entity_id: connection.entity_id, integration_connection: connection, local: record,
            external_type: external_type.to_s, external_id: external_id.to_s, origin: origin.to_s,
            fingerprint:, last_synced_at: Time.current)
  rescue ActiveRecord::RecordNotUnique
    raise Conflict, "#{external_id.to_s.truncate(60)} is already matched to another record"
  end

  # SHA-256 of canonical JSON (sorted keys), so the same data always gives the same fingerprint
  def self.fingerprint(hash)
    Digest::SHA256.hexdigest(canonical(hash).to_json)
  end

  def self.canonical(value)
    case value
    when Hash then value.to_h { |k, v| [k.to_s, canonical(v)] }.sort.to_h
    when Array then value.map { |v| canonical(v) }
    else value
    end
  end

  # E17 — unchanged data is skipped
  def changed?(fingerprint) = self.fingerprint != fingerprint

  # E18 — CapHive created the twin; never read it back as new
  def ours? = origin == "caphive"

  def touch_sync!(fingerprint)
    update!(fingerprint:, last_synced_at: Time.current)
  end
end
