# fund-ledger-simplify K1 / K2 (mocks/simplify/01_close.html): what the "Close the period" page shows for one statement set
# since the ledger start date — six steps, each worked out from what is already stored (the set's checks, the journals)
# plus two small reads: the bank statement balance's date and the Bank's lines after it (the bank reconciliation),
# and, when continuity broke, the accounts whose opening no longer matches the last locked closing.
#   1 recorded   — no uploaded entries without a rule; reminders for portfolio income the ledger doesn't read and for
#                  distributions declared but not yet paid (they count on their payment dates)
#   2 journals   — none waiting for approval
#   3 bank       — the bank reconciliation (as per books → not yet in the bank → as per bank)
#   4 generated  — the set's statements run finished
#   5 checks     — none failed (A vs B, with the difference)
#   6 locked
# Nothing here recalculates a statement (CLAUDE.md: expensive work in jobs).
class FundLedgerClose
  Step = Struct.new(:key, :number, :title, :done, :summary, keyword_init: true)
  # One line of the bank reconciliation: a Bank line dated after the bank statement, as it moves the bank
  RecLine = Struct.new(:date, :label, :cents, :key, keyword_init: true)
  # Continuity: an account whose opening (today's records) differs from the last locked closing
  Break = Struct.new(:name, :opening, :closing, keyword_init: true)

  # What each check compares, in words: [ledger side, compared with]
  COMPARES = {
    "balance" => ["Total assets", "Liabilities + partners' capital"],
    "nav" => ["Partners' capital", "The uploaded NAV"],
    "capital" => ["Partners' capital", "Each investor's uploaded closing capital, added up"],
    "roll_forward" => ["Opening capital + this period's movements", "Closing capital"],
    "continuity" => ["This period's openings", "The last locked period's closings"]
  }.freeze

  # Warnings another step shows (the bank is step 3, the portfolio-income reminder step 1)
  SHOWN_ELSEWHERE = %w[cash fl_portfolio_income].freeze

  attr_reader :fund, :setting, :statement

  def initialize(fund, setting, statement)
    @fund = fund
    @setting = setting
    @statement = statement
  end

  def generated? = statement && %w[ready locked].include?(statement.state)

  # ---- Step 1: nothing left unrecorded -------------------------------------------------------------------------------
  def unmapped_count = generated? ? statement.unmapped_count.to_i : 0

  # The portfolio-income reminder, as the statements stored it (nil when none)
  def portfolio_income = check("fl_portfolio_income")

  # Declared but not yet paid (fund-ledger-simplify E98): approved distributions dated on or before the period end whose
  # payments were not completed by then. The ledger counts a distribution on each payment's completed date, so these are
  # in neither the figures nor the bank yet — a reminder only, Lock is not held back. One grouped SUM over the period's
  # payments (CLAUDE.md large tables: aggregate in SQL). [{ id:, title:, date:, cents:, payments: }], biggest first; [] when none
  Unpaid = Struct.new(:id, :title, :date, :cents, :payments, keyword_init: true)

  def declared_unpaid
    return [] unless statement

    @declared_unpaid ||= begin
      end_date = statement.end_date
      # Not completed, or completed only after the period end (it counts in the period it was paid)
      payments = CapitalDistributionPayment.arel_table
      outstanding = payments[:completed].eq(false).or(payments[:payment_date].eq(nil)).or(payments[:payment_date].gt(end_date))
      CapitalDistributionPayment.joins(:capital_distribution)
                                .where(fund_id: fund.id, deleted_at: nil, capital_distributions: { approved: true, deleted_at: nil, distribution_date: ..end_date })
                                .where(outstanding).where.not(gross_payable_cents: 0)
                                .group("capital_distributions.id", "capital_distributions.title", "capital_distributions.distribution_date")
                                .pluck("capital_distributions.id", "capital_distributions.title", "capital_distributions.distribution_date",
                                       Arel.sql("SUM(capital_distribution_payments.gross_payable_cents)"), Arel.sql("COUNT(*)"))
                                .map { |id, title, date, cents, count| Unpaid.new(id:, title:, date:, cents: cents.to_d, payments: count) }
                                .sort_by { |u| -u.cents }
    end
  end

  def declared_unpaid_cents = declared_unpaid.sum(&:cents)

  def declared_unpaid_count = declared_unpaid.sum(&:payments)

  # ---- Step 2: journals ------------------------------------------------------------------------------------------------
  def journal_counts
    @journal_counts ||= FundLedgerJournal.where(fund_id: fund.id).group(:status).count
  end

  # Waiting journals dated in or before this period (later ones belong to a later close), oldest first, with their lines
  # for the amount (a handful at most)
  def waiting_journals
    @waiting_journals ||= begin
      scope = FundLedgerJournal.where(fund_id: fund.id, status: "submitted")
      scope = scope.where(journal_date: ..statement.end_date) if statement
      scope.includes(:lines).order(:journal_date, :id).limit(20).to_a
    end
  end

  # A locked set is closed: its steps show as one line each, for the record
  def locked? = statement&.locked? || false

  # Rejected = sent back to draft with a reason
  def rejected_count
    @rejected_count ||= FundLedgerJournal.where(fund_id: fund.id, status: "draft").where.not(rejection_reason: [nil, ""]).count
  end

  def draft_count = journal_counts["draft"].to_i - rejected_count

  # Journals approved after the statements were generated: the figures don't include them yet
  def approved_since_generated
    return 0 unless generated? && statement.refreshed_at && !statement.locked?

    FundLedgerJournal.where(fund_id: fund.id, status: "approved").where(approved_at: statement.refreshed_at..).count
  end

  # ---- Step 3: bank reconciliation -------------------------------------------------------------------------------------
  def cash = check("cash")

  def bank_status
    return "none" unless generated?
    return "not_set_up" unless setting.bank_statement_configured?

    cash&.dig("status") || "none"
  end

  # The date of the bank statement balance the check used: the latest such entry on or before the period end
  def bank_statement_date
    return @bank_statement_date if defined?(@bank_statement_date)

    @bank_statement_date = if setting.bank_statement_configured? && statement
                             AccountEntry.where(fund_id: fund.id, capital_commitment_id: nil, deleted_at: nil,
                                                entry_type: setting.bank_statement_entry_type, name: setting.bank_statement_entry_name,
                                                reporting_date: ..statement.end_date).maximum(:reporting_date)
                           end
  end

  # The Bank's lines dated after the bank statement, up to the period end: they explain the difference.
  # Only read when the check warned and the statement is older than the period end (one account, narrow queries)
  def bank_lines
    @bank_lines ||= itemised_bank_lines
  end

  # Money out that the bank statement doesn't show yet (added back to reach the bank's balance)
  def payments_not_in_bank = bank_lines.select { |l| l.cents.negative? }

  # Money in that the bank statement doesn't show yet (taken off)
  def receipts_not_in_bank = bank_lines.select { |l| l.cents.positive? }

  def books_cents = cash&.dig("bank").to_d

  def bank_cents = cash&.dig("statement").to_d

  # What is left once the lines not yet in the bank are accounted for (0 when they explain it all)
  def unexplained_cents
    expected = books_cents - bank_lines.sum(&:cents)
    bank_cents - expected
  end

  # ---- Step 5: checks --------------------------------------------------------------------------------------------------
  # The comparison checks in a fixed order, as stored (skipped ones included)
  def comparisons
    COMPARES.keys.filter_map { |key| check(key) }
  end

  # Warnings other than the bank: those that make Lock ask for a reason, then reminders
  def other_warnings
    return [] unless generated?

    # The bank is step 3 and the portfolio-income reminder step 1: not repeated here
    statement.warning_checks.reject { |c| SHOWN_ELSEWHERE.include?(c["key"]) }
  end

  def failed_checks = generated? ? statement.failed_checks : []

  def continuity_failed? = check("continuity")&.dig("status") == "failed"

  # The previous locked set (the continuity reference), or nil
  def previous_locked
    return nil unless statement

    @previous_locked ||= FinancialStatement.locked.where(fund_id: fund.id, end_date: statement.start_date - 1).order(:start_date).first
  end

  # Accounts whose opening no longer matches the last locked closing — the same rule as the continuity check
  # (FinancialStatementCalculator.continuity_check), read from the two sets' stored figures
  def continuity_breaks
    return [] unless continuity_failed? && previous_locked

    accounts = FinancialStatementAccount.where(fund_id: fund.id, account_type: FinancialStatementCalculator::CONTINUITY_TYPES).pluck(:id, :name)
    closed = previous_locked.figures
    accounts.filter_map do |id, name|
      opening = statement.figures.dig(id, "opening").to_d
      closing = closed.dig(id, "balance").to_d
      Break.new(name:, opening:, closing:) if (opening - closing).abs >= FinancialStatementCalculator::TOLERANCE_CENTS
    end
  end

  # ---- The steps ---------------------------------------------------------------------------------------------------------
  def steps
    @steps ||= [
      Step.new(key: "recorded", number: 1, title: "Nothing left unrecorded", done: generated? && unmapped_count.zero?),
      Step.new(key: "journals", number: 2, title: "#{FundLedgerTerms.t(:journals)} approved", done: waiting_journals.empty?),
      Step.new(key: "bank", number: 3, title: FundLedgerTerms.t(:bank_rec), done: bank_status == "passed"),
      Step.new(key: "generated", number: 4, title: "Statements generated", done: generated?),
      Step.new(key: "checks", number: 5, title: "Checks agree", done: generated? && failed_checks.empty?),
      Step.new(key: "locked", number: 6, title: "Lock", done: statement&.locked? || false)
    ]
  end

  def done_count = steps.count(&:done)

  private

  # The Bank's lines after the bank statement's date (see bank_lines); [] when there is nothing to itemise
  def itemised_bank_lines
    bank_id = FundLedgerSystemAccount.where(fund_id: fund.id, kind: "bank").pick(:financial_statement_account_id)
    # Only when the check warned and the bank statement is older than the period end
    return [] unless bank_status == "warning" && bank_statement_date && bank_statement_date < statement.end_date && bank_id

    context = FundLedgerContext.for(fund, start_date: statement.start_date, end_date: statement.end_date)
    # The ledger doesn't count this period (switched off since): nothing to itemise
    return [] unless context

    account = FinancialStatementAccount.find(bank_id)
    legs = FundLedgerLegs.new(context, account:, from: bank_statement_date + 1, to: statement.end_date)
    # Each transaction's net move on the Bank (natural sign: + money in, − money out)
    legs.transactions.filter_map do |txn|
      cents = txn.lines.select { |line| line.account_id == bank_id }.sum(&:amount_cents).to_d
      RecLine.new(date: txn.date, label: txn.label, cents:, key: txn.key) unless cents.zero?
    end.sort_by(&:date)
  rescue FundLedgerContext::SpansGoLive
    []
  end

  def check(key)
    return nil unless generated?

    statement.checks_list.find { |c| c["key"] == key }
  end
end
