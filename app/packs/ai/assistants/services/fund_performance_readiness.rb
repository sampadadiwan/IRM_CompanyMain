# frozen_string_literal: true

# What to check before one fund's returns are sent or relied on (fund_performance, view readiness).
#
# It lists what it found and never says that the figures may be sent: a person decides that. The stored figures are worked out again once with
# the engine's own calculator and nothing is saved (RatioRebuild.read_only). That reads every payment and holding, so on a large fund it is
# not done: the records changed since are counted instead, and the row says what was not checked.
class FundPerformanceReadiness
  include FundMoneyReading
  include FundPerformanceMoney

  LOOK = "look at this"
  FINE = "nothing found"
  NOT_CHECKED = "not checked"
  REBUILT = %w[XIRR TVPI DPI RVPI].freeze
  # Above either of these the ratios are not worked out again
  MAX_PAYMENTS = 3_000
  MAX_HOLDINGS = 150
  # A price up to this many days before the date is the price for the date, as in the valuation checklist
  PRICE_DAYS = PortfolioValuationChecklist::DAYS_BEFORE
  VALUE_ENTRIES = ["Cash In Hand", "Net Current Assets"].freeze
  MAX_NAMES = 10

  # @param fund [Fund] one the user may see
  # @param dates [Hash{Integer => Array<Date>}] the dates with stored returns
  # @param as_of [Date, nil] the date asked about, stored or not
  def initialize(user:, fund:, ratios:, dates:, as_of: nil)
    @user = user
    @fund_id = fund.id
    @fund = fund
    @ratios = ratios
    @stored = Array(dates[fund.id])
    @on = as_of || @stored.last || today
  end

  def call
    @reading = @ratios.funds({ @fund.id => @on })[@fund.id] if @stored.include?(@on)
    found = [figures, period, against_records, changed_since, prices, unfinished, missing_entries, carry, investors_see].compact
    found.map { |check, state, finding| { check:, state:, finding:, fund: @fund.name, as_of: day(@on) } }
  end

  private

  def figures
    if @reading
      ["Stored figures", FINE, "IRR #{percent(@reading.irr) || 'not defined'}%, #{times(@reading.multiple)} times. #{basis(@fund.id, @on)}"]
    elsif unit_price_note(@fund.id)
      # Its investors are followed by the unit price: there are no ratios to compute
      ["Stored figures", LOOK, "No IRR or multiple is stored for #{day(@on)}. #{unit_price_note(@fund.id)}"]
    else
      # Nothing is worked out for a date a person has not run: today's records would give a figure that only looks like that date's
      last = @stored.any? ? "The latest stored are for #{day(@stored.last)}." : "None are stored for any date."
      ["Stored figures", LOOK, "No returns are stored for #{day(@on)}. #{last} A person works them out on the fund's Ratios tab with Compute Ratios; this lookup cannot."]
    end
  end

  def period
    if @on > today
      ["Has the date passed?", LOOK, "#{day(@on)} is still to come. Money, fees and prices up to that date are not all in, so ratios run now would be wrong for it."]
    else
      ["Has the date passed?", FINE, "#{day(@on)} has passed."]
    end
  end

  def against_records
    return unless @reading
    return ["Do the figures match the records?", NOT_CHECKED, "The returns were uploaded, so there is no working here to check them against."] if @reading.uploaded?
    return ["Do the figures match the records?", NOT_CHECKED, "The fund is too large to work the ratios out again here. See the records changed since, and press Compute Ratios if in doubt."] if large?

    results = rebuilt
    broken = results.find { |result| result.mode == :could_not_rebuild }
    return ["Do the figures match the records?", NOT_CHECKED, "They could not be worked out again: #{broken.error}."] if broken

    differ = results.reject(&:matches?).map { |result| "#{result.name} is stored as #{times(result.stored)} and today's records give #{times(result.rebuilt)}" }
    return ["Do the figures match the records?", LOOK, "#{differ.join('; ')}. Press Compute Ratios to bring them up to date."] if differ.any?

    @matched = true
    ["Do the figures match the records?", FINE, "#{results.map(&:name).join(', ')} were worked out again from today's records and agree. Nothing was saved."]
  end

  def large?
    payments = @fund.capital_remittance_payments.unscope(:order).limit(MAX_PAYMENTS + 1).count + @fund.capital_distribution_payments.unscope(:order).limit(MAX_PAYMENTS + 1).count
    payments > MAX_PAYMENTS || @fund.aggregate_portfolio_investments.unscope(:order).limit(MAX_HOLDINGS + 1).count > MAX_HOLDINGS
  end

  def rebuilt
    ids = REBUILT.filter_map { |name| @reading.id(name) }
    rows = ::FundRatio.where(id: ids).includes(:fund).order(:id).to_a
    RatioReview::RatioRebuild.read_only { rows.map { |row| RatioReview::RatioRebuild.call(row) } }
  end

  def changed_since
    return unless @reading

    found = RatioReview::ChangedSince.new(fund: @fund, commitment: nil, end_date: @on, computed_at: ::FundRatio.where(id: @reading.id("XIRR") || @reading.id("TVPI")).pick(:created_at)).call
    return ["Records changed since", FINE, "Nothing dated up to #{day(@on)} was added, edited or removed after the ratios were worked out."] if found[:total_changes].zero?

    kinds = found[:changes].map { |kind, change| "#{change[:count]} #{kind.to_s.humanize(capitalize: false)}" }
    said = "After the ratios were worked out these were added, edited or removed: #{kinds.join(', ')}."
    # A change that leaves every figure as it was (a note edited, a file added) is nothing to worry about, once that is proven
    @matched ? ["Records changed since", FINE, "#{said} The figures still agree with the records."] : ["Records changed since", LOOK, "#{said} The stored figures may be out of date."]
  end

  # Holdings valued with a price older than the date
  def prices
    return ["Are the prices for this date?", NOT_CHECKED, "Prices for #{day(@on)} cannot be in yet."] if @on > today

    marks = PortfolioHoldingComparison.new(user: @user, view: "marks", fund_ids: [@fund.id], as_of: @on.iso8601, limit: PortfolioHoldingComparison::EVERY_ROW).call
    return ["Are the prices for this date?", NOT_CHECKED, marks[:error]] if marks.is_a?(Hash)

    # A total row has no company behind it and carries no price of its own
    held = marks.reject { |mark| mark[:row_type] == PortfolioHoldingComparison::TOTAL }
    old = held.select { |mark| mark[:price_date].nil? || mark[:price_age_days].to_i > PRICE_DAYS }
    return ["Are the prices for this date?", FINE, "Every holding has a price dated within #{PRICE_DAYS} days of #{day(@on)}."] if old.empty?

    names = old.first(MAX_NAMES).map { |mark| mark[:price_date] ? "#{mark[:portfolio_company]} (price of #{day(mark[:price_date].to_date)})" : "#{mark[:portfolio_company]} (no price)" }
    ["Are the prices for this date?", LOOK, "Older than the date: #{names.join(', ')}#{" and #{old.size - MAX_NAMES} more" if old.size > MAX_NAMES}."]
  end

  def unfinished
    payments = unfinished_payments({ @fund.id => @on })
    return ["Payments not marked completed", FINE, "None up to #{day(@on)}."] if payments.empty?

    names = payments.first(MAX_NAMES).map { |payment| "#{payment[2]}, #{payment[3]}: #{amount(payment.last, @fund.id)}" }
    said = "#{names.join('; ')}#{" and #{payments.size - MAX_NAMES} more" if payments.size > MAX_NAMES}. The IRR counts them as paid out; DPI does not. If the money is still in the fund's cash it is counted twice."
    rate = irr_without(@reading&.flows(FundPerformanceRatios::IRR), payments)
    said += " Left out, the IRR would be #{rate}% against the stored #{percent(@reading.irr)}%: a check worked out now, not a CapHive figure." if rate
    ["Payments not marked completed", LOOK, said]
  end

  # The value of a fund is its holdings plus these two entries; an older one is carried forward without a word
  def missing_entries
    newest = AccountEntry.where(fund_id: @fund.id, capital_commitment_id: nil, name: VALUE_ENTRIES, reporting_date: ..@on).unscope(:order).group(:name).maximum(:reporting_date)
    late = VALUE_ENTRIES.filter_map do |name|
      next if newest[name] == @on

      newest[name] ? "#{name} is from #{day(newest[name])}" : "there is no #{name} entry"
    end
    return ["Cash and other balances for this date", FINE, "#{VALUE_ENTRIES.to_sentence} are recorded for #{day(@on)}."] if late.empty?

    ["Cash and other balances for this date", LOOK, "For #{day(@on)}, #{late.join(' and ')}. Run the allocation for the date first."]
  end

  def carry
    built_up = fund_carry({ @fund.id => @on })[@fund.id]
    return ["Carry", LOOK, no_carry_entry(@fund.id, @on)] unless built_up

    cents = built_up.cents
    return ["Carry", FINE, "No carry has built up."] if cents.zero?

    after = multiple_after(@reading, cents) if @reading
    ["Carry", LOOK, "#{amount(cents, @fund.id)} of carry has built up and is not taken off these returns#{": the multiple after it is #{after}" if after}. #{"#{older_carry(built_up, @on)} " if built_up.on != @on}Say with them: #{basis(@fund.id, @on)}"]
  end

  def investors_see
    if @fund.features.show_fund_ratios?
      ["Can investors see them?", LOOK, "Yes: Fund ratios is switched on for investors, so stored returns are already visible to them when they log in."]
    else
      ["Can investors see them?", FINE, "No: Fund ratios is switched off for investors in this fund."]
    end
  end
end
