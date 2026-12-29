# The SPVs list and "New SPV" (design ⑦). Headless (authorize :spv): there is no SPV record beside the fund.
# Worked examples X6, X8, X9 — openspec/changes/us-spv-vehicle-and-conversion/design.md#worked-examples
class SpvPolicy < ApplicationPolicy
  include SpvFeature

  # Firm staff of an SPV firm; which funds they see is the fund policy scope's answer
  def index?
    spv_feature? && user.enable_funds && (user.has_cached_role?(:company_admin) || user.has_cached_role?(:employee))
  end

  # Creating an SPV is creating a fund, and is kept to company admins (X9)
  def create?
    index? && user.has_cached_role?(:company_admin) && FundPolicy.new(user, Fund.new(entity_id: user.entity_id)).create?
  end
end
