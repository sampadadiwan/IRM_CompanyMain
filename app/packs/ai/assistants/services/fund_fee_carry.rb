# frozen_string_literal: true

# The carry the allocation runs have built up, as stored, and whether any was paid (fund_fees, view carry).
#
# Carry is a balance as at a day: quarters are never added. How far a fund is past its hurdle and what carry would be if a value changed are not
# stored, so they are not answered here and the note says so: nothing is worked out in their place.
class FundFeeCarry < FundFeeView
  ESTIMATE = "An estimate on the values of that day, not money received"
  BEFORE_CARRY = "The fund's XIRR, TVPI and RVPI are after fees and expenses, and before carry"
  NOT_STORED = "The hurdle is a yearly rate. The hurdle in money, the profit it is set against, and carry at other values are not stored, so they can't be given here"
  NOT_SPLIT = "Only one total is recorded: it is not split into realised and unrealised carry. Never say that realised carry is zero, or work a split out"
  SPLIT_NAME = /realis|realiz/i
  NONE = "No carry figure is recorded"
  # Quarter by quarter: how far back for several funds together, and for one fund alone. 15 months of one fund were read as all of it, and two falls in
  # its first year were denied (Dec 28, 2026)
  MONTHS_BACK = 15
  MONTHS_BACK_ONE_FUND = 120
  CUT = "Earlier quarters are not listed here: say so, or ask for one fund alone"
  NOT_CARRY = "The class pays 0% carry, so this stored amount can't be its carry: do not call it that, ask the firm what the entry holds"
  NAMES_NOT_KNOWN = "Carry is stored under several names, steps of one calculation or copies, and which is the manager's carry is not known: never add them or pick one, ask the firm"
  WHOLE = "The whole fund"
  FUND_ONLY = "Carry is recorded for the whole fund only, not for each investor"

  def call
    rows = send(:"#{split}_rows")
    rows += unknown_rows(unknown, NAMES_NOT_KNOWN) + unknown_rows(unknown_own, sentence(NAMES_NOT_KNOWN, FUND_ONLY), entries: data.method(:of_fund))
    split == "investor" ? rows + totals : rows
  end

  private

  # One name for each fund, or nil when it is not known which
  def names = @names ||= FundFeeCarryNames.new(data)
  def carry_names = @carry_names ||= data.asked_funds.index_with { |id| names.of(id) }

  def unknown = @unknown ||= data.asked_funds.index_with { |id| names.unknown(id) }.compact_blank
  # Of these, the funds that keep them for the whole fund only
  def unknown_own = data.narrowed? ? {} : unknown.except(*data.last_days(unknown, period.range.last, entries: data.method(:folio_entries)).keys)

  # fund id => the last day the folios asked about have carry stored on, up to the period's end, however long ago
  def last_days = @last_days ||= last_days_of(data.method(:folio_entries)).merge(own_days)

  # The same, of funds that keep one carry figure for the whole fund and none for the folios
  def own_days = @own_days ||= data.narrowed? ? {} : last_days_of(data.method(:of_fund)).except(*last_days_of(data.method(:folio_entries)).keys)

  def last_days_of(entries) = (@last_days_of ||= {})[entries.name] ||= data.last_days(carry_names.compact.transform_values { |name| [name] }, period.range.last, entries:)

  # [fund, name, folio (none for the fund's own), day, cents]: of the last day, or for quarter by quarter of the months before it
  def balances
    @balances ||= last_days.empty? ? [] : (folio_balances + own_balances).select { |fund, name, _, day, _| carry_names[fund]&.casecmp?(name) && last_days[fund] && dates_of(fund).cover?(day) }
  end

  def dates_of(fund) = split == "quarter" ? [period.range.first, last_days[fund].months_ago(months_back)].max..last_days[fund] : last_days[fund]..last_days[fund]
  def months_back = last_days.one? ? MONTHS_BACK_ONE_FUND : MONTHS_BACK
  # Only the days wanted are read, not all between one fund's last day and another's
  def dates = split == "quarter" ? last_days.keys.map { |fund| dates_of(fund).first }.min..last_days.values.max : last_days.values.uniq

  # A quarter needs the fund's sum of each day only: added up in SQL, one row a day and not one a folio
  def folio_balances
    entries = data.folio_entries(carry_names.values.compact.uniq, dates)
    rows = split == "quarter" ? data.grouped(entries, :reporting_date).map { |fund, name, day, cents| [fund, name, nil, day, cents] } : data.grouped(entries, :capital_commitment_id, :reporting_date)
    rows.reject { |row| own_days.key?(row.first) }
  end

  # The total may be stored twice for a day, marked running and not: one is taken
  def own_balances
    return [] if own_days.empty?

    data.grouped(data.of_fund(carry_names.values.compact.uniq, dates).where(fund_id: own_days.keys), :reporting_date, :cumulative).group_by { |row| row.first(3) }
        .map { |(fund, name, day), rows| [fund, name, nil, day, (rows.find { |row| row[3] } || rows.first).last] }
  end

  def at_last_day = @at_last_day ||= balances.select { |fund, _, _, day, _| last_days[fund] == day }

  # ---- Rows ------------------------------------------------------------------------------------------------------------------------------

  def investor_rows
    at_last_day.sort_by { |row| -row.last }.map do |fund, _, id, day, cents|
      folio = data.all_folios[id]
      unit = folio && data.unit_class(folio)
      { investor: id ? folio&.investor || "A folio you cannot see" : WHOLE, folio_id: folio&.folio_id, fund: fund_name(fund), carry_built_up: amount(cents, fund), as_at: day, carry_percent: percent(unit&.carry), hurdle_percent_a_year: percent(unit&.hurdle),
        note: id ? carry_note(unit, cents) : FUND_ONLY }
    end
  end

  def carry_note(unit, cents)
    # An amount on a folio that pays none is another figure of the waterfall under that name
    return cents.zero? ? "Pays no carry" : NOT_CARRY if unit&.carry&.zero?

    "No carry has built up on this folio" if cents.zero?
  end

  def fund_rows
    data.asked_funds.map do |id|
      own = at_last_day.select { |row| row.first == id }
      { fund: fund_name(id), carry_built_up: (amount(own.sum(&:last), id) if own.any?), as_at: last_days[id], **rates(id), carry_paid_out: paid_amount(id), note: own.empty? ? none_words(id) : sentence(zero_rate_note(own), ESTIMATE, names_note([names.of(id)], names.others(id)), (FUND_ONLY if own_days.key?(id)), paid_words(id), BEFORE_CARRY, not_split([id]), NOT_STORED) }
    end
  end

  # A total that holds amounts of folios that pay none is not the carry
  def zero_rate_note(rows)
    odd = rows.select { |row| row.last.nonzero? && (folio = data.all_folios[row[2]]) && data.unit_class(folio)&.carry&.zero? }
    "#{odd.size} of the folios pay 0% carry and still have an amount, so this stored figure can't be the manager's carry as it stands: say so first" if odd.any?
  end

  def none_words(id) = unknown.key?(id) ? NAMES_NOT_KNOWN : NONE

  # The balance at the last day of each quarter, and how it moved. Never added up
  def quarter_rows
    balances.group_by(&:first).sort_by { |fund, _| fund_name(fund) }.flat_map do |fund, own|
      ends = own.group_by { |row| row[3].beginning_of_quarter }.sort.map { |_, rows| rows.pluck(3).max.then { |day| [day, rows.select { |row| row[3] == day }.sum(&:last)] } }
      ends.each_with_index.map do |(day, cents), index|
        { period: FundFeePeriod.quarter_words(day), fund: fund_name(fund), carry_built_up: amount(cents, fund), as_at: day, change_since_quarter_before: (amount(cents - ends[index - 1].last, fund) if index.positive?), note: (sentence("Balances: never add the quarters", falls_words(ends), (CUT if cut?(fund, ends))) if index == ends.size - 1) }
      end
    end.presence || [{ row_type: TOTAL, period: period.words, note: unknown.any? ? NAMES_NOT_KNOWN : NONE }]
  end

  # "Has it ever gone down?" answered over the quarters listed
  def falls_words(ends)
    fell = ends.each_cons(2).select { |before, after| after.last < before.last }.map { |_, after| FundFeePeriod.quarter_words(after.first) }
    fell.any? ? "It fell in #{fell.to_sentence}" : ("It did not fall in any quarter listed" if ends.size > 1)
  end

  # The first quarter listed is the first one looked at, so there may be older ones
  def cut?(fund, ends) = dates_of(fund).first > period.range.first && ends.first.first.beginning_of_quarter <= dates_of(fund).first.next_quarter.beginning_of_quarter

  def totals
    return [{ row_type: TOTAL, investor: "Not known", period: period.words, note: NAMES_NOT_KNOWN }] if at_last_day.empty? && unknown.any?
    return [{ row_type: TOTAL, investor: "Nothing", period: period.words, note: data.narrowed? ? sentence("No carry figure is recorded for this investor", "The fund may keep one figure for the whole fund") : NONE }] if at_last_day.empty?

    at_last_day.group_by { |row| currency(row.first) }.values.map do |own|
      ids = own.map(&:first).uniq
      { row_type: TOTAL, investor: "Total", carry_built_up: amount(own.sum(&:last), ids.first), as_at: own.pluck(3).max, note: sentence(zero_rate_note(own), ESTIMATE, *ids.map { |id| names_note([names.of(id)], names.others(id)) }, *ids.map { |id| paid_words(id) }, BEFORE_CARRY, not_split(ids), NOT_STORED) }
    end
  end

  # Said unless one of the funds keeps a carry figure under such a name
  def not_split(ids) = (NOT_SPLIT if ids.none? { |id| data.names.fetch(id, []).any? { |name| name.match?(FundFeeNames::CARRY) && name.match?(SPLIT_NAME) } })

  # The rates of the classes that pay carry
  def rates(id)
    paying = data.unit_classes.values.select { |unit| unit.fund_id == id && unit.carry.positive? }
    { carry_percent: paying.map { |unit| percent(unit.carry) }.uniq.join(", ").presence, hurdle_percent_a_year: paying.filter_map { |unit| percent(unit.hurdle) }.uniq.join(", ").presence }
  end

  # ---- Paid out --------------------------------------------------------------------------------------------------------------------------

  # fund id => [how many distributions were paid, the carry on them]
  def distributions
    @distributions ||= data.visible(::CapitalDistribution).where(fund_id: funds.keys, approved: true).unscope(:order).group(:fund_id).pluck(:fund_id, Arel.sql("COUNT(*)"), Arel.sql("SUM(carry_cents)")).to_h { |fund, count, cents| [fund, [count, cents.to_d]] }
  end

  # fund id => { name => cents }, of entries that say carry was paid. They are the fund's own entries or the folios', never both added
  def paid_entries
    @paid_entries ||= begin
      own = data.asked_funds.flat_map { |id| names.paid(id) }.uniq
      own.empty? ? {} : data.grouped(data.period_entries(own, FundFeePeriod::START..period.range.last).where(capital_commitment_id: nil)).group_by(&:first).transform_values { |rows| rows.to_h { |row| row.last(2) } }
    end
  end

  # Under several names it may be one payment written twice: not added
  def paid_twice?(id) = paid_entries.fetch(id, {}).size > 1

  def paid_cents(id) = [distributions.fetch(id, [0, 0]).last.to_d, (paid_twice?(id) ? 0 : paid_entries.fetch(id, {}).values.sum).to_d].max
  def paid_amount(id) = amount_or_nil(paid_cents(id), id)

  def paid_words(id)
    return "#{fund_name(id)}: entries under several names say carry was paid (#{paid_entries[id].keys.join(', ')}); which is the payment is not known" if paid_twice?(id)
    return "Carry has been paid out of #{fund_name(id)}" if paid_cents(id).positive?

    count = distributions.fetch(id, [0]).first
    "#{fund_name(id)}: no carry is recorded as paid#{", on any of its #{count} approved distributions or in its entries" if count.positive?}"
  end
end
