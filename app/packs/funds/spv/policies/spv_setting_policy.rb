# Editing the EIN, exemptions and investor cap of an SPV that exists: company admins of its own firm who may edit the fund.
# Worked examples H14, X29 — openspec/changes/us-spv-vehicle-and-conversion/business-rules.md
class SpvSettingPolicy < ApplicationPolicy
  include SpvFeature

  def update?
    spv_feature? && user.has_cached_role?(:company_admin) && belongs_to_entity?(user, record) &&
      FundPolicy.new(user, record.fund).update?
  end

  def edit?
    update?
  end
end
