# A firm's prepared showcase: the ids of the demo records the seed created (openspec/changes/
# integration-showcase, card ①). One per entity. Worked examples H1, E1.
class IntegrationShowcase < ApplicationRecord
  STATUSES = %w[preparing ready failed].freeze

  belongs_to :entity
  belongs_to :prepared_by, class_name: "User", optional: true

  attr_readonly :entity_id
  validates :status, inclusion: { in: STATUSES }

  def ready? = status == "ready"

  # Prepared with every milestone's parts; a firm prepared before M2/M3 is ready but not complete,
  # and Prepare (shown again) adds what's missing (E1)
  CRM_KEYS = %w[hubspot dynamics].freeze # crm-connectors-hubspot-dynamics ⑦
  # accounting-connectors ⑥ — a Showcase Portco per accounting system, each with its simulated books
  BOOKS_KEYS = %w[quickbooks zoho_books tally].freeze

  # Every stage of Prepare has run (ledger_seeded is false in production, where the fund team turns the ledger on)
  def complete?
    ready? && (%w[salesforce_connection_id xero_connection_id webhook_connection_id] + (CRM_KEYS + BOOKS_KEYS).map { |k| "#{k}_connection_id" })
      .all? { |key| data[key].present? } && data.key?("ledger_seeded")
  end

  def crm_connection(key) = IntegrationConnection.find_by(id: data["#{key}_connection_id"], entity_id:)
  def books_connection(key) = IntegrationConnection.find_by(id: data["#{key}_connection_id"], entity_id:)
  def fund = Fund.find_by(id: data["fund_id"], entity_id:)
  def slack_connection = IntegrationConnection.find_by(id: data["slack_connection_id"], entity_id:)
  def salesforce_connection = IntegrationConnection.find_by(id: data["salesforce_connection_id"], entity_id:)
  def xero_connection = IntegrationConnection.find_by(id: data["xero_connection_id"], entity_id:)
  def webhook_connection = IntegrationConnection.find_by(id: data["webhook_connection_id"], entity_id:)
  def investor_ids = Array(data["investor_ids"])
end
