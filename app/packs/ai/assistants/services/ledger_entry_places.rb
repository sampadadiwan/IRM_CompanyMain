# frozen_string_literal: true

# Which line of a fund's statements each of its own account entries goes to, by the fund's saved rules, for fund_ledger and get_statement_checks:
# what is behind a line, and what lands on no line, by name.
#
# The same rules as FinancialStatementCalculator#map_pairs: a rule for the exact name beats the rule for any name of a type, and a name kept as a
# running total counts by its latest value. account_entries is only ever summed in SQL, for one fund, between two dates.
class LedgerEntryPlaces
  # entry_type and name of an entry, what it came to in the period, over the year to date, and its last day
  Amount = Struct.new(:type, :name, :period, :year, :last_on)
  MAX_FOUND = 20

  # @param since [Date] nothing dated before it counts: the ledger's start, or long ago for a fund with no ledger
  def initialize(fund, since: nil)
    @fund = fund
    @since = since || FundFeePeriod::START
  end

  # For one period's statements: a ledger that started after the period began has no part in them (as FundLedgerContext.for)
  # @param setting [FundLedgerSetting, nil]
  def self.for_period(fund, setting, start_date) = new(fund, since: (setting.go_live_date if setting&.active? && start_date >= setting.go_live_date))

  # The rule an entry falls under, nil when there is none
  def rule(type, name) = rules.first[[type, name]] || rules.last[type]

  # Entries up to a day that no rule takes, as Lock counts them: something in the period, or still in the balance
  # @return [Array<Amount>] year is the balance here
  def unplaced(from:, to:)
    amounts(entries, from:, year_from: @since, to:).select { |amount| rule(amount.type, amount.name).nil? && !(amount.period.zero? && amount.year.zero?) }
  end

  # What feeds these accounts. A name with a rule and no entry in the year is listed too, at nothing
  def behind(account_ids, from:, year_from:, to:)
    own = (rules.first.values + rules.last.values).select { |rule| !rule.excluded && account_ids.include?(rule.financial_statement_account_id) }
    return [] if own.empty?

    found = amounts(entries.where(entry_type: own.map(&:entry_type).uniq), from:, year_from:, to:).select { |amount| own.include?(rule(amount.type, amount.name)) }
    named = found.map { |amount| [amount.type, amount.name] }
    found + own.reject { |rule| rule.name.blank? || named.include?([rule.entry_type, rule.name]) }.map { |rule| Amount.new(rule.entry_type, rule.name, 0.to_d, 0.to_d, nil) }
  end

  # The fund's own entries with these words in their name
  def named(words, from:, year_from:, to:)
    amounts(entries.where("account_entries.name LIKE ?", "%#{ActiveRecord::Base.sanitize_sql_like(words)}%"), from:, year_from:, to:)
  end

  # [entry type, name] => [[day, value]], oldest first, of the running totals of these types
  def running_totals(types, to:) = types.empty? ? {} : running_totals_in(entries.where(entry_type: types), to)

  # [rules by exact type and name, rules by type for any name]
  def rules
    @rules ||= begin
      any, exact = ::FinancialStatementMappingRule.where(fund_id: @fund.id).to_a.partition { |rule| rule.name.blank? }
      [exact.index_by { |rule| [rule.entry_type, rule.name] }, any.index_by(&:entry_type)]
    end
  end

  private

  # The fund's own entries: not the investors' shares, and not the statements' own lines
  def entries
    ::AccountEntry.where(fund_id: @fund.id, capital_commitment_id: nil, reporting_date: FundFeePeriod::START..).where.not(entry_type: FinancialStatementCalculator::FS_ENTRY_TYPE).unscope(:order)
  end

  # Sums by name in SQL. A running total is never summed: it is what it stood at, less what it stood at before
  def amounts(scope, from:, year_from:, to:)
    first = [year_from, @since].max
    totals = running_totals_in(scope, to)
    summed = scope.where(cumulative: [false, nil], reporting_date: first..to).group(:entry_type, :name)
                  .pluck(:entry_type, :name, in_period(from), Arel.sql("SUM(account_entries.amount_cents)"), Arel.sql("MAX(account_entries.reporting_date)"))
                  .reject { |type, name, *| totals.key?([type, name]) }
                  .map { |type, name, period, year, last_on| Amount.new(type, name, period.to_d, year.to_d, last_on&.to_date) }
    summed + totals.map { |(type, name), steps| Amount.new(type, name, moved(steps, from, to), moved(steps, first, to), steps.last.first) }
  end

  def running_totals_in(scope, to)
    # Only the latest value before each of the three days is needed, but a fund's own running totals are a handful a quarter
    scope.where(cumulative: true, reporting_date: ..to).group(:entry_type, :name, :reporting_date).sum(:amount_cents)
         .group_by { |(type, name, _), _| [type, name] }.transform_values { |list| list.map { |(_, _, day), cents| [day.to_date, cents.to_d] }.sort }
  end

  def in_period(from)
    column = ::AccountEntry.arel_table
    Arel::Nodes::Sum.new([Arel::Nodes::Case.new.when(column[:reporting_date].gteq(from)).then(column[:amount_cents]).else(0)])
  end

  def moved(steps, from, to) = at(steps, to) - at(steps, from - 1)
  def at(steps, day) = steps.rfind { |on, _| on <= day }&.last.to_d
end
