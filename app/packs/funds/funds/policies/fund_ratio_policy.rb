class FundRatioPolicy < FundBasePolicy
  class Scope < FundBasePolicy::Scope
    def resolve
      if user.curr_role == "investor"
        rel = super.joins(:fund).where("funds.features & ? > 0", Fund.features.maps[:show_fund_ratios])
        # Scenario Studio ratios are internal what-ifs: never shown to investors (FundScenarioPolicy).
        # Written as IS NULL OR <> because a plain != drops every row whose context is NULL.
        rel = rel.where("fund_ratios.computation_context_type IS NULL OR fund_ratios.computation_context_type <> ?", "FundScenario")
        # X37: loan ratios are for the fund's own team
        rel = DebtRatioDefinitions.without_loan_ratios(rel)
        # B4-1: fund-level rows (no folio), plus the rows of folios this user can see. The fund's
        # access right alone used to return every investor's per-folio ratios (IRR, MOIC).
        # Worked example B4-1 — openspec/changes/fix-tenant-isolation-batch2/report.md#verification
        rel.where(capital_commitment_id: nil)
           .or(rel.where(capital_commitment_id: Pundit.policy_scope!(user, CapitalCommitment).select(:id)))
      elsif FundRatioPolicy.loan_outsider?(user)
        DebtRatioDefinitions.without_loan_ratios(super)
      else
        super
      end
    end
  end

  # Loans are hidden from investors, advisors acting inside the firm, and relationship managers; so are their ratios.
  # Worked example X37 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
  def self.loan_outsider?(user) = LoanPolicy.outsider?(user) || user.has_cached_role?(:rm)

  def index?
    user.enable_funds
  end

  # bulk_actions? is FundBasePolicy's (H6): staff only. The job still re-checks each row.

  def show?
    # X37: refused whatever else the user may see of the fund
    return false if DebtRatioDefinitions.loan_ratio?(record) && FundRatioPolicy.loan_outsider?(user)

    permissioned_employee? ||
      # fund_id is nil for cross-fund/cross-portfolio rows — skip investor check.
      (record.fund.present? && record.computation_context_type != "FundScenario" &&
       record.fund.features.show_fund_ratios? && FundPolicy.new(user, record.fund).permissioned_investor? &&
       # B4-1: a folio's ratio also needs that folio (commitment) to be visible to this user.
       (record.capital_commitment_id.nil? || CapitalCommitmentPolicy.new(user, record.capital_commitment).show?))
  end

  def create?
    false
  end

  def new?
    create?
  end

  def update?
    (record.fund.present? && FundPolicy.new(user, record.fund).create? && record.import_upload_id.present?) || support?
  end

  def edit?
    update?
  end

  def destroy?
    record.fund.present? && FundPolicy.new(user, record.fund).create?
  end
end
