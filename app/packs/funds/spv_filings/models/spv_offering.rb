# The securities offering of one US SPV: the facts Form D is compared with, and the first sale proposal and decision.
# funds.first_sale_date holds only the confirmed date. Exemptions stay in SpvSetting.
# Worked examples H1, H2, H12, E2, E27 — openspec/changes/us-spv-filings/business-rules.md
class SpvOffering < ApplicationRecord
  audited

  belongs_to :entity
  belongs_to :fund
  belongs_to :first_sale_confirmed_by, class_name: "User", optional: true
  belongs_to :proposed_document, class_name: "Document", optional: true
  belongs_to :first_sale_document, class_name: "Document", optional: true
  attr_readonly :entity_id, :fund_id

  monetize :offering_amount_cents, allow_nil: true, with_currency: ->(i) { i.fund.currency }

  normalizes :cik, with: ->(v) { v.strip.presence }

  validates :cik, format: { with: /\A\d{1,10}\z/, message: "must be 1 to 10 digits" }, allow_nil: true
  validates :offering_amount_cents, numericality: { greater_than: 0 }, allow_nil: true
  validates :first_sale_reason, length: { maximum: 500 }
  validate { validate_parent_in_own_firm(:fund) }

  # The fund's offering, not saved until there is something to keep
  def self.for(fund)
    find_or_initialize_by(fund_id: fund.id) { |offering| offering.entity_id = fund.entity_id }
  end

  # A signature waiting for a person's decision, with no confirmed date yet
  def awaiting_confirmation?
    fund.first_sale_date.nil? && proposed_first_sale_date.present?
  end

  # E2 — a signature older than the confirmed date
  def earlier_signature?
    fund.first_sale_date.present? && proposed_first_sale_date.present?
  end

  def rejected_ids
    Array(rejected_document_ids)
  end

  # The day the clock starts: confirmed, else proposed
  def clock_date
    fund.first_sale_date || proposed_first_sale_date
  end
end
