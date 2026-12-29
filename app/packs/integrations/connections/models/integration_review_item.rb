# A record pulled from another system, waiting for a person (salesforce-connector card ⑦, D4): a won
# opportunity, for now. Nothing is created in CapHive until an admin accepts it.
# pending → accepted | dismissed; a dismissed item returns when its amount or stage changes; an
# accepted one is only flagged when its source changes. Worked examples H5, E11–E14.
class IntegrationReviewItem < ApplicationRecord
  # ignored: a Granola meeting with nobody the firm knows, kept so it isn't read again (granola-notes-sync D2)
  STATUSES = %w[pending accepted dismissed ignored].freeze
  MAX_FIELDS_BYTES = 4.kilobytes
  RETURN_ON = %w[amount stage].freeze

  belongs_to :entity
  belongs_to :integration_connection
  belongs_to :record, polymorphic: true, optional: true
  belongs_to :reviewed_by, class_name: "User", optional: true

  attr_readonly :entity_id, :integration_connection_id, :external_type, :external_id

  validates :status, inclusion: { in: STATUSES }
  validates :external_type, presence: true, length: { maximum: 40 }
  validates :external_id, presence: true, length: { maximum: 64 }
  validate :fields_within_size

  scope :newest_first, -> { order(id: :desc) }
  scope :with_status, ->(status) { where(status:) }

  # @return :new, :returned (dismissed, came back), :flagged (accepted, changed), :changed or :unchanged
  def self.upsert_from!(connection, type, external_id, fields)
    fingerprint = IntegrationRecordLink.fingerprint(fields)
    item = find_by(integration_connection_id: connection.id, external_type: type, external_id: external_id.to_s)
    unless item
      create!(entity_id: connection.entity_id, integration_connection: connection, external_type: type, external_id: external_id.to_s,
              fields:, fingerprint:)
      return :new # H5
    end
    return :unchanged if item.fingerprint == fingerprint # E11, E12

    item.refresh!(fields, fingerprint)
  rescue ActiveRecord::RecordNotUnique
    :unchanged # a parallel pass created it
  end

  def refresh!(new_fields, new_fingerprint)
    returns = status == "dismissed" && RETURN_ON.any? { |key| fields[key].to_s != new_fields[key].to_s }
    outcome = if status == "accepted" then :flagged # E14
              elsif returns then :returned # E13
              else :changed
              end
    attrs = { fields: new_fields, fingerprint: new_fingerprint }
    attrs[:changed_since_accept] = true if outcome == :flagged
    attrs.merge!(status: "pending", reviewed_by: nil, reviewed_at: nil) if outcome == :returned
    update!(attrs)
    outcome
  end

  def pending? = status == "pending"

  def accept!(user, record)
    update!(status: "accepted", record:, reviewed_by: user, reviewed_at: Time.current, changed_since_accept: false)
  end

  def dismiss!(user)
    update!(status: "dismissed", reviewed_by: user, reviewed_at: Time.current)
  end

  private

  def fields_within_size
    errors.add(:fields, "are larger than 4 KB") if fields.to_json.bytesize > MAX_FIELDS_BYTES
  end
end
