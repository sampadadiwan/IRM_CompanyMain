# frozen_string_literal: true

# Every account of the ledger at the end of a period, from the stored statement set (fund_ledger, view balances): the trial balance.
class LedgerViewBalances < LedgerView
  KINDS = { "asset" => "owned", "liability" => "owed", "capital" => "investors' capital", "income" => "income", "expense" => "cost", "gain_loss" => "gain or loss" }.freeze

  def call
    context
    { **about(set), summary:, rows:, note: notes }
  end

  private

  def set = @set ||= chosen_set
  def figures = @figures ||= LedgerStatementSet.new(set.locked? ? ::FinancialStatement.find(set.id) : set, accounts)
  def accounts = @accounts ||= ::FinancialStatementAccount.where(fund_id: fund.id).index_by(&:id)

  # In the order of the statements; an account with nothing on it says nothing
  def rows
    order = ::FinancialStatementAccount::ACCOUNT_TYPES
    accounts.values.sort_by { |account| [order.index(account.account_type), account.name] }.filter_map do |account|
      opening = figures.figure(account.id, "opening")
      closing = figures.figure(account.id, "balance")
      next if opening.zero? && closing.zero?

      { account: account.name, kind: KINDS[account.account_type], at_start: sum(opening), moved: sum(closing - opening), at_end: sum(closing), side: debit?(account, closing) ? "debit" : "credit" }
    end
  end

  def debit?(account, cents) = FundLedgerLegs.debit?(account.account_type, cents)

  def summary
    debits, credits = accounts.values.map { |account| [account, figures.figure(account.id, "balance")] }.reject { |_, cents| cents.zero? }.partition { |account, cents| debit?(account, cents) }
                              .map { |side| side.sum(0.to_d) { |_, cents| cents.abs } }
    { total_debits: sum(debits), total_credits: sum(credits), balances: (debits - credits).abs < ::FinancialStatementCalculator::TOLERANCE_CENTS ? "yes" : "no, the two sides are #{sum((debits - credits).abs)} apart",
      fund_owns: sum(figures.type("asset", "balance")), fund_owes: sum(figures.type("liability", "balance")), left_for_investors: sum(figures.capital("balance")) }
  end

  def notes
    ["As stored when the statements were #{set.locked? ? 'locked' : 'last generated'}", (set.locked? ? NOT_AUDITED : "A draft: say so"), BY_THE_BOOKS,
     "Income, costs and gains are since the ledger started on #{date(context.go_live_date)}, not for the period; moved is for the period"].join(". ")
  end
end
