class PortfolioInvestmentPolicy < FundBasePolicy
  class Scope < FundBasePolicy::Scope
    def resolve
      if user.curr_role == "investor"
        # Same feeder->master bridge as AggregatePortfolioInvestmentPolicy --
        # see app/packs/funds/portfolios/policies/feeder_master_fund_access.rb.
        # Plain investors only hold an AccessRight on the feeder fund, but
        # PortfolioInvestment rows usually belong to the master fund.
        scope.joins(:fund)
             .where(fund_id: FeederMasterFundAccess.eligible_ids_for_investor(user))
             .where("funds.features & ? > 0", Fund.features.maps[:show_portfolios])
             # Funds on an Allocated LP portfolio view show only the holdings allocated to this LP's folio
             # (H2, X17 — openspec/changes/lp-folio-portfolio-dashboard/business-rules.md)
             .then { |relation| LpPortfolioVisibility.for_user(user).restrict(relation) }
      else
        super
      end
    end
  end

  def index?
    true
  end

  def show?
    (user.enable_funds && permissioned_employee?) ||
      (record.fund.features.show_portfolios? &&
        (
          # Direct case: investor has an AccessRight on this exact fund.
          FundPolicy.new(user, record.fund).permissioned_investor? ||
          # Bridge case: this is a master fund and the investor has an
          # AccessRight on one of its feeder funds instead.
          (user.curr_role == "investor" && FeederMasterFundAccess.accessible_to_investor?(user, record.fund))
        ) &&
        # X17 — a holding outside the LP's folio allocation is refused on a direct request too
        (user.curr_role != "investor" || LpPortfolioVisibility.for_user(user).pi_visible?(record)))
  end

  def create?
    recorder? && !loan_entry?
  end

  # Not the loan rule: the form opens and explains why a loan's sale is made on the loan instead (X20)
  def new?
    recorder?
  end

  def base_amount_form?
    true
  end

  # Same rule as create? — this probes matching_sells for an arbitrary fund_id/
  # portfolio_company_id/investment_instrument_id supplied by the client, so it
  # must be gated exactly like the create it's a pre-save check for, not left open.
  # Not the loan rule: the form then says why the sale is refused, instead of this check failing quietly.
  def check_duplicate_sell?
    recorder?
  end

  # A purchase or sale of a loan's holding, typed or made by editing another: only Record draw and Record receipt on the
  # loan may make one (X20). A proforma entry is a what-if, counted in no holding, so it is allowed
  def loan_entry?
    record.is_a?(PortfolioInvestment) && !record.proforma && LoanMadeRows.loan_for(record).present?
  end

  # A purchase made by a loan draw, or a sale made by a loan receipt, can be viewed only: changing it here would leave the
  # loan saying one amount is owed and the holding another (X20 — openspec/changes/debt-fund-management/business-rules.md)
  def loan_row? = LoanMadeRows.made?(record)

  # No updates to investments as the current algorith for attribution cannot handle updates
  # So delete and create if you want to update
  def update?
    permissioned_employee?(:update) && !loan_row?
  end

  def edit?
    update?
  end

  def destroy?
    # Buys cant be deleted easily as they may have been used up in sells
    # If they have portfolio_attributions associated with the buy, then cant delete it
    if record.buy? && record.buys_portfolio_attributions.any?
      false
    else
      permissioned_employee?(:destroy) && !loan_row?
    end
  end

  def conversion?
    record.buy? && record.net_quantity.positive? && !loan_row?
  end

  private

  # Only employees with update permission on the fund can create investments
  def recorder?
    user.enable_funds && permissioned_employee?(:update)
  end
end
