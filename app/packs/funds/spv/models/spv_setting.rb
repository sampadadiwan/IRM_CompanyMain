# The facts of one SPV fund (D1). Copied from the template when the SPV is made: editing the template later
# changes nothing here (E2).
class SpvSetting < ApplicationRecord
  include SpvTerms
  include SpvDeclarationRules # its declaration wording, checkboxes, validity and reuse

  audited

  belongs_to :entity
  belongs_to :fund
  belongs_to :spv_template, optional: true
  attr_readonly :entity_id, :fund_id

  # Security item 21: the tax id is encrypted at rest and only ever shown masked
  encrypts :ein

  validates :target_company, length: { maximum: 100 }
  validates :ein, length: { maximum: 20 }
  validate { validate_parent_in_own_firm(:fund) }
  validate :cap_fits_investors, on: :update, if: :will_save_change_to_max_investors?

  # H4 — the last four digits only, e.g. "•••••4471"
  def masked_ein
    digits = ein.to_s.gsub(/\D/, "")
    return nil if digits.empty?

    "•••••#{digits.last(4)}"
  end

  private

  # X30 — a cap below the investors already in would be broken from the start
  def cap_fits_investors
    return if max_investors.nil?

    count = fund.capital_commitments.distinct.count(:investor_id)
    errors.add(:max_investors, "can't be below the #{count} investors already in this SPV") if max_investors < count
  end
end
