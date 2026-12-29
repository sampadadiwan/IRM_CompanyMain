# ⑪ Ledger warnings on a statement period (business-rules.md section 7): what the fixed recipes can't get right on
# their own, said where the figures are checked. Warnings never block Lock; the ones in REASON_KEYS make Lock ask for a
# reason (as a cash difference does — Q3 of docs/modules/accounting/fund_ledger_event_mapping.md).
#   fl_unexplained_deductions  E84 — distribution deductions no Expense fee or split explains: in Fee payable as a lump
#   fl_negative_deductions     E83 — payments whose deductions are negative: Fee payable goes down, not up
#   fl_split_misfit            E82 — split amounts larger than what is left of their line (capped)
#   fl_portfolio_income        E85 — portfolio income received, which no recipe reads (informational)
#   fl_unvalued_holdings       E91 — holdings with no valuation by the period end, carried at cost (informational)
# Queries: two grouped sums on the period's payments, one on portfolio cashflows, the splitter's (only with splits), and
# one valuation lookup per holding the fund has bought by the period end (only with an FV adjustment system account).
# Worked examples E82–E85, H34 — openspec/changes/fund-ledger-derived/business-rules.md#7-splits-and-event-checks--phase-6
class FundLedgerWarnings
  REASON_KEYS = %w[cash fl_unexplained_deductions fl_negative_deductions fl_split_misfit].freeze
  # Amounts under 1.00 are rounding, as for the checks
  TOLERANCE_CENTS = 100
  # A payment's "other deductions": what the Distributions recipe puts in Fee payable
  REST_SQL = "capital_distribution_payments.gross_payable_cents - capital_distribution_payments.net_payable_cents - " \
             "capital_distribution_payments.tax_with_fees_cents - capital_distribution_payments.reinvestment_with_fees_cents".freeze

  def initialize(context, start_date:, end_date:)
    @context = context
    @fund = context.fund
    # Nothing before go-live counts in the ledger
    @from = [start_date, context.go_live_date].max
    @to = end_date
  end

  def checks
    splitter = FundLedgerSplitter.new(@context, from: @from, to: @to)
    [deductions_checks(splitter), misfit_check(splitter), portfolio_income_check, unvalued_holdings_check].flatten.compact
  end

  private

  def money(cents) = FundLedgerFormat.money(cents, @fund.currency)

  def fee_payable_name
    id = @context.system_account_id("fee_payable")
    (id && FinancialStatementAccount.where(id:).pick(:name)) || "Fee payable"
  end

  def payments
    CapitalDistributionPayment.joins(:capital_distribution)
                              .where(fund_id: @fund.id, completed: true, payment_date: @from..@to, capital_distributions: { deleted_at: nil })
  end

  # E84 / E83
  def deductions_checks(splitter)
    rest, expense = payments.pick(Arel.sql("COALESCE(SUM(#{REST_SQL}), 0)"), Arel.sql("COALESCE(SUM(capital_distribution_payments.expense_with_fees_cents), 0)"))
    # Amount and choice splits on the deductions explain their part too (fee splits are already inside the Expense fees)
    split = splitter.carves.select { |c| c.split.part == "distribution_deductions" && c.split.basis != "fee" }.sum(0.to_d) { |c| -c.parent_delta }
    unexplained = rest.to_d - expense.to_d - split
    negative = payments.where(Arel.sql("#{REST_SQL} <= -#{TOLERANCE_CENTS}")).count
    [
      if unexplained.abs >= TOLERANCE_CENTS
        FinancialStatementCalculator.warning("fl_unexplained_deductions",
                                             "#{money(unexplained)} deducted from distributions in this period isn't explained by an Expense fee " \
                                             "or a split, so it sits in #{fee_payable_name} as one amount. Set the deduction up as a fee on the " \
                                             "distribution, or add a split under #{FundLedgerTerms.t(:posting_rules)} on the Ledger tab.")
      end,
      if negative.positive?
        FinancialStatementCalculator.warning("fl_negative_deductions",
                                             "#{negative} distribution #{'payment'.pluralize(negative)} paid more than gross after tax: the " \
                                             "deduction is negative, so #{fee_payable_name} goes down instead of up. Check the sign of the " \
                                             "Expense fees' account entries.")
      end
    ]
  end

  # E82
  def misfit_check(splitter)
    # Misfits are found while the carves are worked out (memoised: no second query)
    splitter.carves
    return if splitter.misfits.empty?

    total = splitter.misfits.sum { |m| m[:cents] }
    FinancialStatementCalculator.warning("fl_split_misfit",
                                         "#{money(total)} from splits didn't fit: a split can't move more than its line has, so the " \
                                         "rest stayed where it was (#{splitter.misfits.map { |m| m[:split].rule_label }.uniq.to_sentence}). " \
                                         "Check the values in those fields.")
  end

  # E85: dividends and interest from portfolio companies are recorded by account entries or journals, not by a recipe
  def portfolio_income_check
    # Interest a loan received has a journal of its own (debt funds, H67), so only the rest is asked for
    in_a_journal = LoanReceipt.live.where.not(fund_ledger_journal_id: nil).where.not(portfolio_cashflow_id: nil).where(loan_id: Loan.where(fund_id: @fund.id).select(:id))
    count, total = PortfolioCashflow.where(fund_id: @fund.id, tag: "Actual", payment_date: @from..@to).where.not(id: in_a_journal.select(:portfolio_cashflow_id))
                                    .pick(Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(amount_cents), 0)"))
    return unless count.to_i.positive?

    FinancialStatementCalculator.warning("fl_portfolio_income",
                                         "#{count} portfolio income #{'receipt'.pluralize(count)} (#{money(total.to_d)}) — dividends or interest " \
                                         "from portfolio companies — in this period. The ledger doesn't read them: make sure each is " \
                                         "uploaded as an account entry (an income account whose offset account is the #{FundLedgerSystemAccount.label('bank')}) or entered as a journal.")
  end

  # E91: holdings still held at the period end with no valuation on or before it — the ledger carries them at cost
  # (FundLedgerLegDeriver#unrealised_at), so their paper gain or loss is 0 until a valuation is entered
  def unvalued_holdings_check
    return unless @context.system_account_id("fv_adjustment")

    # Only holdings bought by the period end (one query), and still held then
    bought = PortfolioInvestment.where(fund_id: @fund.id, investment_date: ..@to).distinct.pluck(:aggregate_portfolio_investment_id)
    names = AggregatePortfolioInvestment.where(id: bought).includes(:fund, :portfolio_company, :investment_instrument).filter_map do |holding|
      next if holding.net_quantity_on(@to).zero? || holding.accepted_valuation_on(@to)

      "#{holding.portfolio_company.investor_name} (#{holding.investment_instrument.name})"
    end
    return if names.empty?

    FinancialStatementCalculator.warning("fl_unvalued_holdings",
                                         "#{names.to_sentence} #{names.one? ? 'has' : 'have'} no valuation on or before #{I18n.l(@to)}, " \
                                         "so the ledger carries #{names.one? ? 'it' : 'them'} at cost (no paper gain or loss). Add a " \
                                         "valuation if the value has changed.")
  end
end
