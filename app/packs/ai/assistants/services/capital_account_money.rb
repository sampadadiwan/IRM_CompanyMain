# frozen_string_literal: true

# Money called, received and paid out by a day, and what was committed on it (investor_positions, view capital_account).
#
#   called       approved calls, by the day of the call, or the day the investor joined when that was later: a later close catches up on earlier
#                calls. A call approved today may not have been then: that is not kept
#                Some firms never mark a call approved: when none is, those that were paid on are counted, and `unmarked?` says so
#   collected    payments on verified remittances, by the day they were paid
#   distributed  payments marked completed, by the day they were paid
#   unfunded     committed less called (the owner's rule, December 27, 2026), never less paid
class CapitalAccountMoney
  include FundMoneyReading

  UNMARKED = "None of the calls is marked approved in CapHive, although money was paid on them. These are the calls that were paid on: say so"

  Sums = Struct.new(:quarter, :year, :start) do
    def self.none = new(0.to_d, 0.to_d, 0.to_d)
    def +(other) = self.class.new(quarter + other.quarter, year + other.year, start + other.start)
  end

  # @param data [FundFeeData] of one fund
  # @param spans [Hash{Symbol => Range<Date>}] :quarter, :year, :start; all end on the same day
  def initialize(user:, data:, spans:)
    @user = user
    @data = data
    @spans = spans
    @fund_id = data.funds.keys.first
    @day = spans[:start].last
  end

  # Each: folio id => Sums
  def called
    @called ||= by_folio(calls_made.where(unmarked? ? { capital_calls: { id: paid_calls } } : { capital_calls: { approved: true } }).where("#{CALLED_ON} <= ?", @day),
                         "capital_remittances.capital_commitment_id", CALLED_ON, "capital_remittances.call_amount_cents")
  end
  # A transfer copies the calls of the seller's folio with their own dates, and the buyer's folio may be new: only a later close is dated by joining
  CALLED_ON = "(CASE WHEN capital_commitments.commitment_date > capital_calls.call_date AND NOT EXISTS (SELECT 1 FROM fund_unit_transfers WHERE fund_unit_transfers.to_commitment_id = " \
              "capital_commitments.id AND fund_unit_transfers.status = 'completed') THEN capital_commitments.commitment_date ELSE capital_calls.call_date END)"

  # No call made by the day is marked approved, and yet some were paid
  def unmarked?
    return @unmarked if defined?(@unmarked)

    made = visible(::CapitalCall).unscope(:order).where(fund_id: @fund_id, call_date: ..@day)
    @unmarked = made.exists? && made.where(approved: true).none? && paid_calls.any?
  end

  # The calls not marked approved on which verified money moved. A call can be negative, giving back what an earlier one took: it counts as well,
  # or the total called would be too high
  def paid_calls
    @paid_calls ||= calls_made.where(capital_calls: { approved: [false, nil], call_date: ..@day }).where("capital_remittances.verified AND capital_remittances.collected_amount_cents <> 0")
                              .unscope(:order).distinct.pluck("capital_calls.id")
  end

  def collected
    @collected ||= by_folio(visible(::CapitalRemittancePayment).where(fund_id: @fund_id, payment_date: ..@day).joins(:capital_remittance).where(capital_remittances: { verified: true }),
                            "capital_remittances.capital_commitment_id", "capital_remittance_payments.payment_date", "capital_remittance_payments.amount_cents")
  end

  def distributed
    @distributed ||= by_folio(payments.where(completed: true, payment_date: ..@day), "capital_distribution_payments.capital_commitment_id", "capital_distribution_payments.payment_date",
                              "capital_distribution_payments.net_payable_cents")
  end

  # folio id => cents of approved payments dated by the day and not marked completed: the balance still has them
  def not_completed
    @not_completed ||= payments.where(completed: [false, nil], payment_date: ..@day).joins(:capital_distribution).where(capital_distributions: { approved: true })
                               .group(:capital_commitment_id).sum(:net_payable_cents).transform_values(&:to_d)
  end

  # folio id => cents committed on the day; a folio that came later is not in it
  def committed
    @committed ||= @data.all_folios.select { |_, folio| folio.joined.nil? || folio.joined <= @day }.transform_values { |folio| @data.commitment_on(folio, @day) }
  end

  def unfunded(folio_id) = [committed.fetch(folio_id, 0.to_d) - called.fetch(folio_id, Sums.none).start, 0.to_d].max

  # Holdings that changed hands after the day: the calls moved with them, so the day's own split between the two folios is not kept
  def moved_since
    @moved_since ||= ::FundUnitTransfer.unscope(:order).where(fund_id: @fund_id, status: "completed", transfer_date: (@day + 1)..).pluck(:from_commitment_id, :to_commitment_id).flatten.to_set
  end

  # What the fund made on sales, by the day of the sale. It is not kept for each investor
  def realised
    @realised ||= begin
      sold = visible(::PortfolioInvestment).sells.unscope(:order).where(fund_id: @fund_id, investment_date: ..@day)
      sold.pick(*sums("portfolio_investments.investment_date", "portfolio_investments.gain_cents"))&.then { |cents| Sums.new(*cents.map(&:to_d)) } || Sums.none
    end
  end

  # The companies sold, and when
  def sales
    @sales ||= visible(::PortfolioInvestment).sells.unscope(:order).where(fund_id: @fund_id, investment_date: ..@day).group(:portfolio_company_name).maximum(:investment_date).transform_values(&:to_date)
  end

  private

  def calls_made = visible(::CapitalRemittance).where(fund_id: @fund_id).joins(:capital_call, :capital_commitment)
  def payments = visible(::CapitalDistributionPayment).where(fund_id: @fund_id).unscope(:order)

  def by_folio(rows, folio, day, amount)
    rows.unscope(:order).group(folio).pluck(Arel.sql(folio), *sums(day, amount)).to_h { |id, *cents| [id, Sums.new(*cents.map(&:to_d))] }
  end

  def sums(day, amount)
    parts = %i[quarter year].map { |span| Arel.sql("COALESCE(SUM(CASE WHEN #{day} >= #{quoted(@spans[span].first)} THEN #{amount} ELSE 0 END), 0)") }
    parts << Arel.sql("COALESCE(SUM(#{amount}), 0)")
  end

  def quoted(value) = ::CapitalRemittance.connection.quote(value)
end
