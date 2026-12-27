# frozen_string_literal: true

# The account entries behind a capital account, for the whole fund or for some folios (investor_positions, view capital_account).
#
# account_entries is the largest table: every read names the fund, the entry names and the dates, amounts are added up in SQL, and the wide
# columns are never read. An amount is stored more than once, so each read takes one copy only:
#   the fund's own entry, or the folios'       never both
#   the period's entry, or a running total     the running total only where there is nothing else
#   the accounting copy, or the reporting one  the reporting copy only where there is nothing else
#   one entry type, or another                 one name under two types is the same figure twice
#   the folio's entry, or one for each company the companies' only where the folio has none of its own
class CapitalAccountEntries
  # What an entry of one company hangs on
  COMPANY_PARENTS = AllocationReview::RunFacts::INVESTMENT_PARENTS
  VALUE = /\b(?:fmv|fair value|market value)\b/i
  COST = /\bcost\b/i
  # An entry of the period: names => their type, and the three sums
  Flow = Struct.new(:name, :type, :quarter, :year, :start)

  # @param data [FundFeeData] of one fund
  # @param folio_ids [Array<Integer>, nil] nil for the whole fund
  def initialize(data, folio_ids)
    @data = data
    @folio_ids = folio_ids
    @fund_id = data.funds.keys.first
  end

  # The fund's entry names, without the statements' own lines
  def names = @names ||= @data.names.fetch(@fund_id, []).reject { |name| CapitalAccountNames.statement?(name) }

  # What is stored for a day, as it stands on that day
  # @return [Hash{Array(String, Date) => BigDecimal}] [name, day] => cents
  def on_days(entry_names, days)
    return {} if entry_names.empty? || days.empty?

    rows = of_those(entries(entry_names, days)).group(:name, :reporting_date, :cumulative, :rule_for, Arel.sql("account_entries.capital_commitment_id IS NULL"), :entry_type, Arel.sql(OF_A_COMPANY)).sum(:amount_cents)
    rows.group_by { |(name, day, *), _| [name, day.to_date] }.transform_values do |copies|
      taken = best(copies)
      entry_types[taken.first.first.downcase] ||= taken.first[5]
      taken.last.to_d
    end
  end
  OF_A_COMPANY = "CASE WHEN account_entries.parent_type IN (#{COMPANY_PARENTS.map { |type| "'#{type}'" }.join(', ')}) THEN 1 ELSE 0 END".freeze

  # name, in small letters => the type of the copy that on_days took
  def entry_types = @entry_types ||= {}

  # Which of these names the fund has an entry under on which of these days, whoever's it is: an account without one then has nothing of it
  # @return [Set<Array(String, Date)>] the names in small letters
  def kept_on(entry_names, days)
    return Set.new if entry_names.empty? || days.empty?

    entries(entry_names, days).distinct.pluck(:name, :reporting_date).to_set { |name, day| [name.downcase, day.to_date] }
  end

  # The names of a balance, plain ones first and then those of a period ("Quarterly Closing Balance of Capital"), each from the shortest: "Closing
  # Balance of Capital" and not that of one class
  # @param kind [Symbol] :opening, :closing or :carry / @param bases [Array<Symbol, nil>] the periods looked for, in order
  def balance_names(kind, bases = [nil, :quarter, :year, :start])
    names.select { |name| CapitalAccountNames.kind(name) == kind && bases.include?(CapitalAccountNames.split(name).first) }
         .sort_by { |name| [bases.index(CapitalAccountNames.split(name).first), name.size, name] }
  end

  # The one with an entry on a day: a firm that renamed its balance keeps the old name in the ledger. The account's own first
  def balance_name(kind, day, bases = [nil, :quarter, :year, :start])
    list = balance_names(kind, bases)
    return if day.nil? || list.empty?

    @balances_kept ||= {}
    @balances_kept.fetch([kind, day, bases]) { |key| @balances_kept[key] = ((first_kept(of_those(entries(list, [day])), list) if @folio_ids) || first_kept(entries(list, [day]), list)) }
  end

  def first_kept(rows, list)
    found = rows.distinct.pluck(:name).to_set(&:downcase)
    list.find { |name| found.include?(name.downcase) }
  end
  private :first_kept

  def closing_on?(day) = balance_name(:closing, day).present?

  # The same for each folio
  # @return [Hash{Array(Integer, Date) => BigDecimal}] [folio id, day] => cents
  def by_folio(name, days)
    rows = entries([name], days).where.not(capital_commitment_id: nil).where(cumulative: false).group(:capital_commitment_id, :reporting_date, :rule_for, :entry_type, Arel.sql(OF_A_COMPANY)).sum(:amount_cents)
    rows.group_by { |(id, day, *), _| [id, day.to_date] }.transform_values { |copies| copies.min_by { |(_, _, rule, type, part), _| copy_rank(rule, type, part) }.last.to_d }
  end

  # The entries of the folios that may be added up over quarters: costs, income and "Change in ..." entries, each over the three periods
  # @param spans [Hash{Symbol => Range<Date>}] :quarter, :year, :start
  # @param kinds [Array<Symbol>, nil] only entries of these kinds, by their words or their type; nil for whatever these names are
  # @return [Array<Flow>]
  def flows(entry_names, spans, kinds: nil)
    names = entry_names.reject { |name| CapitalAccountNames.split(name).first || CapitalAccountNames.on_a_date?(name) }
    return [] if names.empty? || kinds == []

    sums = %i[quarter year].map { |span| Arel.sql("SUM(CASE WHEN account_entries.reporting_date >= #{quoted(spans[span].first)} THEN account_entries.amount_cents ELSE 0 END)") }
    rows = of_kinds(@data.period_entries(names, spans[:start]).where.not(capital_commitment_id: nil).then { |found| @folio_ids ? found.where(capital_commitment_id: @folio_ids) : found }, names, kinds)
           .group(:name, :entry_type, :rule_for).pluck(:name, :entry_type, :rule_for, *sums, Arel.sql("SUM(account_entries.amount_cents)"))
    accounting = rows.reject { |row| reporting?(row[2]) }.to_set(&:first)
    rows.reject { |row| reporting?(row[2]) && accounting.include?(row.first) }.map { |name, type, _, *cents| Flow.new(name, type, *cents.map(&:to_d)) }
        .select { |flow| CapitalAccountNames.adds_up?(flow.name, flow.type) }
        # One name under two types with the same three sums is one figure
        .sort_by { |flow| [reporting?(flow.type) ? 1 : 0, flow.type.to_s] }.uniq { |flow| [flow.name.downcase, *PERIOD_SUMS.map { |span| flow.public_send(span).round }] }.sort_by { |flow| flow.name.downcase }
  end
  PERIOD_SUMS = %i[quarter year start].freeze

  # Costs and income are known by the type of the entry, gains and fees by its name: the rest of a large ledger is not read
  def of_kinds(rows, names, kinds)
    return rows unless kinds

    known = names.select { |name| kinds.include?(CapitalAccountNames.kind(name)) }
    words = [(CapitalAccountNames::COST_TYPE if kinds.include?(:cost)), (CapitalAccountNames::INCOME_TYPE if kinds.include?(:income))].compact
    rows.where(name: known).or(rows.where(entry_type: types.select { |type| words.any? { |word| type.match?(word) } }))
  end
  private :of_kinds

  # Of some costs, what these folios carried of everybody's, day by day
  # @return [Array<Array(Date, BigDecimal, BigDecimal)>] day, theirs, everybody's
  def shares(entry_names, dates)
    return [] if entry_names.empty? || @folio_ids.nil?

    own = "SUM(CASE WHEN account_entries.capital_commitment_id IN (#{@folio_ids.map(&:to_i).join(',')}) THEN account_entries.amount_cents ELSE 0 END)"
    @data.period_entries(entry_names, dates).where.not(capital_commitment_id: nil).group(:reporting_date).pluck(:reporting_date, Arel.sql(own), Arel.sql("SUM(account_entries.amount_cents)"))
         .map { |day, mine, all| [day.to_date, mine.to_d, all.to_d] }.sort_by(&:first)
  end

  # ---- Kept for each company -------------------------------------------------------------------------------------------------------------

  # The names a fund keeps a company's cost and value under; nil when it does not keep them
  # (No look at the parents here: a name kept for the whole portfolio only gives no company rows, and is passed over below)
  def company_names
    @company_names ||= [VALUE, COST].map do |words|
      like = names.select { |name| name.match?(words) && CapitalAccountNames.split(name).first.nil? && !name.match?(/\bopening\b|\bchange in\b|\bsold\b|\breali[sz]ed\b/i) }
      like.sort_by { |name| [name.match?(/\bcompany\b/i) ? 0 : 1, name.size, name] }.first(MAX_COMPANY_NAMES)
    end
  end
  MAX_COMPANY_NAMES = 5

  # @return [Hash{Symbol => Hash}] :value and :cost => { [parent type, parent id, day] => cents }, with the names they were read under
  def companies(days)
    wanted = company_names
    return { value: {}, cost: {}, names: [] } if wanted.any?(&:empty?)

    rows = entries(wanted.flatten.uniq, days).where(parent_type: COMPANY_PARENTS, cumulative: false).where.not(capital_commitment_id: nil)
                                             .then { |found| @folio_ids ? found.where(capital_commitment_id: @folio_ids) : found }
                                             .group(:name, :parent_type, :parent_id, :reporting_date, :entry_type, :rule_for).sum(:amount_cents)
    by_name = one_type_each(rows).group_by { |(name, *), _| name.downcase }
    # The first name that is kept for each company: two of them would be the same money twice
    used = wanted.map { |list| list.find { |name| by_name.key?(name.downcase) } }
    return { value: {}, cost: {}, names: [] } if used.any?(&:nil?)

    value, cost = used.map { |name| by_name[name.downcase].to_h { |(_, type, id, day), cents| [[type, id, day.to_date], cents.to_d] } }
    { value:, cost:, names: used }
  end

  # Of a name kept for the companies under two types, the one with the most entries
  def one_type_each(rows)
    rows.group_by { |(name, *), _| name.downcase }.values.flat_map do |own|
      own.group_by { |key, _| key.last(2) }.max_by { |(type, rule), list| [list.size, reporting?(rule) || reporting?(type) ? 0 : 1, type.to_s] }.last
    end
  end
  private :one_type_each

  # The last day a closing balance is stored for, for a fund whose entries were uploaded and never run
  def last_closing(upto) = (entries(balance_names(:closing), FundFeePeriod::START..upto).maximum(:reporting_date)&.to_date if balance_names(:closing).any?)

  # ---- Rules, read and never run -----------------------------------------------------------------------------------------------------------

  # Whether all of these figures were worked out by a rule in the run to that day
  def rules_of?(*figures, day) = facts(day) && figures.all? { |name| name && facts(day).formula_for(name) }

  # Whether one figure's rule reads another, directly or through others
  def built_from?(name, other, day)
    producers = AllocationReview::RootCauses.producers(facts(day))
    first, wanted = [name, other].map { |figure| facts(day).formula_for(figure).id }
    seen = [first].to_set
    queue = [first]
    while (id = queue.shift)
      producers[id].each { |read| queue << read if seen.add?(read) }
    end
    seen.include?(wanted)
  end

  private

  # The types the fund's entries have: one skip along the (fund, type, date) index
  def types = @types ||= ::AccountEntry.unscoped.where(fund_id: @fund_id).where.not(entry_type: nil).group(:fund_id, :entry_type).maximum(:reporting_date).keys.map { |_, type| type.to_s }

  # What the run to a day read
  def facts(day)
    (@facts ||= {}).fetch(day) do
      last = @data.runs.all.select { |run| run.finished? && run.to == day }.max_by(&:id)
      @facts[day] = last && AllocationReview::RunFacts.new(::AllocationRun.find(last.id))
    end
  end

  def entries(entry_names, days) = @data.live_entries(entry_names, days)
  def of_those(found) = @folio_ids ? found.where(capital_commitment_id: @folio_ids) : found
  def reporting?(rule) = rule.to_s.casecmp?("reporting")
  def quoted(value) = ::AccountEntry.connection.quote(value)

  # One of the copies of a figure on a day. A name with its period in it, or read on a date, is stored once for the fund and once for each folio:
  # the fund's own is taken. Of any other the folios' come first, as the fund's total is marked a running total
  def best(copies)
    copies.min_by do |(name, _, running, rule, whole, type, part), _|
      running = ActiveModel::Type::Boolean.new.cast(running)
      whole = ActiveModel::Type::Boolean.new.cast(whole)
      # The folios' running total of a plain name adds up old balances: the last thing to read
      [!whole && running ? 1 : 0, CapitalAccountNames.split(name).first && !whole ? 1 : 0, running ? 1 : 0, *copy_rank(rule, type, part)]
    end
  end

  def copy_rank(rule, type, part) = [reporting?(rule) ? 1 : 0, part.to_i, reporting?(type) ? 1 : 0, type.to_s]
end
