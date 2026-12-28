# frozen_string_literal: true

# What was charged, by investor, fund or quarter: the management fee and the tax on it, or another fee by its name (fund_fees, view charged).
class FundFeeCharges < FundFeeView
  # Said when a late joiner's fee is asked for and there is none
  EQUALISATION = " So no catch-up fee is recorded. Interest an investor paid for joining late is a call fee (list_call_fees), and an investor's entry with that name can be its share of what the fund received, not a charge."
  INCOME = "Booked as income: this investor's share of what the fund received, not a charge to it"
  NO_TAX = "No tax on the fee is recorded"
  # Entry types that hold a value or a total as of a day
  BALANCE_TYPES = ["NAV", "Running Total"].freeze
  BALANCE = "Carry is a balance as of a day, not a charge: use view carry."

  def call
    return other_fee if words && !management_fee_by_name?

    @sums = data.fee_rows(period.range, %w[quarter fund].include?(split) ? :reporting_date : :capital_commitment_id)
    rows = send(:"#{split}_rows")
    rows + unknown_rows(data.asked_funds.index_with { |id| data.choice.of(id).unknown }, FEE_NOT_KNOWN) + totals
  end

  private

  # Asked for as "management fee", it is the same question as without a name, and not every name with these words in it
  def management_fee_by_name? = words.match?(/\A\s*(?:management|mgmt|advisory)\s*fees?\s*\z/i)

  # ---- The management fee ----------------------------------------------------------------------------------------------------------------

  # Every folio with an entry, the largest first. One that pays nothing is there with zero: it was not forgotten
  def investor_rows
    @sums.group_by { |fund, _, folio, _| [fund, folio] }.map { |(fund, id), rows| [rows, { **whose(id), fund: fund_name(fund), period: period.words, **charge(rows, fund), note: nil }] }
         .sort_by { |rows, row| [-fee(rows), row[:investor].to_s] }.map(&:last)
  end

  # What each unit class was charged, and how many investors are in it
  def class_rows
    @sums.group_by { |fund, _, folio, _| [fund, data.all_folios[folio]&.unit_class] }.sort_by { |(fund, name), _| [fund_name(fund), name.to_s] }.map do |(fund, name), rows|
      { class: name.presence || "No class", fund: fund_name(fund), period: period.words, **charge(rows, fund), investors: rows.pluck(2).uniq.size, note: nil }
    end
  end

  # Every fund asked about, one with nothing charged too: leaving it out would read as if it were not there
  def fund_rows
    own = @sums.group_by(&:first)
    data.asked_funds.map do |id|
      rows = own.fetch(id, [])
      { fund: fund_name(id), period: period.words, **charge(rows, id), charged_up_to: rows.select { |row| data.fee?(row[1]) }.pluck(2).max, note: fund_note(id) }
    end
  end

  def quarter_rows
    @sums.group_by { |fund, _, day, _| [day.beginning_of_quarter, currency(fund)] }.sort_by { |(quarter, code), _| [quarter, code] }
         .map { |(quarter, _), rows| { period: FundFeePeriod.quarter_words(quarter), fund: rows.map { |row| fund_name(row.first) }.uniq.sort.join("; "), **charge(rows, rows.first.first), note: nil } }
  end

  def whose(id)
    folio = data.all_folios[id]
    { investor: folio&.investor || "A folio you cannot see", folio_id: folio&.folio_id }
  end

  def fee(rows) = rows.select { |row| data.fee?(row[1]) }.sum(&:last)
  def tax(rows) = rows.select { |row| data.tax?(row[1]) }.sum(&:last)

  def charge(rows, fund)
    return { fee_charged: nil, tax_on_fee: nil, fee_with_tax: nil, tax_percent: nil } if rows.empty?

    { fee_charged: amount(fee(rows), fund), tax_on_fee: amount_or_nil(tax(rows), fund), fee_with_tax: amount(fee(rows) + tax(rows), fund), tax_percent: (percent((tax(rows) * 100 / fee(rows)).round(2)) if fee(rows).positive? && tax(rows).positive?) }
  end

  # One for each currency, with what the rows alone do not say
  def totals
    return [nothing] if @sums.empty? && split != "fund"

    notes = split == "fund" ? [] : data.asked_funds.map { |id| (words = fund_note(id)) && "#{fund_name(id)}: #{words}" }
    @sums.group_by { |row| currency(row.first) }.map do |_, rows|
      { row_type: TOTAL, (split == "quarter" ? :period : split.to_sym) => "Total", **(split == "quarter" ? {} : { period: period.words }), **charge(rows, rows.first.first), **mixed_tax(rows), note: sentence(*notes, (named_as(rows) unless notes.any? && data.asked_funds.any? { |id| data.choice.others(id).any? })) }
    end
  end

  # Over a fund that is taxed and one that is not, one percentage would be neither's
  def mixed_tax(rows) = rows.pluck(0).uniq.many? && rows.select { |row| data.tax?(row[1]) }.pluck(0).uniq.size != rows.pluck(0).uniq.size ? { tax_percent: nil } : {}

  def named_as(rows) = "Counted: the folios' entries named #{rows.pluck(1).uniq.sort.join(', ')}, without running totals"
  def nothing = { row_type: TOTAL, split.to_sym => data.asked_funds.any? { |id| data.unknown_fee?(id) } ? "Not known" : "Nothing charged", period: period.words, note: sentence(data.asked_funds.map { |id| "#{fund_name(id)}: #{fund_note(id) || 'nothing charged to this investor'}" }) }

  # What has not been charged in the period, and where the fee stands
  def fund_note(id)
    return FEE_NOT_KNOWN if data.unknown_fee?(id)

    last = data.last_charged(id)
    # Every entry may sit in a run that is left out: that is not a fund that never charged
    return sentence(data.run_note(id, period.range)) || "No management fee has ever been charged in this fund" unless last

    # A period that has not been run is not a period with no fee
    behind = "The last management fee is for the period to #{date(last)}: nothing has been charged after that" if last < period.range.last
    untaxed = NO_TAX unless data.taxed?(id)
    together = "The fee is stored with its tax in it" if data.tax_inside?(id)
    unsure = "The tax is stored under several names and which is right is not known: #{data.choice.of(id).unsure_taxes.join(', ')}" if data.choice.of(id).unsure_taxes.any?
    sentence(own_figure.words(id), names_note(data.choice.of(id).then { |own| own.fees + own.taxes }, data.choice.others(id)), behind, unsure || untaxed, together, data.run_note(id, period.range))
  end

  def own_figure = @own_figure ||= FundFeeOwnFigure.new(data, period)

  # ---- Another fee -----------------------------------------------------------------------------------------------------------------------

  # "Early Redemption Fee": who paid it, how much and when. It need not come from an allocation run
  def other_fee
    raise Refused, "A fee asked for by name is listed by investor: leave out split_by." unless split == "investor"

    names = data.names_like(words)
    raise Refused, BALANCE if names.empty? && data.all_names.any? { |name| name.downcase.include?(words.downcase.strip) && name.match?(FundFeeNames::CARRY_BALANCE) }
    raise Refused, "No entry has #{words.to_json} in its name. Names with a fee in them: #{data.all_names.grep(/fee|load|charge/i).grep_v(FundFeeNames::NOT_A_CHARGE).first(12).join(', ').presence || 'none'}.#{EQUALISATION if words.match?(/catch|equali/i)}" if names.empty?

    rows = data.grouped(charges_only(data.folio_entries(names, period.range)), :capital_commitment_id, :reporting_date)
    return [{ row_type: TOTAL, investor: "Nobody", period: period.words, note: "No investor was charged this in the period" }] if rows.empty?

    income = income_names(names)
    rows.sort_by { |row| [row[3], -row[4]] }.map { |fund, name, id, day, cents| { **whose(id), fund: fund_name(fund), fee: name, fee_charged: amount(cents, fund), charged_on_day: day, period: nil, note: (INCOME if income.include?(name)) } } + other_totals(rows)
  end

  # Entries booked only as income, such as equalisation interest shared out: the investor was given these, not charged them
  def income_names(names)
    types = data.folio_entries(names, period.range).unscope(:order).distinct.pluck(:name, :entry_type).group_by(&:first)
    types.select { |_, list| list.all? { |_, type| type.to_s.match?(/income/i) } }.keys.to_set
  end

  # A balance as of a day must not be added up as if it were charged each time it is dated
  def charges_only(entries) = entries.where("COALESCE(account_entries.entry_type, '') NOT IN (?)", BALANCE_TYPES)

  def other_totals(rows)
    # Entries under two names may be the same money: each name has its own total
    rows.group_by { |row| [currency(row.first), row[1]] }.values.map { |own| { row_type: TOTAL, investor: "Total", fee: (own.first[1] if rows.map(&:second).uniq.many?), fee_charged: amount(own.sum(&:last), own.first.first), period: period.words, note: "#{own.pluck(2).uniq.size} investors' folios" } }
  end
end
