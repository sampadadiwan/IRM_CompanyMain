# frozen_string_literal: true

# ① Who may see and change a fund's payout file format. Every rule delegates to the fund's own policy
# (FundPolicy#update?). The second-approver confirmation (② D3) was removed by user decision 2026-12-09.
# openspec/changes/distribution-payout-files/design.md (card ② "Role → access")
# Worked examples X31, X32 — openspec/changes/distribution-payout-files/business-rules.md
class PayoutFileFormatPolicy < FundBasePolicy
  # Only formats of funds the user may see (FundBasePolicy's fund scope), so another firm's format is never loaded (X31)
  class Scope < FundBasePolicy::Scope
    def resolve
      scope.where(fund_id: Pundit.policy_scope!(user, Fund).select(:id))
    end
  end

  # X32 — the page and its file are for users who may change the fund; a view-only user is refused
  def edit?
    update?
  end

  def show?
    edit?
  end

  # US servers only (PayoutFileFormat.site_enabled?); then whoever may change the fund
  def update?
    PayoutFileFormat.site_enabled? && fund_policy.update?
  end

  private

  def fund_policy
    @fund_policy ||= FundPolicy.new(user, record.fund)
  end
end
