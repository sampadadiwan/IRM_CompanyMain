# frozen_string_literal: true

# Does what was charged agree with what was agreed (fund_fees, view check)? A row for each check of each fund: the fee against the class rate, a
# folio that joined part way, the tax, bills not shared out, runs not locked, and each side letter fee term (FundFeeLetterChecks).
#
# The stored entries are set beside the rate; no fee is worked out again by the engine's rules. A rate can only be compared where the fund's rule
# takes a plain part of the yearly rate of the commitment: anything else is said to be not compared, never passed.
class FundFeeChecks < FundFeeView
  MAX_NAMES = 5
  # Less than a unit of currency is rounding
  ROUNDING_CENTS = 100
  TAX_INSIDE = "The fee is stored with its tax in it, so neither can be compared by itself"
  # "management_fee / 4": how many times a year the rule charges
  PARTS = %r{management_fee\s*/\s*(\d+)}
  # A rule with a condition, days or an exception in it is more than a rate times a commitment
  NOT_PLAIN = /\bif\b|\?|days|date|max|min\b/i

  def call
    rows = data.asked_funds.flat_map { |id| fund_rows(id) }
    # First, or "agrees with the class rate" would be read as the whole answer
    FundFeeLetterChecks.new(data, period, charges:).rows + rows
  end

  private

  # [fund, name, folio id, day, cents] of the management fee and its tax in the period
  def charges
    @charges ||= data.fee_rows(period.range, :capital_commitment_id, :reporting_date)
  end

  def fees(id) = charges.select { |row| row.first == id && data.fee?(row[1]) }
  def taxes(id) = charges.select { |row| row.first == id && data.tax?(row[1]) }

  def fund_rows(id)
    return [row(id, "Fee charged", "not compared", note: FEE_NOT_KNOWN)] if data.unknown_fee?(id)
    return [row(id, "Fee charged", "nothing was charged in this period", note: last_note(id)), *own_figure_row(id)] if fees(id).empty?

    [*own_figure_row(id), rate_row(id), *part_quarter_rows(id), tax_row(id), (bills_row(id) unless data.narrowed?), locked_row(id), unfinished_row(id)].compact
  end

  def row(id, check, result, **rest) = { fund: fund_name(id), fee_check: check, result:, investor: nil, period: period.words, **rest }
  def last_note(id) = (last = data.last_charged(id)) && "The last management fee is for the period to #{date(last)}"

  # The entries counted against the figure the fund keeps for the whole period itself, and the names left out
  def own_figure_row(id)
    figure = FundFeeOwnFigure.new(data, period)
    names = names_note(data.choice.of(id).then { |own| own.fees + own.taxes }, data.choice.others(id))
    return [] unless figure.of(id) || names

    result = figure.of(id).nil? ? "not compared" : { true => "agrees", false => "differs" }[figure.of(id).agrees?]
    [row(id, "Fee against the fund's own figure for the period", result, note: sentence(figure.words(id), names))]
  end

  # ---- The class rate --------------------------------------------------------------------------------------------------------------------

  def rate_row(id)
    parts = parts_a_year(id)
    return row(id, "Fee against the class rate", "not compared", charged: amount(fees(id).sum(&:last), id), note: TAX_INSIDE) if tax_inside?(id)
    return row(id, "Fee against the class rate", "not compared", charged: amount(fees(id).sum(&:last), id), note: "The fund's rule is not a plain part of the yearly rate on the commitment, so it can't be compared here") unless parts

    wrong = fees(id).select { |_, _, folio, day, cents| (cents - expected(folio, day, parts)).abs > ROUNDING_CENTS }
    result = wrong.empty? ? "agrees: every fee is the class rate on the commitment of that day" : "differs for #{wrong.pluck(2).uniq.size} of #{fees(id).pluck(2).uniq.size} folios"
    row(id, "Fee against the class rate", result, charged: amount(fees(id).sum(&:last), id), expected: amount(fees(id).sum { |entry| expected(entry[2], entry[3], parts) }, id), note: names_of(wrong))
  end

  def tax_inside?(id) = fees(id).any? { |entry| data.fee_with_tax?(entry[1]) }

  # 4 when the rule charges a quarter of the yearly rate of the commitment; nil when the rule says more than that, or cannot be seen
  def parts_a_year(id)
    rule = data.fee_rules[id].to_s
    rule[PARTS, 1]&.to_i if rule.include?("committed_amount") && !rule.match?(NOT_PLAIN)
  end

  def expected(folio_id, day, parts)
    folio = data.all_folios[folio_id]
    unit = folio && data.unit_class(folio)
    unit ? data.commitment_on(folio, day) * unit.fee / 100 / parts : 0.to_d
  end

  def names_of(rows)
    names = rows.filter_map { |row| data.all_folios[row[2]]&.investor }.uniq
    return if names.empty?

    "#{names.first(MAX_NAMES).join(', ')}#{" and #{names.size - MAX_NAMES} more" if names.size > MAX_NAMES}"
  end

  # ---- Joined part way through -----------------------------------------------------------------------------------------------------------

  # A folio that joined inside a quarter and was charged all of it, with what the days alone would come to
  def part_quarter_rows(id)
    return [] if parts_a_year(id) != 4 || tax_inside?(id)

    joined = fees(id).select { |_, _, folio, day, cents| cents.positive? && (on = data.all_folios[folio]&.joined) && on > day.beginning_of_quarter && on <= day && (cents - expected(folio, day, 4)).abs <= ROUNDING_CENTS }
    joined.group_by { |row| [data.all_folios[row[2]].joined, row[3]] }.map do |(on, day), rows|
      quarter = day.all_quarter
      held = (quarter.last - on).to_i + 1
      whole = (quarter.last - quarter.first).to_i + 1
      row(id, "Joined part way through a quarter", "a full quarter was charged: the rule takes a quarter of the yearly rate, not the days", charged: amount(rows.sum(&:last), id),
                                                                                                                                            about_by_days: amount(rows.sum(&:last) * held / whole, id),
                                                                                                                                            note: "#{names_of(rows)}. Joined on #{date(on)}: #{held} of the quarter's #{whole} days. The amount by days is a comparison, not what is owed")
    end
  end

  # ---- Tax, bills and runs ---------------------------------------------------------------------------------------------------------------

  def tax_row(id)
    return row(id, "Tax on the fee", "not compared", note: TAX_INSIDE) if tax_inside?(id)
    return row(id, "Tax on the fee", "no tax is recorded on the fee", charged: amount(fees(id).sum(&:last), id), note: "Whether tax should apply is for the firm's tax adviser") if taxes(id).empty?

    shares = taxed_shares(id)
    result = shares.one? ? "#{percent(shares.first)} on every fee" : "not the same on every fee: #{shares.first(MAX_NAMES).map { |share| percent(share) }.join(', ')}"
    row(id, "Tax on the fee", result, charged: amount(taxes(id).sum(&:last), id))
  end

  # The different percentages, to a hundredth, over folios and days
  def taxed_shares(id)
    tax = taxes(id).group_by { |entry| entry.values_at(2, 3) }.transform_values { |list| list.sum(&:last) }
    fees(id).group_by { |entry| entry.values_at(2, 3) }.filter_map { |key, list| (fee = list.sum(&:last)).positive? && (tax.fetch(key, 0) * 100 / fee).round(2) }.uniq
  end

  def bills_row(id)
    left = unshared.select { |bill| bill[:fund_id] == id }
    return if left.empty?

    row(id, "Fund bills shared with the investors", "#{left.size} not shared, or not in full", charged: amount(left.sum { |bill| bill[:left] }, id), note: left.first(MAX_NAMES).map { |bill| "#{bill[:name]} of #{date(bill[:day])}" }.join("; "))
  end

  def unshared = @unshared ||= FundFeeBills.new(data, period.range).unshared

  # An unlocked run can still be made again, and its figures change
  def locked_row(id)
    days = fees(id).pluck(3).uniq
    open = data.runs.newest.select { |run| run.fund_id == id && days.include?(run.to) && !run.locked }.map(&:to).uniq.sort
    return if open.empty?

    row(id, "Runs locked", "not locked yet", note: "To #{open.last(MAX_NAMES).map { |day| date(day) }.join(', ')}. A run that is not locked can still be made again and its figures change")
  end

  def unfinished_row(id)
    notes = data.run_note(id, period.range)
    row(id, "Runs behind these figures", "read with care", note: sentence(notes)) if notes.any?
  end
end
