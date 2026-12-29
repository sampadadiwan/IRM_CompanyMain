# One limit warning already sent for a US SPV (us-spv-investor-onboarding, design card ⑦). The unique index
# (fund_id, kind, level) is what makes each alert go out once, even if two nightly runs overlap (H13).
class SpvLimitAlert < ApplicationRecord
  belongs_to :entity
  belongs_to :fund

  # Claims the alert: true for the one caller that inserted it
  def self.claim(fund, kind, level)
    create!(entity_id: fund.entity_id, fund_id: fund.id, kind:, level:)
    true
  rescue ActiveRecord::RecordNotUnique
    false
  end
end
