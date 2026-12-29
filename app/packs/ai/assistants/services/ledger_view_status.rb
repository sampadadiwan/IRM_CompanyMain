# frozen_string_literal: true

# Which funds keep a ledger and how far their statements are (fund_ledger, view status); for one fund, each period, who locked it, whether anything
# changed since, and what is left before the period asked about can be locked.
class LedgerViewStatus < LedgerView
  def call = @fund_id ? one_fund : every_fund

  private

  # ---- Every fund ------------------------------------------------------------------------------------------------------------------------

  def every_fund
    check_funds
    open = visible(::Fund).where(id: funds.keys).includes(:entity).order(:name).select { |record| ledger_open?(record) }
    raise Refused, "There is no fund here whose ledger you can see." if open.empty?

    ids = open.map(&:id)
    since = ::FundLedgerSetting.where(fund_id: ids, enabled: true).pluck(:fund_id, :go_live_date).to_h
    kinds = ::FinancialStatementDefinition.where(fund_id: ids).unscope(:order).order(:id).pluck(:fund_id, :name).group_by(&:first).transform_values { |rows| rows.map(&:last).join(", ") }
    { period_end: wanted.exclude?("latest") ? day(wanted) : wanted, **limited(open.map { |record| fund_row(record.id, since[record.id], kinds[record.id], sets_of(ids)[record.id].to_a) }), note: notes }.compact
  end

  # fund id => its sets, newest first
  def sets_of(ids)
    @sets_of ||= if statements_open?
                   visible(::FinancialStatement).where(fund_id: ids).select(*LIST_COLUMNS.call - %w[drift_lines]).includes(:statements_allocation_run).reorder(end_date: :desc, id: :desc).group_by(&:fund_id)
                 else
                   {}
                 end
  end

  def fund_row(id, since, kinds, own)
    set = pick(own)
    { fund: fund_name(id), keeps_ledger: since ? "yes" : "no", ledger_since: since, statements_to: set&.end_date, state: set ? state(set) : without(own),
      can_be_locked: lock(set)[:can_be_locked], what_stops_the_lock: lock(set)[:what_stops_the_lock], warnings: (set.reason_warnings.map { |check| ::FinancialStatementCalculator.check_label(check["key"]) }.join(", ").presence if set),
      locked_to: own.find(&:locked?)&.end_date, statements_it_has: (kinds if own.any?) }
  end

  # "None" is said only of statements the user could have seen
  def without(own)
    return "not open to you" unless statements_open?
    return "no statements" if own.empty?

    wanted == "latest_locked" ? "none locked" : "no statements to that date"
  end

  def fund_name(id) = funds[id].name

  def notes
    ["A draft is not final", NOT_AUDITED, ("Financial statements are not open to you, so nothing is said of them" unless statements_open?), "A fund with no statements is not late: it may never have been set up for them"].compact.join(". ")
  end

  # ---- One fund --------------------------------------------------------------------------------------------------------------------------

  def one_fund
    base = { fund: fund.name, keeps_ledger: setting&.active? ? "yes" : "no", ledger_since: (setting.go_live_date if setting&.active?), periods_you_can_generate: periods }.compact
    return { **base, rows: [], note: "Financial statements are not open to you, so nothing is said of them" }.compact unless statements_open?
    return { **base, rows: [], note: "#{fund.name} has no financial statements#{' and keeps no ledger' unless setting&.active?} in CapHive." }.compact if all_sets.empty?

    set = chosen_set
    checks = LedgerChecks.new(user: @user, fund:, set:, places: LedgerEntryPlaces.for_period(fund, setting, set.start_date), bank_id: (context.system_account_id("bank") if setting&.active?)).call
    { **base, summary: { state: state(set), **lock(set), **checks }, **limited(all_sets.map { |one| period_row(one) }), note: "The summary is about the period to #{date(set.end_date)}. #{NOT_AUDITED}" }.compact
  end

  # "What is the earliest period I can generate statements for?" was answered with the start of the ledger. FundLedgerContext refuses only a period that
  # runs across that day; one that ends before it is made from the allocation run alone
  def periods
    return unless statements_open?

    # A run has no list of its own that a user may see: whoever sees the fund and its statements sees its runs
    first = ::AllocationRun.where(fund_id: fund.id, run_allocations: true).minimum(:start_date)
    return unless first

    from = "The first allocation run starts on #{date(first)}: that is the earliest period"
    start = (setting.go_live_date if setting&.active?)
    return "#{from}." if start.nil? || start <= first.to_date

    "#{from}. A period may not run across the ledger start, #{date(start)}: end it by #{date(start - 1)}, without the ledger, or begin it on #{date(start)} or later."
  end

  def period_row(set)
    { period_from: set.start_date, period_to: set.end_date, state: state(set), locked_by: set.locked_by&.full_name, locked_on: set.locked_at&.to_date, changed_since_locked: (changes(set) if set.locked?),
      can_be_locked: lock(set)[:can_be_locked], what_stops_the_lock: lock(set)[:what_stops_the_lock] }
  end
end
