# ⑧ Everything on the Borrowing view, in a fixed number of queries whatever the number of draws: each facility with its draws,
# what is drawn and available on it, and the fund's totals in the fund's currency.
# Worked examples H72, H73 — openspec/changes/debt-fund-management/business-rules.md#7-fund-borrowing-and-compliance--phase-6
class FundBorrowingFigures
  Row = Struct.new(:facility, :draws, :drawn, :available, keyword_init: true)

  attr_reader :past_count

  # past: how many repaid or reversed draws to load, newest first; nil for all of them
  def initialize(fund, facilities, past:, on: Time.zone.today)
    @fund = fund
    @facilities = facilities
    @on = on
    load_draws(past)
  end

  def rows
    @rows ||= @facilities.map do |facility|
      drawn = @open.fetch(facility.id, []).sum(0.to_d, &:owed_cents)
      # After the last day to draw nothing more can be borrowed, whatever the limit says
      available = facility.ended?(@on) ? 0.to_d : [facility.limit_cents - drawn, 0].max
      Row.new(facility:, draws: @open.fetch(facility.id, []) + @past.fetch(facility.id, []), drawn:, available:)
    end
  end

  def limit = total { |row| row.facility.limit_cents }
  def drawn = total(&:drawn)
  def available = total(&:available)

  # Currencies without an accepted rate, whose facilities the totals leave out
  def missing
    [limit, drawn, available]
    currencies.missing
  end

  def hidden_count = past_count - @past.values.sum(&:size)

  private

  def load_draws(past)
    base = FundBorrowing.where(fund_facility_id: @facilities.map(&:id))
    # The next to repay first; one without a date last
    open = base.outstanding.sort_by { |d| [d.due_on || Date.new(9999, 12, 31), d.id] }
    done = base.past.order(drawn_on: :desc, id: :desc).limit(past).to_a
    # Counted only when there may be more than were loaded
    @past_count = past && done.size == past ? base.past.count : done.size
    # Together, so the two lists share their queries
    ActiveRecord::Associations::Preloader.new(records: open + done, associations: [:user, :reversed_by, { repayments: :reversed_by }]).call
    @open = by_facility(open)
    @past = by_facility(done)
  end

  # { facility id => draws }, each holding the facility already loaded
  def by_facility(draws)
    by_id = @facilities.index_by(&:id)
    draws.each { |draw| draw.association(:fund_facility).target = by_id[draw.fund_facility_id] }.group_by(&:fund_facility_id)
  end

  # Per currency first, so dollars are never added to rupees
  def total(&)
    currencies.total(rows.group_by { |row| row.facility.currency }.transform_values { |same| same.sum(0.to_d, &) })
  end

  def currencies = @currencies ||= LoanFundCurrency.new(@fund, on: @on)
end
