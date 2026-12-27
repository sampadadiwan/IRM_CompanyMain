# frozen_string_literal: true

# Each side letter fee term beside what its investor was charged, and each promise of equal treatment beside the terms given to others
# (fund_fees, view check).
#
# Nothing here is a refund that is due: a term nobody has reviewed is not in force, the start day is taken from the commitment's own date as the
# letter names a year only, and the quarter it starts in is counted whole. So every difference is "about", and the row says what was assumed.
class FundFeeLetterChecks < FundFeeView
  NOT_SEEN = "Side letters were not looked at: they are not switched on, or not open to you"
  NOT_PLAIN = "The term does not plainly give a yearly management fee, or sets a condition, so it is shown and not compared"
  NO_CHECK_YET = "not_reviewed"

  # @param charges [Array] the period's fee entries, as FundFeeChecks reads them
  def initialize(data, period, charges:)
    super(data, period)
    @charges = charges
    @letters = FundFeeLetters.new(data)
  end

  def rows
    return [{ fund: nil, fee_check: "Side letter", result: NOT_SEEN, period: period.words }] unless @letters.seen?

    @letters.asked.map { |term| term.equal_treatment? ? equal_row(term) : fee_row(term) }
  end

  private

  def base(term, check) = { fund: fund_name(term.folio.fund_id), fee_check: check, investor: term.folio.investor, period: period.words, term: term.title, in_force: term.in_force }
  def class_rate(folio) = data.unit_class(folio)&.fee.to_d
  # Only a rate below the class's own is a reduction
  def lower?(term) = term.rate && term.rate < class_rate(term.folio)
  # The part of the fee the lower rate takes off
  def cut(folio, rate) = (class_rate(folio) - rate) / class_rate(folio)

  # ---- A fee term ------------------------------------------------------------------------------------------------------------------------

  def fee_row(term)
    return base(term, "Side letter fee").merge(result: "not compared", note: FEE_NOT_KNOWN) if data.unknown_fee?(term.folio.fund_id)
    return base(term, "Side letter fee").merge(result: "not compared", note: NOT_PLAIN) unless lower?(term) && term.starts_on

    return base(term, "Side letter fee").merge(result: "not compared", note: FundFeeChecks::TAX_INSIDE) if own(term, period.range).any? { |row| data.fee_with_tax?(row[1]) }

    fund = term.folio.fund_id
    charged = fees(term, period.range).sum(&:last)
    extra, extra_tax = excess(term, [period.range.first, term.starts_on].max..period.range.last)
    base(term, "Side letter fee").merge(
      result: extra.positive? ? "charged at the class rate of #{percent(class_rate(term.folio))}, not #{percent(term.rate)}" : result_without_difference(term, charged),
      charged: amount(charged, fund), at_the_letters_rate: amount(charged - extra, fund), about_difference: amount_or_nil(extra, fund), about_difference_with_tax: amount_or_nil(extra + extra_tax, fund),
      **since_start(term), note: fee_note(term)
    )
  end

  # What is charged now already follows the letter, or the term had not started
  def result_without_difference(term, charged)
    return "nothing was charged in this period" if charged.zero?

    term.starts_on > period.range.last ? "the lower rate would start on #{date(term.starts_on)}, after this period" : "nothing was charged above the letter's rate"
  end

  # The same over all the time since the term would have started
  def since_start(term)
    fund = term.folio.fund_id
    extra, extra_tax = excess(term, term.starts_on..today)
    return {} unless extra.positive?

    { about_difference_since_it_started: amount(extra, fund), about_difference_since_it_started_with_tax: amount(extra + extra_tax, fund), counted_from: term.starts_on, counted_to: fees(term, term.starts_on..today).pluck(3).max }
  end

  # The investor's own entries, the fee's and its tax's, in these dates
  def own(term, dates) = history.select { |_, _, folio, day, _| folio == term.folio.id && dates.cover?(day) }
  def fees(term, dates) = own(term, dates).select { |row| data.fee?(row[1]) }

  # What the lower rate would have taken off the fee, and off the tax of the same days. Only entries charged at the class rate: one already at a
  # lower rate has had its reduction
  def excess(term, dates)
    return [0.to_d, 0.to_d] if dates.first > dates.last

    full = fees(term, dates).select { |row| full_rate?(term.folio, row) }
    days = full.pluck(3)
    taxes = own(term, dates).select { |row| data.tax?(row[1]) && days.include?(row[3]) }
    [full, taxes].map { |rows| rows.sum(&:last) * cut(term.folio, term.rate) }
  end

  # A quarter's fee at the class rate or more. Where the fund's rule is not a quarter of the rate on the commitment there is nothing to test it by
  def full_rate?(folio, row)
    return true unless data.fee_rules[folio.fund_id].to_s[FundFeeChecks::PARTS, 1] == "4" && data.fee_rules[folio.fund_id].to_s.include?("committed_amount")

    row.last >= (data.commitment_on(folio, row[3]) * class_rate(folio) / 400) - FundFeeChecks::ROUNDING_CENTS
  end

  # Every management fee, and the tax on it, charged to the investors who have a lower rate in their letter: one query, a few folios
  def history
    @history ||= begin
      ids = @letters.terms.select { |term| lower?(term) }.map { |term| term.folio.id }.uniq
      names = data.charge_names
      from = @letters.terms.filter_map { |term| term.starts_on if lower?(term) }.min
      ids.empty? || names.empty? ? [] : data.fee_rows(nil, :capital_commitment_id, :reporting_date, entries: data.period_entries(names, [from, period.range.first].compact.min..today).where(capital_commitment_id: ids))
    end
  end

  def fee_note(term)
    start = if term.from_year then "The letter gives the year and not the day: #{date(term.starts_on)} is assumed, counted from the commitment's date, and the quarter it falls in is counted whole"
            else "Counted from the commitment's date, as the term names no start"
            end
    sentence(("The term is waiting for review, so this is not a refund that is due" unless term.approved?), start)
  end

  # ---- Equal treatment -------------------------------------------------------------------------------------------------------------------

  # A lower rate given to another investor of the same fund, set beside this one's size: many of these promises cover smaller investors only
  def equal_row(term)
    better = @letters.terms.select { |other| lower?(other) && other.folio.fund_id == term.folio.fund_id && other.folio.id != term.folio.id }.min_by(&:rate)
    row = base(term, "Equal treatment").merge(commitment: amount(term.folio.cents, term.folio.fund_id), checked_in_caphive: checked_words(term))
    return row.merge(result: "no better fee given to another investor is recorded") unless better && better.rate < class_rate(term.folio)

    smaller = better.folio.cents.to_d < term.folio.cents.to_d
    row.merge(result: equal_result(better, smaller), other_investor: better.folio.investor, other_commitment: amount(better.folio.cents, better.folio.fund_id),
              other_investors_rate: percent(better.rate), **quarterly_cost(term, better), note: equal_note(better, smaller))
  end

  def equal_result(better, smaller)
    return "the better fee was given to an investor who is not smaller: read the promise to see if it applies" unless smaller

    better.approved? ? "the lower fee given to a smaller investor would have to be offered" : "the lower fee given to a smaller investor would have to be offered once that term is confirmed"
  end

  # What one quarter less would be, from the latest quarter charged to this investor
  def quarterly_cost(term, better)
    charged = @charges.select { |row| row[2] == term.folio.id }
    last = charged.select { |row| data.fee?(row[1]) }.pluck(3).max
    return {} if last.nil? || charged.any? { |row| data.fee_with_tax?(row[1]) }

    # Fee, then tax, of the same quarter
    less, less_tax = charged.select { |row| row[3].beginning_of_quarter == last.beginning_of_quarter }.partition { |row| data.fee?(row[1]) }.map { |rows| rows.sum(&:last) * cut(term.folio, better.rate) }
    { about_less_a_quarter: amount(less, term.folio.fund_id), about_less_a_quarter_with_tax: amount(less + less_tax, term.folio.fund_id) }
  end

  def checked_words(term) = term.mfn_review.to_s == NO_CHECK_YET ? "not yet" : term.mfn_review.to_s.humanize(capitalize: false)

  def equal_note(better, smaller)
    sentence(("#{better.folio.investor}'s term is waiting for review, not in force yet" unless better.approved?), ("Smaller by commitment to this fund" if smaller), "Whether the promise applies is for the letter's own words")
  end
end
