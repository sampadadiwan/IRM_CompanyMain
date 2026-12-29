# frozen_string_literal: true

# What is behind one line of a statement, by name and amount, or which line an entry is on (fund_ledger, view statement with `line`).
class LedgerStatementLine < LedgerView
  MAX_ACCOUNTS = 5
  NO_LINE = "none: no rule places it"
  ON_PURPOSE = "none: left out by a rule"

  # @param set [LedgerStatementSet]
  # @param statement [Hash, nil] the drawn statement to look in; every one of the set when nil
  # @param context [FundLedgerContext, nil] when the ledger counts for the period
  def initialize(user:, fund:, set:, statement:, words:, context:, places:)
    super(user:, fund_id: fund.id)
    @fund = fund
    @set = set
    @statement = statement
    @words = words.to_s.strip
    @ledger = context
    @places = places
  end

  # @return [Hash] summary, rows and a note
  def call
    found = accounts
    return entry_named if found.empty?

    { summary: { lines: found.map { |account| on_statement(account) }, lines_cut: LedgerView.cut(MAX_ACCOUNTS, matching.size) }.compact, **limited(found.flat_map { |account| behind(account) }), note: "What was booked, by name. A name with nothing in the period goes to this line too, when it is booked" }
  end

  private

  attr_reader :set

  def from = set.start_date
  def year_from = @year_from ||= [set.record.fy_start, @ledger&.go_live_date].compact.max

  # ---- The line --------------------------------------------------------------------------------------------------------------------------

  # The accounts of the lines with these words, each once
  def accounts = ::FinancialStatementAccount.where(fund_id: fund.id, id: matching.first(MAX_ACCOUNTS)).order(:id).to_a

  # Their ids, in the order of the statements
  def matching
    @matching ||= matching_ids
  end

  def matching_ids
    rows = (@statement ? [@statement] : set.statements).flat_map { |drawn| drawn["rows"] }.select { |row| row["account_id"] }
    named = rows.select { |row| row["label"].casecmp?(@words) }.presence || rows.select { |row| words_in?(row["label"]) }
    named.pluck("account_id").uniq
  end

  # Every word, whole or without its last s: "investments" is in "Investments – cost"
  def words_in?(label) = @words.downcase.scan(/[[:alnum:]]+/).then { |words| words.any? && words.all? { |word| label.downcase.include?(word.delete_suffix("s")) } }

  def on_statement(account)
    { line: account.name, this_period: sum(set.figure(account.id, "period")), year_to_date: sum(set.figure(account.id, "ytd")), at_end: (sum(set.figure(account.id, "balance")) if account.behaviour == "balance") }.compact
  end

  def behind(account)
    return entries_behind(account) unless @ledger

    moves = LedgerMovements.new(@ledger, account, from: year_from, to: set.end_date, places: @places).all
    rows = moves.group_by { |move| [move.what, move.kind] }.map { |(what, kind), own| line(account, what, kind, own.select { |move| move.day >= from }.sum(0.to_d, &:cents), own.sum(0.to_d, &:cents), own.last.day) }
    rows + nothing_yet(account, rows.pluck(:what)) + rest(account, moves)
  rescue FundMoneyReading::Refused => e
    # The holdings' change in value has no entries: it comes from the valuations
    [line(account, "Change in the value of the companies", "Valuations", set.figure(account.id, "period"), set.figure(account.id, "ytd"), nil).merge(note: e.message)]
  end

  # Names with a rule to this line and nothing booked this year
  def nothing_yet(account, listed)
    @places.behind([account.id], from:, year_from:, to: set.end_date).select { |entry| entry.period.zero? && entry.year.zero? && listed.exclude?(entry.name) }
           .map { |entry| line(account, entry.name, entry.type, 0.to_d, 0.to_d, nil) }
  end

  # What the stored figure has beyond the movements of today: something was changed after it was stored
  def rest(account, moves)
    apart = set.figure(account.id, "period") - moves.select { |move| move.day >= from }.sum(0.to_d, &:cents)
    return [] if apart.abs < ::FinancialStatementCalculator::TOLERANCE_CENTS

    [line(account, "Not in today's records", "Difference", apart, nil, nil).merge(note: "The records changed after these figures were stored")]
  end

  def entries_behind(account)
    sign = account.flip_sign ? -1 : 1
    @places.behind([account.id], from:, year_from:, to: set.end_date).map { |entry| line(account, entry.name, entry.type, entry.period * sign, entry.year * sign, entry.last_on) }
  end

  def line(account, what, kind, period, year, last_on)
    { line: account.name, what:, booked_as: kind, this_period: sum(period), year_to_date: year && sum(year), last_on: }
  end

  # ---- An entry's name instead of a line's -----------------------------------------------------------------------------------------------

  def entry_named
    found = @places.named(@words, from:, year_from:, to: set.end_date)
    raise Refused, "No line of these statements and no entry of the year has the words #{@words}. Lines: #{set.statements.flat_map { |drawn| drawn['rows'] }.select { |row| row['account_id'] }.pluck('label').uniq.join(', ')}." if found.empty?

    names = ::FinancialStatementAccount.where(fund_id: fund.id).pluck(:id, :name).to_h
    rows = found.first(LedgerEntryPlaces::MAX_FOUND).map { |entry| { line: place(entry, names), what: entry.name, booked_as: entry.type, this_period: sum(entry.period), year_to_date: sum(entry.year), last_on: entry.last_on } }
    { summary: { found: "an entry, not a line", entries_cut: LedgerView.cut(LedgerEntryPlaces::MAX_FOUND, found.size) }.compact, rows:, note: ("On no line, so these figures leave it out. Someone has to place it on a line or leave it out by a rule, then regenerate the draft" if rows.any? { |row| row[:line] == NO_LINE }) }.compact
  end

  def place(entry, names)
    rule = @places.rule(entry.type, entry.name)
    return NO_LINE if rule.nil?

    rule.excluded ? ON_PURPOSE : names[rule.financial_statement_account_id]
  end
end
