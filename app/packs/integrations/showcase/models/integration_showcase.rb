# A firm's prepared showcase: the ids of the demo records the seed created (openspec/changes/
# integration-showcase, card ①). One per entity. Worked examples H1, E1.
class IntegrationShowcase < ApplicationRecord
  STATUSES = %w[preparing ready failed].freeze

  belongs_to :entity
  belongs_to :prepared_by, class_name: "User", optional: true

  attr_readonly :entity_id
  validates :status, inclusion: { in: STATUSES }

  def ready? = status == "ready"
  def fund = Fund.find_by(id: data["fund_id"], entity_id:)
  def slack_connection = IntegrationConnection.find_by(id: data["slack_connection_id"], entity_id:)
  def salesforce_connection = IntegrationConnection.find_by(id: data["salesforce_connection_id"], entity_id:)
  def xero_connection = IntegrationConnection.find_by(id: data["xero_connection_id"], entity_id:)
  def investor_ids = Array(data["investor_ids"])
end
