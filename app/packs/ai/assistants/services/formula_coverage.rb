# frozen_string_literal: true

# View coverage: for a finished period, did every entry reach every investor and every holding, and was every typed cost shared out.
class FormulaCoverage
  MAX_ROWS = 60
  MAX_NAMED = 6
  # Names looked at investor by investor. Beyond it only the counts are given
  MAX_LOOKED_AT = 40
  CLOSING = /closing|ending|net asset value|\bnav\b|capital account/i
  # "Management Fee on NAV" is worked out on a balance and is not one
  NOT_CLOSING = /fee|carry|tax|gst|expense|percent/i

  # Rules that made nothing are listed up to here, first
  MAX_IDLE = 10

  Entry = Struct.new(:name, :type, :investors, :holdings, :made, :made_nil, :cents)

  def initialize(data, period_end: nil, name: nil)
    @data = data
    @period = data.period(period_end)
    @name = name
  end

  def call
    rows = entries
    return nothing_found if rows.empty? && idle.empty?

    shown = rows.sort_by { |entry| [missing_from(entry).positive? ? 0 : 1, place(entry)] }.first(MAX_ROWS)
    { period: data.period_words(@period.dates), period_locked: @period.locked, overall: overall(rows), investors_due: due.size, joined_later: joined_later, rows: idle.first(MAX_IDLE).map { |rule| idle_row(rule) } + shown.map { |entry| row(entry) },
      limited: (true if rows.size > shown.size || idle.size > MAX_IDLE), names_total: rows.size, rules_that_made_nothing: idle.size.nonzero?, costs_not_shared: (not_shared unless @name), costs_not_shared_before: (missed_before unless @name),
      closing_balance: (closing_words unless @name), test_list: test_words, remember: "Reaching everyone does not prove the amounts are right." }.compact
  end

  private

  attr_reader :data

  def book = data.book
  def due = @due ||= data.folios_in(@period)

  # What the period's own runs wrote. Named by run: a fund's whole ledger can be fifty times that
  def written = data.entries(@period.dates).optimizer_hints(FormulaCheckData::BY_RUN).where(allocation_run_id: @period.run_ids)

  # Of those, the ones for investors, running totals and statement lines left out
  def base = written.not_cumulative.where.not(capital_commitment_id: nil)

  # One row for each name: how many investors and holdings it reached, and the total. One read
  def entries
    @entries ||= begin
      found = @name ? base.where(name: @name) : base
      found = found.group(:name, :entry_type).pluck(:name, :entry_type, Arel.sql("COUNT(DISTINCT capital_commitment_id)"), Arel.sql("COUNT(DISTINCT CASE WHEN parent_type IN ('AggregatePortfolioInvestment', 'PortfolioInvestment') THEN parent_id END)"),
                                                    Arel.sql("COUNT(*)"), Arel.sql("SUM(CASE WHEN amount_cents = 0 THEN 1 ELSE 0 END)"), Arel.sql("SUM(amount_cents)")).map { |values| Entry.new(*values) }
      without_others(found)
    end
  end

  # Investors who were not due (joined later, or off the test list) and have entries all the same: counted in, they hide one who was left out
  def without_others(found)
    others = base.where.not(capital_commitment_id: due.map(&:id))
    others = others.where(name: @name) if @name
    extra = others.group(:name, :entry_type).distinct.count(:capital_commitment_id)
    found.each { |entry| entry.investors -= extra.fetch([entry.name, entry.type], 0) }
  end

  # ---- Rules that made nothing -------------------------------------------------------------------------------------------------------------

  # Switched on, there when the period was run, picked by its runs, and without one entry in it
  def idle
    @idle ||= begin
      made = written.where.not(fund_formula_id: nil).distinct.pluck(:fund_formula_id).to_set
      runs = data.runs.select { |run| @period.run_ids.include?(run.id) }
      due_rules = runs.map { |run| data.limit_of(run) }.uniq.flat_map { |limit| book.picked(*limit) }.uniq
      due_rules.reject { |rule| made.include?(rule.id) || rule.value_only? || rule.created_at > @period.touched_at || (@name && book.names_of(rule).none? { |name| name.casecmp?(@name) }) }
    end
  end

  def idle_row(rule)
    why = if rule.shares_typed? && data.typed_rows(@period.dates).none? { |line| (rule.shares_by_type? ? line.type : line.name).casecmp?(rule.name) }
            "nothing of this type or name was typed for the period, so there was nothing to share"
          else
            "check: the rule is on and made no entry at all. It may leave this period out on purpose"
          end
    { entry: rule.name, type: rule.entry_type, investors_reached: "0 of #{due.size}", missing: "everyone", nil_for: nil, entries: 0, total: nil, note: why }
  end

  def place(entry) = book.makers.fetch(entry.name.downcase, []).map { |rule| rule.sequence.to_i }.min || 0
  def missing_from(entry) = [due.size - entry.investors, 0].max

  def overall(rows)
    short = rows.select { |entry| missing_from(entry).positive? }
    who = "all #{due.size} investors"
    nothing = "#{idle.size} #{'rule'.pluralize(idle.size)} that #{idle.one? ? 'is' : 'are'} on made no entry at all: see note" if idle.any?
    return ["no entry was made for any investor", nothing].compact.join("; ") if rows.empty?
    return ["#{rows.one? ? 'the entry' : "all #{rows.size} entries"} reached #{who}", nothing].compact.join("; ") if short.empty?

    ["#{short.size} of #{rows.size} entries did not reach #{who}: see missing for whom, and why_no_allocation_entry for one of them", nothing].compact.join("; ")
  end

  def row(entry)
    { entry: entry.name, type: entry.type, investors_reached: "#{entry.investors} of #{due.size}", missing: missing_names(entry), nil_for: nil_names(entry), entries: entry.made, total: total(entry), **holding_columns(entry), note: note(entry) }
  end

  # A percentage rule stores the percentage itself
  def total(entry) = entry.type == "Percentage" ? "#{entry.cents.to_d.round(2).to_s('F')}%" : data.money(entry.cents)

  # ---- Investors ---------------------------------------------------------------------------------------------------------------------------

  def missing_names(entry)
    return if missing_from(entry).zero?

    ids = reached[[entry.name, entry.type]]
    ids ? FormulaFinding.listed(due.reject { |folio| ids.include?(folio.id) }.map(&:investor), MAX_NAMED) : "#{missing_from(entry)} investors"
  end

  # { name => ids of the investors with an entry } of the names that some lack
  def reached
    @reached ||= begin
      names = entries.select { |entry| missing_from(entry).positive? }.map(&:name).first(MAX_LOOKED_AT)
      names.empty? ? {} : base.where(name: names).distinct.pluck(:name, :entry_type, :capital_commitment_id).group_by { |name, type, _| [name, type] }.transform_values { |rows| rows.to_set(&:last) }
    end
  end

  # { name => ids of those whose entries are all nil }
  def nil_folios
    @nil_folios ||= begin
      # Nil for everyone is said as such
      names = entries.select { |entry| entry.made_nil.to_i.positive? && entry.made_nil.to_i < entry.made }.map(&:name).first(MAX_LOOKED_AT)
      names.empty? ? {} : base.where(name: names).group(:name, :entry_type, :capital_commitment_id).having("SUM(CASE WHEN amount_cents <> 0 THEN 1 ELSE 0 END) = 0").pluck(:name, :entry_type, :capital_commitment_id).group_by { |name, type, _| [name, type] }.transform_values { |rows| rows.map(&:last) }
    end
  end

  def nil_names(entry)
    return "everyone" if entry.made_nil.to_i == entry.made

    ids = nil_folios[[entry.name, entry.type]]
    ids && FormulaFinding.listed(ids.filter_map { |id| folio(id)&.investor }, MAX_NAMED)
  end

  def folio(id) = (@by_id ||= data.folios.index_by(&:id))[id]

  # Nil because the class is charged nothing is not a mistake
  def note(entry)
    ids = nil_folios[[entry.name, entry.type]]
    return if ids.blank?

    classes = ids.filter_map { |id| folio(id)&.unit_class }.uniq
    free = classes.select { |name| data.classes[name]&.first(2)&.any? { |rate| rate.to_d.zero? } }
    return "nil, not missing: the reason is not recorded" if free.size < classes.size

    "nil, not missing: #{free.map { |name| "#{name} is charged #{rate_words(name)}" }.to_sentence}"
  end

  def rate_words(name)
    fee, carry, sponsor = data.classes[name]
    [("0% fee" if fee.to_d.zero?), ("0% carry" if carry.to_d.zero?)].compact.join(" and ") + (sponsor ? " (the sponsor's class)" : "")
  end

  def joined_later
    names = data.folios.select { |one| one.joined.nil? || one.joined > @period.to }.map { |one| "#{one.investor} (#{one.joined ? "joined #{data.date(one.joined)}" : 'no commitment date'})" }
    names.any? ? "not in this period, and rightly so: #{FormulaFinding.listed(names, MAX_NAMED)}" : nil
  end

  # ---- Holdings ----------------------------------------------------------------------------------------------------------------------------

  def holding_columns(entry)
    # An entry kept for each purchase has more of them than holdings
    return {} unless entry.holdings.to_i.positive? && by_holding.key?(entry.name)

    nil_ones = by_holding[entry.name].select { |_, cents| cents.to_d.zero? }.map(&:first)
    missed = holdings.keys - by_holding[entry.name].map(&:first)
    { holdings_reached: "#{by_holding[entry.name].size} of #{holdings.size}", holdings_missing: names_of(missed), holdings_nil: names_of(nil_ones, why: true) }
  end

  # { name => [[holding id, cents]] }
  def by_holding
    @by_holding ||= begin
      names = entries.select { |entry| entry.holdings.to_i.positive? }.map(&:name).first(MAX_LOOKED_AT)
      names.empty? ? {} : base.where(name: names, parent_type: "AggregatePortfolioInvestment").group(:name, :parent_id).sum(:amount_cents).group_by { |(name, _), _| name }.transform_values { |rows| rows.map { |(_, id), cents| [id, cents] } }
    end
  end

  # Holding id => [company, units left on the last day, converted into something else]
  def holdings
    @holdings ||= begin
      bought = data.visible(PortfolioInvestment).where(fund_id: data.fund.id, investment_date: ..@period.to).unscope(:order).group(:aggregate_portfolio_investment_id, :portfolio_company_name)
                   .pluck(:aggregate_portfolio_investment_id, :portfolio_company_name, Arel.sql("SUM(quantity)"))
      converted = StockConversion.where(fund_id: data.fund.id, conversion_date: ..@period.to).joins(:from_portfolio_investment).distinct.pluck("portfolio_investments.aggregate_portfolio_investment_id")
      bought.to_h { |id, company, units| [id, [company, units.to_d, converted.include?(id)]] }
    end
  end

  def names_of(ids, why: false)
    FormulaFinding.listed(ids.map do |id|
      company, units, converted = holdings[id]
      reason = units.to_d.positive? ? "valued at nil" : "sold"
      reason = "converted" if converted
      why ? "#{company || 'a holding'} (#{reason})" : (company || "a holding")
    end, MAX_NAMED)
  end

  # ---- Costs and the closing balance -------------------------------------------------------------------------------------------------------

  def not_shared
    return "no rule of this fund shares out typed costs" if book.running.none?(&:shares_typed?)

    lines = data.missed(@period)
    left_out = data.left_out(@period)
    said = lines.first(MAX_NAMED).map { |line| "#{line.name}, #{data.money(line.cents)}, on #{data.date(line.last)}: typed as #{line.type}, #{why_missed(line)}, so no investor's balance includes it" }
    said << "and #{lines.size - said.size} more" if lines.size > said.size
    said << "none: every cost and income typed for the period was shared" if lines.empty?
    said << "taken for balances or period totals of other entries, not costs, and not looked at: #{FormulaFinding.listed(left_out, MAX_NAMED)}" if left_out.any?
    said
  end

  def why_missed(line) = line.late ? "which a rule shares, and no investor has a share of it: probably typed after the run" : "which no rule shares"

  # By type and name only: whether each earlier one was typed after its run is in the coverage of its own period
  def missed_before
    return if book.running.none?(&:shares_typed?)

    seen = data.missed(@period).map { |line| [line.type, line.name] }
    before = data.unshared(data.typed).reject { |line| seen.include?([line.type, line.name]) && line.times == 1 }
    found = before.empty? ? "no other type of cost was missed since #{data.date(data.typed_from)}" : "also typed at another time and shared by no rule: #{FormulaFinding.listed(before.map(&:name), MAX_NAMED)}"
    "#{found}; #{data.typed_before_words}"
  end

  def closing_words
    makers = book.running.select { |rule| rule.name.match?(CLOSING) && !rule.name.match?(NOT_CLOSING) }
    makers.any? ? "made by #{FormulaFinding.listed(makers.map(&:name), 3)}" : "no rule of this fund makes a closing balance"
  end

  def test_words = ("the fund is limited to #{data.test_list.size} test investors: the others are not counted as missing" if data.test_list.any?)

  def nothing_found
    said = @name ? "no investor has an entry named #{@name} for #{data.period_words(@period.dates)}: ask why_no_allocation_entry" : "the runs of #{data.period_words(@period.dates)} left no entries for investors: a later run may have replaced them"
    { period: data.period_words(@period.dates), overall: said, rows: [], closing_balance: closing_words }
  end
end
