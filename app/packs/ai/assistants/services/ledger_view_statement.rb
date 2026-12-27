# frozen_string_literal: true

# One financial statement for one period, from its stored figures (fund_ledger, view statement): its lines beside the period before and last year,
# the totals people ask for, and with a line what is behind it.
#
# A comparison is always another stored set. Where there is none it is left out and said to be missing: the app's own screen works it out anew from
# today's entries, and for a fund's first year that gave a column of nothing against a minus capital (seen Dec 27, 2026).
class LedgerViewStatement < LedgerView
  # Changes first: a "statement of changes in net assets" is not the balance sheet
  KINDS = { "changes_in_capital" => /statement of change|changes?[ _]in|capital|roll/i, "balance_sheet" => /balance|net assets|position/i, "profit_and_loss" => /profit|loss|p\s*&\s*l|income statement|operations/i }.freeze
  TRIAL_BALANCE = /trial/i
  CASH_FLOW = /cash/i
  AT_DATE = "at_date"

  def call
    { **about(set), statement: (drawn&.fetch("name") if asked[:statement] || !asked[:line]), **answer }.compact
  end

  private

  def answer
    # Before the line: a line of a statement that is not there is not looked for in the others
    return missing unless drawn || (asked[:line] && !asked[:statement])
    return line_answer if asked[:line]

    figures = LedgerStatementTotals.new(current, before, drawn["column_style"] == AT_DATE ? year_end : last_year, accounts, jobs, method(:sum))
    at_date? ? { columns: at_date_columns, summary: figures.at_date.merge(on_no_line), rows: at_date_rows, note: notes } : { columns: period_columns, summary: figures.for_period.merge(on_no_line), rows: period_rows, note: notes }
  end

  def line_answer
    found = LedgerStatementLine.new(user: @user, fund:, set: current, statement: (drawn if asked[:statement]), words: asked[:line], context: ledger, places:).call
    found.merge(summary: found[:summary].merge(on_no_line), note: [found[:note], about(set)[:note]].compact.join(". "))
  end

  # ---- Which statement -------------------------------------------------------------------------------------------------------------------

  # nil when the fund has no such statement. By kind or name first, then by the words people use
  def drawn
    return @drawn if defined?(@drawn)

    wanted = asked[:statement].presence || "balance_sheet"
    named = current.statements.find { |one| one["name"].casecmp?(wanted) } || current.statement(wanted)
    kind = KINDS.find { |_, words| wanted.match?(words) }&.first unless wanted.match?(CASH_FLOW)
    raise Refused, "The trial balance is view balances." if named.nil? && wanted.match?(TRIAL_BALANCE)

    @drawn = named || (kind && current.statement(kind)) || current.statements.find { |one| one["name"].downcase.include?(wanted.downcase.tr("_", " ")) }
  end

  # A statement that is not there is answered with those that are, never with one put together
  def missing
    name = (asked[:statement].presence || "balance_sheet").tr("_", " ")
    bank = jobs["bank"]
    { summary: { asked_for: name, exists: "no", bank_at_start: (sum(current.figure(bank, "opening")) if bank), bank_at_end: (sum(current.figure(bank, "balance")) if bank) }.compact,
      rows: current.statements.map { |one| { name: one["name"] } }, note: "#{fund.name} has no #{name.delete_suffix(' statement')} statement. Say so, and never put one together from other figures. Money in and out of the bank is view movements" }
  end

  # ---- The sets --------------------------------------------------------------------------------------------------------------------------

  def set = @set ||= chosen_set
  def accounts = @accounts ||= ::FinancialStatementAccount.where(fund_id: fund.id).index_by(&:id)
  # "bank" => account id, for the accounts with a job in the ledger
  def jobs = @jobs ||= ::FundLedgerSystemAccount.where(fund_id: fund.id).pluck(:kind, :financial_statement_account_id).to_h
  def ledger = (context if setting&.active? && set.start_date >= setting.go_live_date)
  def places = @places ||= LedgerEntryPlaces.new(fund, since: ledger&.go_live_date)

  # The four sets an answer can need, in one read: this one, the period before it, the last year end and the same day a year ago
  def loaded
    @loaded ||= begin
      days = [set.start_date - 1, set.fy_start - 1, set.end_date.prev_year]
      wanted = all_sets.select { |one| days.include?(one.end_date) && %w[ready locked].include?(one.state) }
      sets(columns: ::FinancialStatement.column_names).where(id: [set.id, *wanted.map(&:id)]).includes(:statements_allocation_run, :fund).map { |record| LedgerStatementSet.new(record, accounts) }
    end
  end

  def current = @current ||= loaded.find { |one| one.record.id == set.id }
  # Of two sets that end on one day (a quarter and its year), the one as long as this one
  def ending(day) = loaded.select { |one| one.end_date == day }.min_by { |one| ((one.end_date - one.start_date) - (set.end_date - set.start_date)).abs }
  def before = ending(set.start_date - 1)
  def year_end = ending(set.fy_start - 1)
  def last_year = ending(set.end_date.prev_year)

  # ---- Lines -----------------------------------------------------------------------------------------------------------------------------

  def at_date? = drawn["column_style"] == AT_DATE

  def at_date_columns
    { at_end: "on #{date(set.end_date)} (#{state(set)})", at_start: before ? "on #{dated(before)}" : "no statements stored for #{date(set.start_date - 1)}", at_last_year_end: year_end ? "on #{dated(year_end)}" : "no statements stored for #{date(set.fy_start - 1)}" }
  end

  def period_columns
    { this_period: "#{date(set.start_date)} to #{date(set.end_date)} (#{state(set)})", period_before: before ? "#{date(before.start_date)} to #{dated(before)}" : "no statements stored for the period to #{date(set.start_date - 1)}",
      year_to_date: "#{date(set.fy_start)} to #{date(set.end_date)}", same_time_last_year: last_year ? "year to date on #{dated(last_year)}" : "no statements stored for #{date(set.end_date.prev_year)}" }
  end

  def dated(one) = "#{date(one.end_date)} (#{state(one.record)}#{', changed since it was locked' if one.record.drifted?})"

  def at_date_rows
    lines do |key, row|
      now = row["values"]["balance"]&.to_d
      start = before&.value(drawn["name"], key, "balance")
      year = year_end&.value(drawn["name"], key, "balance")
      { at_end: now, at_start: start, change_in_period: less(now, start), at_last_year_end: year, change_since_year_end: less(now, year) }
    end
  end

  def period_rows
    lines do |key, row|
      year = row["values"]["ytd"]&.to_d
      last = last_year&.value(drawn["name"], key, "ytd")
      { this_period: row["values"]["period"]&.to_d, period_before: before&.value(drawn["name"], key, "period"), year_to_date: year, same_time_last_year: last, change_on_last_year: less(year, last) }
    end
  end

  # The statement's own order. A heading names the lines under it; a line with nothing in any column is left out
  def lines
    part = nil
    LedgerStatementSet.keyed(drawn["rows"]).filter_map do |key, row|
      next (part = row["label"]) && nil if row["row_type"] == "heading"

      cents = yield(key, row)
      next if cents.values.compact.all?(&:zero?)

      { part:, line: row["label"], line_or_total: row["row_type"] == "account" ? "line" : "total", **cents.transform_values { |value| value && sum(value) } }
    end
  end

  def less(now, earlier) = now && earlier && (now - earlier)

  # ---- Beside the lines ------------------------------------------------------------------------------------------------------------------

  # Entries of a draft that no line has: its figures leave them out
  def on_no_line
    return {} if set.unmapped_count.to_i.zero?

    found = places.unplaced(from: set.start_date, to: set.end_date)
    { left_out_of_these_figures: found.first(LedgerEntryPlaces::MAX_FOUND).map { |entry| { entry: entry.name, amount: sum(entry.period.zero? ? entry.year : entry.period), dated: entry.last_on } }, left_out_cut: LedgerView.cut(LedgerEntryPlaces::MAX_FOUND, found.size) }.compact
  end

  def notes
    [("A draft: say so with every figure" unless set.locked?), (NOT_AUDITED if set.locked?), "Costs and what is owed are shown as minus, as on the statement; a change above zero there is less cost or less owed",
     "Never add the period and the year to date: one is inside the other", ("Some entries are on no line, so these figures leave them out" if set.unmapped_count.to_i.positive?)].compact.join(". ")
  end
end
