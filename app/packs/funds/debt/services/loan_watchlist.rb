# ⑤ The loans that need watching: on Watch, in default or restructured, with a status suggested, or with a covenant in
# breach that nobody waived. The same rule as LoanCreditFigures#watchlist, which counts them for the tab. Worst first. Three queries however many loans (decisions, covenant results, holdings).
# Worked examples H48, H54, H55 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanWatchlist
  # decision: the open one about its status; breaches: names of covenants; value_cents: of the holding, in the fund's currency
  Row = Struct.new(:loan, :decision, :breaches, :value_cents, keyword_init: true) do
    # What the badge says: a late loan still performing reads Overdue
    def state = loan.credit_status == "performing" && loan.overdue_cents.positive? ? "overdue" : loan.credit_status
  end
  ORDER = %w[default overdue watch restructured performing].freeze

  def initialize(loans, on: Time.zone.today)
    @loans = loans.to_a
    @on = on
  end

  def rows
    @rows ||= listed.map { |loan| Row.new(loan:, decision: decisions[loan.id], breaches: breaches.fetch(loan.id, []), value_cents: values[loan.aggregate_portfolio_investment_id].to_d) }
                    .sort_by { |row| [ORDER.index(row.state), row.loan.oldest_unpaid_on || Date.new(9999, 1, 1), row.loan.borrower_name.downcase, row.loan.id] }
  end

  private

  def listed = @loans.select { |loan| loan.credit_status != "performing" || decisions[loan.id]&.suggested? || breaches.key?(loan.id) }

  # A default first when both are open
  def decisions
    @decisions ||= LoanCreditDecision.open.where(loan_id: @loans.map(&:id), kind: LoanCreditSuggester::KINDS).order(:id).to_a
                                     .sort_by { |d| d.kind == "default" ? 1 : 0 }.index_by(&:loan_id)
  end

  def breaches
    @breaches ||= LoanCovenantTest.breached(@on).where(loan_covenants: { loan_id: @loans.map(&:id) }).order(:id)
                                  .pluck("loan_covenants.loan_id", "loan_covenants.name").group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
  end

  def values = @values ||= AggregatePortfolioInvestment.where(id: listed.map(&:aggregate_portfolio_investment_id)).pluck(:id, :fmv_cents).to_h
end
