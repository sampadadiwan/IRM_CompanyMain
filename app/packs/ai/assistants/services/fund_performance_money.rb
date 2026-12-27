# frozen_string_literal: true

# What fund_performance reads beside the stored returns, the same way in each of its views: carry built up, payments not completed, and a
# return worked out again without them.
module FundPerformanceMoney
  CARRY = "Estimated Carry"
  # The IRR service is asked once for each: a list of a hundred would keep the user waiting
  MAX_WORKED_OUT = 5
  BASIS = "After fees and costs, before carry."
  # Carry was already taken out of an earlier payment, so the figures are not before all carry
  BASIS_CARRY_PAID = "After fees and costs and the carry already paid out, before carry not yet paid."
  NO_CARRY_ENTRY = "No carry entry is recorded for this date, so nothing can be said about the return after carry."
  CARRY_PER_INVESTOR = "Carry is recorded for each investor here, not for the fund as a whole: see view investors for it."
  # What has built up, and the date of the entry it was read from
  Carry = Struct.new(:cents, :on)

  private

  # @return [Hash{Integer => Carry}] fund id => carry built up, from the entry the calculator reads (the newest on or before the date).
  #   No key when no entry is recorded, which is not the same as no carry
  def fund_carry(days)
    return {} if days.empty?

    entries = AccountEntry.where(fund_id: days.keys, capital_commitment_id: nil, name: CARRY, reporting_date: ..days.values.max).unscope(:order).pluck(:fund_id, :reporting_date, :amount_cents)
    entries.select { |fund_id, on, _| on <= days[fund_id] }.group_by(&:first).transform_values do |list|
      _, on, cents = list.max_by { |entry| entry[1] }
      Carry.new(cents, on)
    end
  end

  # The same for commitments: the newest entry of each, on or before its fund's date
  # @return [Hash{Integer => Carry}] by commitment id
  def investor_carry(days, commitment_ids)
    days.each_with_object({}) do |(fund_id, day), found|
      entries = AccountEntry.where(fund_id:, name: CARRY, cumulative: false, capital_commitment_id: commitment_ids, reporting_date: ..day).unscope(:order)
      # The newest day of each first, then only the entries of those days: not every quarter of every folio
      newest = entries.group(:capital_commitment_id).maximum(:reporting_date)
      next if newest.empty?

      entries.where(reporting_date: newest.values.uniq).pluck(:capital_commitment_id, :reporting_date, :amount_cents)
             .each { |id, on, cents| found[id] = Carry.new(cents, on) if newest[id] == on }
    end
  end

  # What the return leaves out. Payments carry their share of carry once it has been paid
  def basis(fund_id, on)
    @carry_paid_from ||= ::CapitalDistribution.where(fund_id: funds.keys).where("carry_cents > 0").unscope(:order).group(:fund_id).minimum(:distribution_date)
    @carry_paid_from[fund_id]&.<=(on) ? BASIS_CARRY_PAID : BASIS
  end

  # Why there is no carry figure for the fund: none at all, or only investor by investor
  def no_carry_entry(fund_id, on)
    @investor_carry_from ||= AccountEntry.where(fund_id: funds.keys, name: CARRY, cumulative: false).where.not(capital_commitment_id: nil).unscope(:order).group(:fund_id).minimum(:reporting_date)
    @investor_carry_from[fund_id]&.<=(on) ? CARRY_PER_INVESTOR : NO_CARRY_ENTRY
  end

  # An entry from an earlier date is carried forward by the calculator without a word
  def older_carry(carry, on) = ("The carry is the figure of #{day(carry.on)}, not of #{day(on)}: none was recorded since." if carry.on != on)

  # Why a fund has no figures, with the nearest dates that have them
  # @param stored [Array<Date>, nil] the fund's dates / @param on [Date, nil] the date asked for
  def no_returns(stored, on)
    return "No IRR or multiple is stored for this fund." if stored.blank?

    "No returns are stored for #{day(on)}. The nearest dates are #{nearest(stored, on)}."
  end

  def nearest(stored, on) = stored.sort_by { |date| (date - (on || today)).abs }.first(2).sort.map { |date| day(date) }.join(" and ")

  def unit_price_note(fund_id)
    return unless unit_prices[fund_id]

    "It is open-ended and is followed by its unit price: #{unit_prices[fund_id].map { |type, on, cents| "class #{type} #{amount(cents, fund_id)} on #{day(on)}" }.join(', ')}. Do not turn that into an IRR."
  end

  # The newest approved price of each unit class of the open-ended funds
  def unit_prices
    @unit_prices ||= begin
      prices = visible(::FundNav).approved.where(fund_id: funds.keys).unscope(:order)
      newest = prices.group(:fund_id, :unit_type).maximum(:nav_date)
      rows = newest.empty? ? [] : prices.where(nav_date: newest.values.uniq).order(:unit_type).pluck(:fund_id, :unit_type, :nav_date, :nav_per_unit_cents)
      rows.select { |fund_id, type, on, cents| cents && newest[[fund_id, type]] == on }.group_by(&:first).transform_values { |list| list.map { |row| row.drop(1) } }
    end
  end

  # Payments the IRR counts as paid out though nobody has marked them completed, up to each fund's date
  # @return [Array<Array>] [fund id, commitment id, investor, distribution, date, cents]
  def unfinished_payments(days)
    return [] if days.empty?

    paid = visible(::CapitalDistributionPayment).incomplete.joins(:capital_distribution)
    paid = days.group_by(&:last).map { |day, list| paid.where(fund_id: list.map(&:first), payment_date: ..day) }.reduce(:or)
    paid.unscope(:order).pluck(:fund_id, :capital_commitment_id, :investor_name, "capital_distributions.title", :payment_date,
                               Arel.sql("capital_distribution_payments.gross_payable_cents - capital_distribution_payments.reinvestment_with_fees_cents"))
        .reject { |payment| payment.last.to_d.zero? }
  end

  # The IRR with these payments left out. Only a check: CapHive's own figure counts them, and stays the figure
  # @param flows [Array<Hash>] the money of the stored IRR
  # @return [Float, nil] percent; nil when the IRR service gave no answer
  def irr_without(flows, payments)
    return if flows.blank?

    money = XirrCashflow.new
    flows.each { |flow| money << XirrTransaction.new(flow["cents"].to_d, date: flow["date"].to_date, notes: flow["kind"]) }
    payments.each { |payment| money << XirrTransaction.new(-payment.last.to_d, date: payment[4], notes: "not completed") }
    rate = XirrApi.new.xirr(money, "fund_performance_check")
    rate && (rate * 100).round(2)
  rescue *RatioReview::RatioRebuild::SERVICE_ERRORS => e
    Rails.logger.warn { "FundPerformance: IRR service: #{e.class}: #{e.message}" }
    nil
  end

  def percent(value) = value&.to_f&.round(2)
  def times(value) = value&.to_f&.round(2)
  def day(value) = value&.iso8601
  # A part of a whole, in percent
  def share(part, whole) = (percent(part.to_d * 100 / whole) if part && whole&.positive?)
  # The multiple once the carry built up is taken off
  def multiple_after(reading, carry) = (times(reading.multiple - (carry / reading.paid_in)) if carry && reading.multiple && reading.paid_in&.positive?)
end
