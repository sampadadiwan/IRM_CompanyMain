# A CapHive record matched to its twin in another system, per connection, with the fingerprint of
# what was last exchanged and who created the twin. Behaviour arrives with phase 2.
# openspec/changes/integration-connections — design card ⑦.
class IntegrationRecordLink < ApplicationRecord
  ORIGINS = %w[caphive external].freeze

  belongs_to :entity
  belongs_to :integration_connection
  belongs_to :local, polymorphic: true

  attr_readonly :entity_id, :integration_connection_id

  validates :origin, inclusion: { in: ORIGINS }
  validates :external_type, presence: true, length: { maximum: 60 }
  validates :external_id, presence: true, length: { maximum: 255 }
end
