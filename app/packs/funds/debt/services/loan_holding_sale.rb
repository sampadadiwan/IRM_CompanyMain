# ③ ⑤ Takes part of a loan out of the fund's holding, as a sale through the existing PortfolioInvestmentCreate, so cost,
# gain, returns and the ledger behave as for any sale. Principal received is sold for what came in; principal written
# off (and, when restructuring is built, forgiven) is sold for nothing, so its cost becomes a final loss.
# The caller holds the loan's lock. The sale's gain is right only after commit: never read it inside the transaction.
# Worked examples H22, H57 — openspec/changes/debt-fund-management/business-rules.md
class LoanHoldingSale
  Result = Struct.new(:sale, :errors, keyword_init: true) do
    def ok? = errors.empty?
  end

  # The purchases that still have units, oldest first
  def self.lots(loan) = loan.fund.portfolio_investments.allocatable_buys(loan.portfolio_company_id, loan.investment_instrument_id)

  def self.held(loan) = lots(loan).sum(:net_quantity).to_d

  # The same share of the units as of the principal. The last principal takes every unit left, so rounding never leaves a crumb
  def self.units_for(held, principal_cents, owed_cents)
    principal_cents >= owed_cents ? held : (held * principal_cents / owed_cents).round(8)
  end

  # owed_cents — principal owed before this; ref_id tells two equal sales on one day apart
  def self.call(loan, on:, principal_cents:, owed_cents:, proceeds_cents:, ref_id:, notes:)
    sale = PortfolioInvestment.new(
      entity_id: loan.entity_id, fund_id: loan.fund_id, portfolio_company_id: loan.portfolio_company_id, portfolio_company_name: loan.borrower_name,
      investment_instrument_id: loan.investment_instrument_id, investment_date: on, quantity: -units_for(held(loan), principal_cents, owed_cents),
      ex_expenses_base_amount_cents: proceeds_cents.round, ref_id:, notes:
    )
    # Units come off at once, not in a background job: the next sale must see what is left
    sale.created_by_import = true
    result = PortfolioInvestmentCreate.call(portfolio_investment: sale)
    return Result.new(sale:, errors: []) if result.success?

    Result.new(errors: Array(result[:errors]).presence || sale.errors.full_messages.presence || ["The holding sale could not be saved"])
  end
end
