# The defaults a firm chooses once and every new SPV starts with (design ①). Never deleted, only archived.
class SpvTemplate < ApplicationRecord
  include SpvTerms
  include SpvDeclarationRules # its declaration wording, checkboxes, validity and reuse

  audited

  belongs_to :entity
  # The fund whose investor document templates are copied into a new SPV; none is allowed (E3)
  belongs_to :source_fund, class_name: "Fund", optional: true
  attr_readonly :entity_id

  normalizes :name, with: ->(name) { name.strip.squeeze(" ") }
  normalizes :folio_id_prefix, with: ->(v) { v.strip.presence }
  normalizes :market, with: ->(v) { v.presence }

  validates :name, presence: true, length: { maximum: 100 }, uniqueness: { scope: :entity_id }
  validates :market, inclusion: { in: SpvFund::MARKETS }, allow_nil: true
  validates :folio_id_prefix, length: { maximum: 10 }
  validates :management_fee, :setup_fee, :carry, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 }
  # X4 — the source fund is one of this firm's own: its documents are copied into the SPV
  validate { validate_parent_in_own_firm(:source_fund) }
  validate :source_fund_exists

  scope :active, -> { where(archived: false) }

  def to_s
    name
  end

  private

  # A source fund id that matches no fund would pass the firm check above, so it is refused here
  def source_fund_exists
    errors.add(:source_fund, "does not exist") if source_fund_id.present? && source_fund.nil?
  end
end
