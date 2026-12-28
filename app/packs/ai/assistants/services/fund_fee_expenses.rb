# frozen_string_literal: true

# What a fund spent besides the management fee, by head, quarter or investor, and what of it was not shared with the investors (fund_fees, view
# expenses). The fund's bills are the amounts; the investors' shares are shown beside them and never added to them.
class FundFeeExpenses < FundFeeView
  NOTHING = "No fund bill is recorded for this"
  NOT_SHARED = "Not shared with the investors"
  INCOME = "income"
  MAX_INCOME = 10
  INCOME_NOTE = "Income people entered in the fund's own books in these dates. It is not a bill and is in no total of them. Gains on investments are not in it"
  NO_DEAL = "Which deal a broken deal cost was for is not recorded"

  def call
    @bills = FundFeeBills.new(data, period.range, words:)
    return [{ row_type: TOTAL, expense: "Nothing", period: period.words, note: sentence(NOTHING, "A fee charged straight to investors is in view charged") }] if @bills.all.empty?
    return investor_rows + totals(shared: true) if split == "investor"

    rows = split == "quarter" ? quarter_rows : head_rows
    rows + totals + (words || data.narrowed? ? [] : management_fee + income_rows)
  end

  private

  # The largest first
  def head_rows
    @bills.all.group_by { |bill| bill.values_at(:fund_id, :name, :kind) }.sort_by { |(fund, *), own| [fund_name(fund), -own.sum { |bill| bill[:cents] }] }.map do |(fund, name, kind), own|
      left = own.sum { |bill| bill[:left] }
      { expense: name, fund: fund_name(fund), **figures(own, fund), bills: own.size, dates: own.map { |bill| date(bill[:day]) }.last(4).join(", "), note: (left_note(kind, own) if left.nonzero?) }
    end
  end

  def quarter_rows
    @bills.all.group_by { |bill| [bill[:day].beginning_of_quarter, bill[:fund_id]] }.sort_by { |(quarter, fund), _| [quarter, fund_name(fund)] }
          .map { |(quarter, fund), own| { period: FundFeePeriod.quarter_words(quarter), fund: fund_name(fund), **figures(own, fund), expense: own.pluck(:name).uniq.join("; "), note: nil } }
  end

  def figures(own, fund)
    { fund_bill: amount(own.sum { |bill| bill[:cents] }, fund), shared_with_investors: amount(own.sum { |bill| bill[:shared] }, fund), not_shared: amount_or_nil(own.sum { |bill| bill[:left] }, fund) }
  end

  # Why a head was missed: no run has reached its day, or its type is not the one the other bills have
  def left_note(kind, own)
    fund = own.first[:fund_id]
    run_to = data.runs.last_day(fund)
    return "#{NOT_SHARED}: no allocation run has reached #{date(own.last[:day])} yet" if run_to.nil? || own.last[:day] > run_to

    usual = @bills.all.select { |bill| bill[:fund_id] == fund && bill[:shared].nonzero? }.pluck(:kind).uniq - [kind]
    sentence(NOT_SHARED, ("It was entered under the type #{kind.to_json}, and the bills that were shared are under #{usual.map(&:to_json).join(', ')}" if usual.any?))
  end

  # Who bore it: each folio's own shares
  def investor_rows
    funds_of = @bills.all.reject { |bill| words.nil? && @bills.fee_bill?(bill[:fund_id], bill[:name]) }.to_h { |bill| [bill[:id], bill[:fund_id]] }
    # (a management fee entered as a bill is not among the bills: its shares are the fee)
    own = @bills.by_folio.select { |bill, folio, _| funds_of.key?(bill) && (!data.narrowed? || folios.key?(folio)) }
    whole = own.group_by { |bill, *| funds_of[bill] }.transform_values { |rows| rows.sum(&:last) }
    own.group_by { |bill, folio, _| [funds_of[bill], folio] }.sort_by { |_, rows| -rows.sum(&:last) }.map do |(fund, id), rows|
      folio = data.all_folios[id]
      { investor: folio&.investor || "A folio you cannot see", folio_id: folio&.folio_id, fund: fund_name(fund), investors_share: amount(rows.sum(&:last), fund),
        share_percent: (percent((rows.sum(&:last) * 100 / whole[fund]).round(2)) if whole[fund].positive? && !data.narrowed?), sponsors_own_class: (folio && data.unit_class(folio)&.sponsor ? "yes" : nil), note: nil }
    end
  end

  def totals(shared: false)
    @bills.all.group_by { |bill| currency(bill[:fund_id]) }.values.map do |own|
      named = shared ? { investor: "The fund's bills" } : { expense: "Total" }
      { row_type: TOTAL, **named, **figures(own, own.first[:fund_id]), period: period.words, note: sentence("The fund's bills, without the management fee", left_out_note, (own.pluck(:name).uniq.join(", ") if shared),
                                                                                                            ("Billed on #{own.map { |bill| date(bill[:day]) }.uniq.last(4).join(', ')}" if shared), (shared_how if shared), (NO_DEAL if own.any? { |bill| bill[:name].to_s.match?(/broken deal/i) }),
                                                                                                            "The investors' shares are the same money and are not added") }
    end
  end

  # Said only when it is so: each folio's part of the cost is its part of the commitments, to a tenth of a percent
  def shared_how
    return if data.narrowed?

    parts = @bills.by_folio.group_by { |_, folio, _| folio }.transform_values { |rows| rows.sum(&:last) }
    folios = data.all_folios.values_at(*parts.keys)
    return if parts.size < 2 || folios.any?(&:nil?) || folios.map(&:fund_id).uniq.many? || folios.sum { |folio| folio.cents.to_d }.zero?

    whole = parts.values.sum
    committed = folios.sum { |folio| folio.cents.to_d }
    same = folios.all? { |folio| ((parts[folio.id] / whole) - (folio.cents.to_d / committed)).abs < 0.001 }
    "Shared by commitment among #{folios.map(&:investor).uniq.size} investors#{', the sponsor included' if folios.any? { |folio| data.unit_class(folio)&.sponsor }}" if same && whole.positive?
  end

  # "Does the interest cover the costs?": what came in, beside the bills and the fee, with the shares worked out from the full amounts
  def income_rows
    fees = data.fee_rows(period.range, :reporting_date).group_by { |row| currency(row.first) }.transform_values { |rows| rows.sum(&:last) }
    unsure = data.asked_funds.any? { |id| data.unknown_fee?(id) }
    @bills.income.group_by { |fund, *| currency(fund) }.flat_map do |money, own|
      whole = own.sum { |row| row[2] }
      bills = @bills.all.select { |bill| currency(bill[:fund_id]) == money }.sum { |bill| bill[:cents] }
      # Where it is not known which entry is the fee, no share is given with it
      with_fee = bills + fees.fetch(money, 0) if fees[money] && !unsure
      own.sort_by { |row| -row[2] }.first(MAX_INCOME).map { |fund, name, cents, day| { row_type: INCOME, expense: name, fund: fund_name(fund), income: amount(cents, fund), entered_up_to: date(day), period: period.words } } +
        [{ row_type: INCOME, expense: "All income entered", income: amount(whole, own.first.first), bills_percent_of_income: share_of(bills, whole), bills_and_fee_percent_of_income: with_fee && share_of(with_fee, whole), period: period.words, entered_up_to: date(own.map(&:last).max), note: INCOME_NOTE }]
    end
  end

  def share_of(part, whole) = (percent((part * 100 / whole).round(1)) if whole.positive?)

  def left_out_note = ("Not counted, as they may be the same bills again: #{@bills.left_out.first(FundFeeChoice::MAX_NAMES).join(', ')}" if @bills.left_out.any?)

  # Kept apart from the bills: it comes from the allocation runs
  def management_fee
    unsure = unknown_rows(data.asked_funds.index_with { |id| data.choice.of(id).unknown }, FEE_NOT_KNOWN)
    unsure + data.fee_rows(period.range, :reporting_date).group_by { |row| currency(row.first) }.values.map do |rows|
      { row_type: TOTAL, expense: "Management fee with its tax", fee_with_tax: amount(rows.sum(&:last), rows.first.first), period: period.words, note: "Charged by the allocation runs. Not in the total of the bills" }
    end
  end
end
