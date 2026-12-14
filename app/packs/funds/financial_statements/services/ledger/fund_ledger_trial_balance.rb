# ⑫ Trial balance of a ledger statement set (docs/modules/accounting/fund_ledger_cfo_review.md C1): one row per account
# — opening, this period's debits and credits, closing — the auditor's first request. Read only.
#
#   Opening and closing are the statement set's own figures (opening / balance: since the go-live eve, so P&L accounts
#   carry their result since go-live — the ledger closes them into capital only on the statements). Debits and credits
#   are the period's transactions (FundLedgerDayBook — the Transactions page's lines). Whatever the transactions don't
#   itemise (uploaded running-total entries) is the "Not itemised" column, so every row reconciles exactly:
#     closing = opening + debits − credits (in the account's natural direction) + not itemised
#   Totals: opening debits = opening credits and closing debits = closing credits when the Balance check passes;
#   period debits = credits when every transaction balances (an entry with no settles-against rule doesn't).
#
#   FundLedgerTrialBalance.new(statement, context).rows → [Row]; .totals → Row
# Worked examples H36, E88 — openspec/changes/fund-ledger-derived/business-rules.md#8-cfo-review--phase-7
class FundLedgerTrialBalance
  # Amounts in cents: *_dr / *_cr are positive; other_cents is in the account's natural sign
  Row = Struct.new(:account, :opening_dr, :opening_cr, :debits, :credits, :closing_dr, :closing_cr, :other_cents, keyword_init: true)

  def initialize(statement, context)
    @statement = statement
    @context = context
  end

  def rows
    @rows ||= begin
      figures = @statement.figures
      moved = period_moves
      accounts.filter_map do |account|
        opening = figures.dig(account.id, "opening").to_d
        closing = figures.dig(account.id, "balance").to_d
        debits, credits, natural = moved[account.id] || [0.to_d, 0.to_d, 0.to_d]
        # An account with nothing at all this period and no balance has no row
        next if opening.zero? && closing.zero? && debits.zero? && credits.zero?

        opening_dr, opening_cr = sides(account, opening)
        closing_dr, closing_cr = sides(account, closing)
        Row.new(account:, opening_dr:, opening_cr:, debits:, credits:, closing_dr:, closing_cr:,
                other_cents: closing - opening - natural)
      end
    end
  end

  def totals
    sum = ->(attr) { rows.sum(0.to_d, &attr) }
    Row.new(account: nil, opening_dr: sum.call(:opening_dr), opening_cr: sum.call(:opening_cr), debits: sum.call(:debits),
            credits: sum.call(:credits), closing_dr: sum.call(:closing_dr), closing_cr: sum.call(:closing_cr), other_cents: 0.to_d)
  end

  private

  # The fund's accounts in statement order: balance sheet, then P&L
  def accounts
    order = FinancialStatementAccount::ACCOUNT_TYPES
    FinancialStatementAccount.where(fund_id: @statement.fund_id).to_a.sort_by { |a| [order.index(a.account_type) || 99, a.name] }
  end

  # account id → [debits, credits, natural movement] over the period's transactions
  def period_moves
    book = FundLedgerDayBook.new(@context, from: @statement.start_date, to: @statement.end_date)
    book.rows.each_with_object({}) do |row, moved|
      row.lines.each do |entry|
        totals = (moved[entry.account.id] ||= [0.to_d, 0.to_d, 0.to_d])
        entry.debit ? totals[0] += entry.amount_cents : totals[1] += entry.amount_cents
        totals[2] += entry.natural_cents
      end
    end
  end

  # A natural-sign balance as [debit, credit]: assets and expenses are debit balances when positive
  def sides(account, cents)
    return [0.to_d, 0.to_d] if cents.zero?

    FundLedgerLegs.debit?(account.account_type, cents) ? [cents.abs, 0.to_d] : [0.to_d, cents.abs]
  end
end
