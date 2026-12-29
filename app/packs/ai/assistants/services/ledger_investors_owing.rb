# frozen_string_literal: true

# What investors owe by the ledger, beside the calls themselves (fund_ledger, view movements, account investors_owe).
#
# The ledger keeps one balance for all investors, so money one paid too much hides money another has not paid. Called and paid are summed for each
# remittance in SQL, on the calls due by the day, whenever they were made.
class LedgerInvestorsOwing
  include FundMoneyReading

  MAX_LISTED = 20

  # @param ledger [BigDecimal] the ledger's own balance on that day, in cents
  def initialize(user:, fund:, to:, ledger:)
    @user = user
    @fund = fund
    @fund_id = fund.id
    @to = to
    @ledger = ledger
  end

  # @return [Hash] for the summary; empty when nobody owes or overpaid
  def call
    short, over = differences(approved).pick(Arel.sql("SUM(CASE WHEN #{GAP} > 0 THEN #{GAP} ELSE 0 END)"), Arel.sql("SUM(CASE WHEN #{GAP} < 0 THEN -(#{GAP}) ELSE 0 END)")).map(&:to_d)
    waiting = not_approved
    return {} if short.zero? && over.zero? && waiting.empty?

    { short_on_calls_due: said(short), paid_too_much_on_calls: said(over), **listed, in_the_ledger_call_not_approved: waiting.map { |call, due, cents| { capital_call: call, due_date: due, amount: said(cents) } }.presence,
      ledger_against_calls: against(@ledger - (short - over) - waiting.sum(0.to_d, &:last), waiting) }.compact
  end

  private

  GAP = "capital_remittances.call_amount_cents + capital_remittances.other_fee_cents - COALESCE(paid.cents, 0)"
  private_constant :GAP

  def said(cents) = Money.new(cents.to_d.round, @fund.currency).format
  def approved = { capital_calls: { approved: true } }

  def differences(which)
    paid = ::CapitalRemittancePayment.where(fund_id: @fund_id, payment_date: ..@to).unscope(:order).group(:capital_remittance_id).select("capital_remittance_id, SUM(amount_cents) AS cents")
    visible(::CapitalRemittance).where(fund_id: @fund_id).unscope(:order).joins(:capital_call).where(capital_calls: { deleted_at: nil, due_date: ..@to }).where(which)
                                .joins("LEFT JOIN (#{paid.to_sql}) paid ON paid.capital_remittance_id = capital_remittances.id")
  end

  # The ledger counts a call from its due date, approved or not. Nobody owes on one that is not approved, so it is told apart, by call and with
  # no investor named (Dec 27, 2026)
  # @return [Array] [call, due date, cents not paid]
  def not_approved
    differences(capital_calls: { approved: [false, nil] }).group("capital_calls.id", "capital_calls.name", "capital_calls.due_date").pluck("capital_calls.name", "capital_calls.due_date", Arel.sql("SUM(#{GAP})"))
                                                          .map { |call, due, cents| [call, due, cents.to_d] }.reject { |*, cents| cents.zero? }
  end

  # The largest differences on approved calls, either way
  def listed
    all = differences(approved).where("ABS(#{GAP}) >= ?", ::CapitalRemittance::LATE_ALLOWANCE_CENTS)
    rows = all.order(Arel.sql("ABS(#{GAP}) DESC")).limit(MAX_LISTED).pluck("capital_remittances.investor_name", "capital_calls.name", Arel.sql(GAP)).map do |investor, call, cents|
      { investor:, capital_call: call, (cents.positive? ? :still_owed : :paid_too_much) => said(cents.abs) }
    end
    { by_investor: rows, by_investor_cut: (LedgerView.cut(MAX_LISTED, all.count, "the largest") if rows.size == MAX_LISTED) }
  end

  def against(apart, waiting)
    return "The ledger and the calls differ by #{said(apart.abs)} beyond that: no reason is recorded" if apart.abs >= 100

    "The ledger's balance is what is short less what was paid too much#{', and the calls not approved, which nobody owes yet' if waiting.any?}"
  end
end
