# frozen_string_literal: true

# What is left before a statement set can be locked: the stored checks, the entries on no line by name, the journals that wait and the bank
# difference (fund_ledger, view status with a fund). Nothing is checked again here.
class LedgerChecks
  include FundMoneyReading

  RESULTS = { "passed" => "agrees", "failed" => "does not agree", "warning" => "a warning", "skipped" => "not checked" }.freeze
  UNKNOWN_REASON = "The reason is not recorded: only the bank statement can tell"
  MAX_JOURNALS = 20

  # @param set [FinancialStatement] with its checks
  # @param places [LedgerEntryPlaces]
  # @param bank_id [Integer, nil] the ledger's bank account
  def initialize(user:, fund:, set:, places:, bank_id:)
    @user = user
    @fund_id = fund.id
    @currency = fund.currency
    @set = set
    @places = places
    @bank_id = bank_id
  end

  # @return [Hash] for the summary
  def call
    { period_from: @set.start_date, period_to: @set.end_date,
      lock_will_ask_for_a_reason: (@set.reason_warnings.map { |check| label(check) }.join(", ") if @set.reason_required? && !@set.locked?),
      checks: @set.checks_list.map { |check| line(check) }, **unplaced, **journals, **bank }.compact
  end

  private

  def label(check) = ::FinancialStatementCalculator.check_label(check["key"])

  def line(check)
    { check: label(check), result: RESULTS.fetch(check["status"], check["status"]), difference: (sum(check["diff"]) if check["diff"].present? && check["diff"].to_d.round.nonzero? && check["status"] != "passed"),
      # The stored words of the bank check give the difference with its paise cut off, and those of a check that agrees say nothing more
      note: (check["key"] == "cash" && check["hint"].presence) || (check["note"] if check["status"] != "passed") }.compact
  end

  # Named only when the generation counted some: they are looked for among today's entries
  def unplaced
    return {} if @set.unmapped_count.to_i.zero?

    found = @places.unplaced(from: @set.start_date, to: @set.end_date)
    return { entries_on_no_line: [{ entry: "#{@set.unmapped_count} when the statements were generated, none now: regenerate the draft" }] } if found.empty?

    { entries_on_no_line: found.first(LedgerEntryPlaces::MAX_FOUND).map { |entry| { entry: entry.name, booked_as: entry.type, amount: sum(entry.period.zero? ? entry.year : entry.period), dated: entry.last_on } },
      entries_on_no_line_cut: LedgerView.cut(LedgerEntryPlaces::MAX_FOUND, found.size) }.compact
  end

  # Everything not approved up to the end of the period, and what the bank difference would be with each of them
  def journals
    all = visible(::FundLedgerJournal).where(fund_id: @fund_id, status: %w[draft submitted], journal_date: ..@set.end_date).unscope(:order)
    list = all.includes(:lines).order(:journal_date, :id).limit(MAX_JOURNALS).to_a
    rows = list.map do |journal|
      on_bank = journal.lines.select { |one| one.financial_statement_account_id == @bank_id }.sum(0.to_d) { |one| one.amount_cents.to_d }
      { journal: journal.description, date: journal.journal_date, status: journal.draft? && journal.rejection_reason.present? ? LedgerViewJournals::SENT_BACK : LedgerViewJournals::STATES[journal.status], change_to_bank: sum(on_bank),
        bank_if_approved: (apart(gap + on_bank) if gap && on_bank.nonzero?) }.compact
    end
    { journals_not_approved: rows.presence || "none is waiting", journals_not_approved_cut: (LedgerView.cut(MAX_JOURNALS, all.count, "the oldest") if rows.size == MAX_JOURNALS) }.compact
  end

  # The books less the bank statement, in cents; nil when no bank statement balance was compared
  def gap = (cash["diff"].to_d.round if cash && cash["diff"].present?)
  def cash = @cash ||= @set.cash_check

  def bank
    return {} unless gap

    { bank_by_the_books: sum(cash["bank"]), bank_statement_balance: sum(cash["statement"]), bank_result: apart(gap), bank_reason: (UNKNOWN_REASON if gap.abs >= ::FinancialStatementCalculator::TOLERANCE_CENTS) }.compact
  end

  def apart(cents)
    return "the books and the bank statement agree" if cents.abs < ::FinancialStatementCalculator::TOLERANCE_CENTS

    "the books would be #{sum(cents.abs)} #{cents.positive? ? 'above' : 'below'} the bank statement".sub("would be", cents == gap ? "are" : "would be")
  end

  # As LedgerView#sum writes it
  def sum(cents) = Money.new(cents.to_d.round, @currency).format
end
