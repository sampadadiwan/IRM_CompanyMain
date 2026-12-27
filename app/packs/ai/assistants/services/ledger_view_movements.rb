# frozen_string_literal: true

# One account of the ledger between two dates: what it stood at, each movement, what it stands at (fund_ledger, view movements).
class LedgerViewMovements < LedgerView
  # The words for the accounts people ask about, and the job each does in the ledger
  JOBS = { "bank" => "bank", "manager_owed" => "fee_payable", "investors_owe" => "drawdown_receivable" }.freeze
  MAX_NAMES = 5

  def call
    check_dates
    { fund: fund.name, account: account.name, from_date: from, to_date: to, summary:, **limited(rows), note: notes }.compact
  end

  private

  # Never past today: a payment dated ahead has not happened
  def to = @to ||= [day(asked[:to_date]) || today, today].min
  # Left out, the quarter that the last day is in
  def from = @from ||= [day(asked[:from_date]) || to.beginning_of_quarter, context.go_live_date].max

  def check_dates
    raise Refused, "#{fund.name}'s ledger starts on #{date(context.go_live_date)}: nothing before that is in it." if to < context.go_live_date
    raise Refused, "from_date is after #{day(asked[:to_date])&.<=(today) ? 'to_date' : 'today: nothing has moved yet'}." if from > to
  end

  # ---- The account -----------------------------------------------------------------------------------------------------------------------

  def account
    @account ||= begin
      wanted = asked[:account].presence || "bank"
      accounts = ::FinancialStatementAccount.where(fund_id: fund.id).order(:name).to_a
      job = JOBS[wanted.to_s]
      found = job ? accounts.find { |one| one.id == context.system_account_id(job) } : accounts.find { |one| one.name.casecmp?(wanted.to_s) }
      found || raise(Refused, "#{fund.name}'s ledger has no account #{wanted}. Its accounts: #{accounts.map(&:name).join(', ')}.")
    end
  end

  def bank? = account.id == context.system_account_id("bank")
  def investors_owe? = account.id == context.system_account_id("drawdown_receivable")

  def movements = @movements ||= LedgerMovements.new(context, account, from:, to:)
  def moved = movements.all

  # Newest last, as a bank statement reads; of a long list the newest are kept
  def rows
    balance = movements.opening
    listed = moved.map do |move|
      balance += move.cents
      { date: move.day, what: move.what, kind: move.kind, went_up: (sum(move.cents) if move.cents.positive?), went_down: (sum(move.cents.abs) if move.cents.negative?), balance_after: sum(balance) }
    end
    listed.size > MAX_LINES ? listed.reverse : listed
  end

  # ---- Worked out beside the rows --------------------------------------------------------------------------------------------------------

  def summary
    { opening: sum(movements.opening), went_up: sum(up(moved)), went_down: sum(down(moved)), closing: sum(movements.closing), by_kind: by_kind(moved),
      ledger_started_on: context.go_live_date, waiting_not_counted: waiting.presence, waiting_cut: (LedgerView.cut(MAX_LINES, all_waiting.count, "the oldest") if waiting.size == MAX_LINES), **(bank? ? bank_details : {}), **(investors_owe? ? LedgerInvestorsOwing.new(user: @user, fund:, to:, ledger: movements.closing).call : {}) }.compact
  end

  def up(list) = list.sum(0.to_d) { |move| [move.cents, 0].max }
  def down(list) = list.sum(0.to_d) { |move| [-move.cents, 0].max }

  def by_kind(list)
    list.group_by(&:kind).map do |kind, own|
      { kind:, how_many: own.size, went_up: (sum(up(own)) if up(own).positive?), went_down: (sum(down(own)) if down(own).positive?), last_on: own.last.day }.compact
    end
  end

  # Entered on this account and not approved: in none of the figures
  def waiting
    @waiting ||= all_waiting.order(:journal_date, :id).limit(MAX_LINES).pluck(:description, :journal_date, :status, "fund_ledger_journal_lines.amount_cents")
                            .map { |words, on, status, cents| { what: words, date: on, change: sum(cents), status: LedgerViewJournals::STATES[status] } }
  end

  def all_waiting = visible(::FundLedgerJournal).where(fund_id: fund.id, status: %w[draft submitted], journal_date: ..to).joins(:lines).where(fund_ledger_journal_lines: { financial_statement_account_id: account.id }).unscope(:order)

  # ---- The bank --------------------------------------------------------------------------------------------------------------------------

  def bank_details
    @bank_details ||= { received_not_verified: (sum(unverified.sum(&:last)) if unverified.any?), not_verified_from: unverified.first(MAX_NAMES).map { |name, cents| { investor: name, amount: sum(cents) } }.presence,
                        not_verified_cut: LedgerView.cut(MAX_NAMES, unverified.size, "the largest"), last_payment_entered_on: movements.last_out, **bank_statement }.compact
  end

  # The ledger counts money received by its payment date, checked by somebody or not
  def unverified
    @unverified ||= visible(::CapitalRemittancePayment).where(fund_id: fund.id, payment_date: from..to).joins(:capital_remittance).where(capital_remittances: { verified: [false, nil] })
                                                       .unscope(:order).group("capital_remittances.investor_name").sum("capital_remittance_payments.amount_cents").sort_by { |_, cents| -cents }
  end

  # The bank's own figure, from the statements to the last day asked about, against the closing balance given beside it: both are of today's records.
  # What the statements' own check stored is said too when the records have moved on since
  def bank_statement
    return {} unless statements_open?

    check = sets(columns: %i[id fund_id entity_id end_date checks]).find_by(end_date: to)&.cash_check
    return {} if check.nil? || check["statement"].blank?

    apart = movements.closing - check["statement"].to_d
    moved_on = (apart - check["diff"].to_d).abs >= ::FinancialStatementCalculator::TOLERANCE_CENTS
    { bank_statement_balance: sum(check["statement"]), books_above_the_bank_statement_by: sum(apart), difference_stored_with_the_statements: ("#{sum(check['diff'])}, before the records changed" if moved_on) }
  end

  def notes
    [(BY_THE_BOOKS if bank?), ("to_date is in the future, so the answer stops at today" if day(asked[:to_date])&.>(today)), ("Money received counts from its payment date, verified or not" if bank? && unverified.any?),
     ("Nothing has been entered as paid out since #{date(bank_details[:last_payment_entered_on])}, so the true balance may be lower" if bank? && stale?),
     ("What waits for approval is in none of the figures" if waiting.any?), ("The ledger starts on #{date(context.go_live_date)}, so the answer does too" if day(asked[:from_date])&.<(context.go_live_date)),
     ("Up is more owed, down is paid" if account.account_type == "liability")].compact.join(". ").presence
  end

  # Up to today, and no payment entered for a month: bills and fees may simply not have been typed in
  def stale? = to >= today && bank_details[:last_payment_entered_on].present? && bank_details[:last_payment_entered_on] < today - 30
end
