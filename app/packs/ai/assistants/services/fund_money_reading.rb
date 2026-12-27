# frozen_string_literal: true

# What the four call-and-distribution lookups read the same way (OpenFundWork, CallPaymentChecks, FundCashPlan, PaymentReadiness): only the records
# the user may see, each once, a fund's name and currency, and amounts ready to copy.
#
# Every one of them reads with a fixed number of queries whatever the number of calls, investors or payments: totals are SUMs in SQL and only the
# columns shown are loaded (capital_distribution_payments and account_entries are very large in production).
module FundMoneyReading
  class Refused < StandardError; end

  include CallReview::Formatting

  FundInfo = Struct.new(:id, :name, :currency)
  # A person can read this many rows; the rest are said to be left out (CutList)
  MAX_ROWS = 200

  private

  # The scope as a sub-select: some of them join access rights and give a record several times
  def visible(klass) = klass.where(id: Pundit.policy_scope!(@user, klass).unscope(:order).reselect(klass.arel_table[:id]))

  # fund id => name and currency, of the funds asked about
  def funds
    @funds ||= begin
      seen = visible(::Fund)
      seen = seen.where(id: @fund_id) if @fund_id
      seen.unscope(:order).pluck(:id, :name, :currency).to_h { |id, name, currency| [id, FundInfo.new(id, name, currency)] }
    end
  end

  # "Nothing is waiting" would be wrong for somebody who may see no fund at all
  def check_funds
    raise Refused, (@fund_id ? "That fund was not found." : "There is no fund here that you can see.") if funds.empty?
  end

  def today = Time.zone.today
  def amount(cents, fund_id) = money(cents, funds[fund_id]&.currency)
  # An amount worth a word: nothing is said of zero
  def amount_or_nil(cents, fund_id) = (amount(cents, fund_id) if cents.to_d.round.nonzero?)

  # "₹1,00,000.00; $2,000.00" - never added across currencies. `cents_by_fund` is [[fund id, cents]]
  def amounts(cents_by_fund)
    cents_by_fund.group_by { |fund_id, _| funds[fund_id].currency }.map { |currency, list| [list.sum { |_, cents| cents.to_d }, currency] }
                 .reject { |cents, _| cents.round.zero? }.map { |cents, currency| money(cents, currency) }.join("; ").presence
  end

  def cut(rows) = rows.size > MAX_ROWS ? CutList.new(rows.first(MAX_ROWS), total_count: rows.size) : rows

  # Money still owed on a call the fund has approved, by whichever column: up to LATE_ALLOWANCE_CENTS counts as paid, as on the call's own screens
  def owing(remittances) = remittances.where("(#{::CapitalRemittance::OUTSTANDING_CENTS_SQL}) > ?", ::CapitalRemittance::LATE_ALLOWANCE_CENTS)

  # The calls a dealing date made: they are settled on its own page and carry no steps of their own
  def settlement_call_ids = @settlement_call_ids ||= ::DealingDate.where(fund_id: funds.keys).where.not(subscription_call_id: nil).unscope(:order).pluck(:subscription_call_id).to_set
end
