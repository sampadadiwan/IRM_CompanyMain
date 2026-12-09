# frozen_string_literal: true

# ① ② Who may see, change and confirm a fund's payout file format. Every rule delegates to the fund's own policy
# (FundPolicy#update?); confirming adds the Approver role and the second-person rule (D3, Security item 18).
# openspec/changes/distribution-payout-files/design.md (card ② "Role → access")
# Worked examples H7, H9, E19, E20, X17, X18, X19, X31, X32 — openspec/changes/distribution-payout-files/business-rules.md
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

  # H7 — an Approver who may change the fund confirms an awaiting change made by someone else.
  # H9, E20 — the maker may confirm only when no other active Approver may change the fund (recorded as only approver).
  # X17, E19 — otherwise the maker is refused; X18 — no Approver role, refused; X19 — nothing awaiting, refused.
  def confirm?
    return false unless PayoutFileFormat.site_enabled? && record.persisted? && record.awaiting? && approver?

    !maker? || !other_approver?
  end

  # H9 — the confirmation is the maker's own, because nobody else can confirm it
  def only_approver_confirm?
    confirm? && maker?
  end

  # E19 — why the Confirm Format button is greyed out, for its tooltip (nil when it is enabled)
  def confirm_refusal_reason
    return nil if confirm?
    return "Nothing to confirm — this format is active." unless record.awaiting?
    return "Only an approver who can edit this fund can confirm the format." unless approver?

    "You changed this format. Another approver must confirm it."
  end

  private

  def fund_policy
    @fund_policy ||= FundPolicy.new(user, record.fund)
  end

  def approver?
    fund_policy.update? && user.has_cached_role?(:approver)
  end

  def maker?
    record.changed_by_id.present? && record.changed_by_id == user.id
  end

  # E20 — another active Approver of the fund's firm who may change the fund (memoised)
  def other_approver?
    return @other_approver if defined?(@other_approver)

    @other_approver = PayoutApprovers.for(record.fund, except_id: user.id).any?
  end
end
