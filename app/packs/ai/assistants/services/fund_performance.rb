# frozen_string_literal: true

# How the firm's funds are doing for their investors (fund_performance): a row a fund, a row an investor (FundPerformanceInvestors), or what
# to check before figures are sent (FundPerformanceReadiness).
#
# Why it exists (Dec 27, 2026): list_fund_ratios has the stored figures and nothing to read them with. Nobody was told that they are before
# carry, that a payment not completed is counted in the IRR, or that a fund five months old cannot be set beside one of three years.
#
# The figures are the stored ones, for real dates only (FundPerformanceRatios). Two things are worked out now and never stored: the return
# after the carry built up, by the calculator that has always had that switch, and a check without the unfinished payments. Every row says so.
class FundPerformance
  include FundMoneyReading
  include FundPerformanceMoney

  VIEWS = %w[funds investors readiness].freeze
  FIRST_YEAR = "Less than a year since the first money came in: a yearly rate this early swings widely and says little."
  FORMULAS = "The firm's own ratio formulas also change these figures."
  CARRY_WORKED_OUT = "The figures after carry are worked out now from today's records, not stored."
  NO_IRR_AFTER_CARRY = "The yearly return after carry could not be worked out just now, so say that it is missing. The multiple after carry still stands. Ask again later."
  TOO_MANY_AFTER_CARRY = "The yearly return after carry is worked out for at most %<most>s funds at a time, so it is missing here: ask for this fund alone. The multiple after carry still stands."
  NO_WORKING = "How the figures are made up was not kept for this date: press Compute Ratios for it to see the amounts."
  UNFINISHED = "Payments of %<amount>s not marked completed are counted in the IRR as paid out, but not in given back. If that money is still in the fund's cash it is counted twice."

  # @param fund_ids [Array<Integer>, nil] / @param as_of [String, nil] a date with stored returns; the newest of each fund when left out
  # @param investor_id [Integer, nil] view investors: one investor, in every fund
  # @param below_paid_in [Boolean, nil] view investors: only those worth less than they put in
  # @param same_age [Boolean, nil] view funds: each fund at the age of the youngest
  def initialize(user:, view: nil, fund_ids: nil, as_of: nil, investor_id: nil, below_paid_in: nil, same_age: nil)
    @user = user
    # One investor, or those below what they paid in, can only be about investors
    @view = view.presence || (investor_id || below_paid_in ? "investors" : "funds")
    @fund_id = Array(fund_ids).map(&:to_i).presence
    @as_of = as_of.presence
    @investor_id = investor_id
    @below_paid_in = below_paid_in
    @same_age = same_age
  end

  # @return [Array<Hash>, Hash] rows, or { error: } when the question cannot be answered as asked
  def call
    check
    rows = case @view
           when "investors" then FundPerformanceInvestors.new(user: @user, funds:, ratios:, days:, dates:, as_of: @as_of, investor_id: @investor_id, below_paid_in: @below_paid_in).call
           when "readiness" then FundPerformanceReadiness.new(user: @user, fund: ::Fund.find(funds.keys.first), ratios:, dates:, as_of: @as_of).call
           else fund_rows
           end
    cut(rows)
  rescue Refused => e
    { error: e.message }
  end

  private

  def check
    @as_of = Date.iso8601(@as_of) if @as_of
    check_funds
    raise Refused, "One of those funds was not found." if @fund_id && funds.size < @fund_id.uniq.size
    raise Refused, "View readiness is about one fund: pass one id in fund_ids." if @view == "readiness" && @fund_id&.size != 1
    raise Refused, "investor_id and below_paid_in are for view investors." if @view != "investors" && (@investor_id || @below_paid_in)
    raise Refused, "same_age is for view funds, without as_of." if @same_age && (@view != "funds" || @as_of)
  rescue Date::Error
    raise Refused, "as_of is written YYYY-MM-DD."
  end

  def ratios = @ratios ||= FundPerformanceRatios.new(visible(::FundRatio))
  def dates = @dates ||= ratios.dates(funds.keys)

  # fund id => the date its figures are for. A fund with nothing stored on the day asked for is left out here and said on its row
  def days
    @days ||= if @as_of
                dates.select { |_, list| list.include?(@as_of) }.transform_values { @as_of }
              else
                dates.transform_values(&:last)
              end
  end

  # --- view funds ------------------------------------------------------------------------------------------------------

  def fund_rows
    readings = @same_age ? at_one_age(ratios.funds(days)) : ratios.funds(days)
    @on = readings.transform_values(&:date)
    @unfinished = unfinished_payments(@on).group_by(&:first)
    @carry = fund_carry(@on)
    @no_irr_after_carry = {}
    # No total and no average: IRRs of different funds cannot be added up
    funds.values.sort_by(&:name).map { |fund| readings[fund.id] ? fund_row(fund, readings[fund.id]) : no_returns_row(fund) }
  end

  # Each fund at the stored date nearest to the age the youngest fund has now
  def at_one_age(readings)
    started = readings.transform_values(&:first_paid_on).compact
    raise Refused, "Comparing at the same age needs two funds with stored returns, and the day their first money came in." if started.size < 2

    age = readings.slice(*started.keys).map { |id, reading| (reading.date - started[id]).to_i }.min
    ratios.funds(started.to_h { |id, first| [id, dates[id].min_by { |date| ((date - first).to_i - age).abs }] })
  end

  def fund_row(fund, reading)
    carry = @carry[fund.id]
    { fund: fund.name, fund_id: fund.id, as_of: day(reading.date), months_since_first_money: months(reading), currency: fund.currency,
      irr_percent: percent(reading.irr), multiple: times(reading.multiple), given_back_multiple: times(reading.value("DPI")), still_held_multiple: times(reading.value("RVPI")),
      irr_before_fees_percent: percent(reading.value(FundPerformanceRatios::BEFORE_FEES)), **after_carry(fund, reading, carry),
      **amounts_behind(fund.id, reading), **today_amounts(fund.id), note: fund_note(fund, reading, carry), view_link: "/funds/#{fund.id}?tab=fund-ratios-tab" }
  end

  def amounts_behind(fund_id, reading)
    return {} unless reading.paid_in

    above = reading.above_paid_in
    gain = reading.gain_on_investments
    { paid_in: amount(reading.paid_in, fund_id), given_back: amount(reading.given_back, fund_id), value_still_held: amount(reading.held, fund_id),
      above_or_below_paid_in: amount(above, fund_id), gain_on_investments: gain && amount(gain, fund_id),
      fees_costs_and_other: gain && amount(gain - above, fund_id), paid_not_completed: amounts(unfinished_of(fund_id)) }
  end

  # Money called and paid up to today, not up to the date of the returns: "how much must we still pay out" is about today
  def today_amounts(fund_id)
    # Money comes into an open-ended fund as subscriptions and goes out when units are redeemed: there is nothing to "pay back"
    return {} if unit_prices.key?(fund_id)

    committed, received = totals.fetch(fund_id)
    called, waiting = called_on(fund_id, received)
    { today_in_words: in_words(fund_id, committed, called, received), committed: amount(committed, fund_id), undrawn_today: called && amount([committed - called, 0].max, fund_id),
      called_to_date: called && amount(called, fund_id), called_percent: called && share(called, committed), called_not_approved: (amount(waiting, fund_id) if waiting.positive?),
      received_to_date: amount(received, fund_id),
      paid_out_to_date: amount(paid_out[fund_id] || 0, fund_id), still_to_pay_back_today: amount([received - (paid_out[fund_id] || 0), 0].max, fund_id) }
  end

  # The one line that answers "how much have we called, had in and given back", so that no part of it is left out
  def in_words(fund_id, committed, called, received)
    say = ->(cents) { ComplianceFormat.amount_cr(cents / 100, funds[fund_id].currency) }
    back = (paid_out[fund_id] || 0).to_d
    started = called ? "Called #{say[called]} of #{say[committed]} committed (#{share(called, committed)}%)" : "#{say[committed]} committed; no call is marked approved"
    late = called ? called - received : 0
    had = if received.zero? then "nothing received yet"
          elsif late.positive? && late.round >= 100 then "#{say[received]} of it received and verified"
          else "all of it received"
          end
    "#{started}, #{had}, #{back.zero? ? 'nothing given back yet' : "#{say[back]} given back"}"
  end

  # The fund's own headline amounts: committed, and money received and verified
  def totals
    @totals ||= ::Fund.where(id: funds.keys).pluck(:id, :committed_amount_cents, :collected_amount_cents).to_h { |id, *cents| [id, cents.map(&:to_d)] }
  end

  # [approved, not approved]: the fund's own Called amount counts both, and a call nobody has approved is nobody's debt yet. Where no call
  # was ever marked approved and yet the money came, "called 0" would be wrong: approved is nil
  def called_on(fund_id, received)
    @called ||= ::CapitalCall.where(fund_id: funds.keys).unscope(:order).group(:fund_id, :approved).sum(:call_amount_cents)
    approved = @called.fetch([fund_id, true], 0).to_d
    waiting = @called.sum(0.to_d) { |(id, yes), cents| id == fund_id && !yes ? cents.to_d : 0.to_d }
    [(approved unless approved.zero? && waiting.positive? && received.positive?), waiting]
  end

  # Completed payments, gross less reinvested, as the fund's DPI counts them
  def paid_out
    @paid_out ||= ::CapitalDistributionPayment.completed.where(fund_id: funds.keys, payment_date: ..today).unscope(:order).group(:fund_id)
                                              .sum(Arel.sql("gross_payable_cents - reinvestment_with_fees_cents"))
  end

  def after_carry(fund, reading, carry)
    return {} unless carry

    irr = irr_after_carry(fund.id, reading.date) if carry.cents.nonzero? && !too_many_after_carry?
    @no_irr_after_carry[fund.id] = true if carry.cents.nonzero? && irr.nil?
    { carry_built_up: amount(carry.cents, fund.id), carry_as_of: day(carry.on), irr_after_carry_percent: carry.cents.zero? ? percent(reading.irr) : irr,
      multiple_after_carry: multiple_after(reading, carry.cents) }
  end

  # Each is a run of the calculator and a call to the IRR service
  def too_many_after_carry? = @carry.count { |_, carry| carry.cents.nonzero? } > MAX_WORKED_OUT

  # The calculator's own figure with the carry taken off. Nothing it does stays in the database (RatioRebuild.read_only)
  def irr_after_carry(fund_id, on)
    RatioReview::RatioRebuild.read_only do
      calculator, = RatioReview::RatioRebuild.calculator(::Fund.find(fund_id), nil, on)
      percent(calculator.xirr(net_irr: true))
    end
  # What the calculator cannot do (no valuation, no rate, no IRR service) is said, and the stored figures still stand
  rescue StandardError => e
    Rails.logger.warn { "FundPerformance: IRR after carry of fund #{fund_id}: #{e.class}: #{e.message}" }
    nil
  end

  def fund_note(fund, reading, carry)
    [basis(fund.id, reading.date), (FIRST_YEAR if (months(reading) || 12) < 12), *carry_notes(fund.id, reading.date, carry),
     (format(UNFINISHED, amount: amounts(unfinished_of(fund.id))) if unfinished_of(fund.id).any?), (NO_WORKING unless reading.paid_in),
     (FORMULAS if reading.formulas?), ("These returns were uploaded, not worked out by CapHive." if reading.uploaded?),
     (unit_price_note(fund.id) if unit_prices.key?(fund.id))].compact.join(" ")
  end

  def carry_notes(fund_id, on, carry)
    return [no_carry_entry(fund_id, on)] unless carry

    # A gap in the figures is explained, with what to ask instead: an empty column reads as "there is none"
    missing = too_many_after_carry? ? format(TOO_MANY_AFTER_CARRY, most: MAX_WORKED_OUT) : NO_IRR_AFTER_CARRY
    [(CARRY_WORKED_OUT if carry.cents.nonzero?), older_carry(carry, on), (missing if @no_irr_after_carry[fund_id])]
  end

  def unfinished_of(fund_id) = @unfinished.fetch(fund_id, []).map { |payment| [fund_id, payment.last] }

  def months(reading)
    first = reading.first_paid_on
    first && (((reading.date.year * 12) + reading.date.month) - ((first.year * 12) + first.month) - (reading.date.day < first.day ? 1 : 0))
  end

  # Every fund asked about has a row: one left out without a word reads as if it did not exist
  def no_returns_row(fund)
    why = @same_age && dates[fund.id] ? "Left out of the comparison: the day its first money came in is not known." : no_returns(dates[fund.id], @as_of)
    { fund: fund.name, fund_id: fund.id, as_of: nil, currency: fund.currency, **today_amounts(fund.id), note: [why, unit_price_note(fund.id)].compact.join(" "), view_link: "/funds/#{fund.id}" }
  end
end
