# ⑦ ⑧ The ledger journals loans make, through the existing FundLedgerJournal, in the fund's currency. None when the fund's
# ledger is off or the date is before its start (E57).
#
#   a receipt   a draft for the accountant: cash, tax withheld and money on account in; interest receivable down. Never
#               income: the close books that. Principal is left out, because the holding's sale is already in the ledger, so
#               Bank takes the cash less the principal (H67)
#   a close     interest receivable and income for the period, submitted by whoever submits the close and approved with it (H66)
#
# Nothing is booked twice. The holding's own ledger entries show a discount and added PIK as unrealised gain while the loan
# is held, and as realised gain when it is repaid. The close takes what it books as income out of the unrealised gain
# (E60), and the receipt takes it out of the realised gain (H68, E58). LoanUplift says how much.
#
# Lines are { account key => cents } in each account's natural sign: assets = liabilities + income + gains always holds.
# Worked examples H66–H68, E55, E57, E58, E60 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
class LoanJournalBuilder
  Result = Struct.new(:journal, :errors, keyword_init: true) do
    def ok? = errors.empty?
  end

  class << self
    def on?(fund, date)
      setting = fund.fund_ledger_setting
      setting.present? && setting.active? && date >= setting.go_live_date
    end

    # Called while the receipt is saved, under the loan's lock. A ledger that isn't fully set up never stops a receipt: the
    # close page lists receipts without a journal
    def receipt(receipt, user:)
      loan = receipt.loan
      return unless on?(loan.fund, receipt.received_on) && receipt.fund_ledger_journal_id.nil?

      uplift = uplift_of(receipt)
      lines = receipt_lines(receipt, uplift)
      # Principal alone: the sale says it all
      return if lines.empty? || LoanLedgerAccounts.new(loan.fund).missing(lines.keys).any?

      # A savepoint, so that a ledger that refuses doesn't take the receipt with it
      LoanReceipt.transaction(requires_new: true) do
        result = save(loan.fund, lines, on: receipt.received_on, user:, description: "Loan receipt: #{loan.borrower_name}, #{loan.name}")
        next report(receipt, result) unless result.ok?

        receipt.update_columns(fund_ledger_journal_id: result.journal.id, uplift_cents: uplift)
      end
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique => e
      report(receipt, Result.new(errors: [e.message]))
    end

    # Receipts saved before the ledger was ready get their drafts when the close is sent for approval
    def catch_up(fund, from, to, user:)
      return unless on?(fund, to)

      income_receipts(fund, from, to).where(fund_ledger_journal_id: nil).includes(:loan).order(:received_on, :id).each do |row|
        row.loan.association(:fund).target = fund
        receipt(row, user:)
      end
    end

    # A receipt that is reversed: its draft goes, an approved journal gets a draft reversal for the accountant
    def undo_receipt(receipt, user:)
      journal = receipt.fund_ledger_journal
      return if journal.nil?
      return journal.destroy! unless journal.approved?

      result = FundLedgerJournalAction.reverse(journal, user:, date: journal.journal_date)
      # That day's statement is locked by now, so it is corrected in today's
      result = FundLedgerJournalAction.reverse(journal, user:, date: Time.zone.today) unless result.ok?
      report(receipt, Result.new(errors: [result.error])) unless result.ok?
    end

    # The close's journal, waiting for approval. The caller is in a transaction and rolls back on errors
    def close(close, lines, user:)
      result = save(close.fund, lines, on: close.period_to, user:, description: "Loan interest, #{close.label}")
      result.ok? ? submit(result.journal, user:) : result
    end

    # E55: takes the close's journal back, on the same day
    def reverse_close(close, user:)
      result = FundLedgerJournalAction.reverse(close.fund_ledger_journal, user:, date: close.period_to)
      result.ok? ? submit(result.journal, user:) : Result.new(errors: [result.error])
    end

    # Approved with its close, by the same person. The close itself has been checked, so FundLedgerJournalAction.approve,
    # which never lets a journal's preparer approve it, isn't used: anyone with the Approver role may approve a close,
    # their own included (decision A1). The locked-statement rule and the journal's own checks still apply
    def approve(journal, user:)
      journal.lock!
      return ["The journal is #{journal.status_label.downcase}, so it can't be approved with the close"] unless journal.submitted?

      FundLedgerJournalAction.locked_guard!(journal)
      journal.update!(status: "approved", approved_by: user, approved_at: Time.current)
      []
    end

    # Exactly the lines worked out for the close, and balanced
    def matches?(journal, lines)
      return lines.empty? if journal.nil?

      accounts = LoanLedgerAccounts.new(journal.fund)
      # Two lines may share an account, when the fund uses one for both kinds of gain
      add_up = ->(pairs) { pairs.group_by(&:first).transform_values { |same| same.sum(0.to_d, &:last) } }
      expected = add_up.call(lines.map { |key, cents| [accounts.id_for(key), cents.to_d] })
      journal.balanced? && add_up.call(journal.lines.reload.map { |line| [line.financial_statement_account_id, line.amount_cents.to_d] }) == expected
    end

    # Receipts of the period whose interest or tax isn't in the ledger: { "no_journal" => 2, "waiting" => 1 }
    def receipts_behind(fund, from, to)
      return {} unless on?(fund, to)

      rows = income_receipts(fund, [from, fund.fund_ledger_setting.go_live_date].max, to).left_joins(:fund_ledger_journal).pluck("fund_ledger_journals.status")
      { "no_journal" => rows.count(&:nil?), "waiting" => rows.count { |status| status.in?(%w[draft submitted]) } }.select { |_, count| count.positive? }
    end

    private

    # Interest, fees, tax or money on account came in with them. Principal alone needs no journal
    def income_receipts(fund, from, to)
      LoanReceipt.live.where(loan_id: Loan.where(fund_id: fund.id).select(:id), received_on: from..to)
                 .where("loan_receipts.tax_cents > 0 OR loan_receipts.portfolio_cashflow_id IS NOT NULL OR loan_receipts.on_account_cents <> 0")
    end

    # Bank is what is left, so the lines balance to the cent after currency conversion too
    def receipt_lines(receipt, uplift)
      convert = ->(cents) { (cents.to_d * (receipt.exchange_rate || 1)).round }
      income = convert.call(LoanInterestDistribution.income_of(receipt))
      tax = convert.call(receipt.tax_cents)
      held = convert.call(receipt.on_account_cents)
      back = convert.call(uplift)
      { bank: held + income - tax, tax:, receivable: -income, on_account: held, realised: -back, unrealised: back }.reject { |_, cents| cents.zero? }
    end

    def uplift_of(receipt)
      since = LoanPeriodClose.first_day(receipt.loan.fund_id)
      return 0.to_d if since.nil? || receipt.received_on < since

      loan = Loan.preload(:loan_draws, :loan_credit_decisions).find(receipt.loan_id)
      on = receipt.received_on
      LoanUplift.new(loan, LoanRecords.new(receipt.loan.fund, [loan]), since:).moves(on, on).by_receipt.fetch(receipt.id, 0.to_d)
    end

    def save(fund, lines, on:, user:, description:)
      accounts = LoanLedgerAccounts.new(fund)
      attributes = lines.each_with_index.to_h { |(key, cents), i| [i.to_s, { financial_statement_account_id: accounts.id_for(key), amount_cents: cents }] }
      journal = FundLedgerJournal.new(fund:, entity_id: fund.entity_id)
      # Money in is a Receipt in the ledger's own words; the rest are Journals
      kind = lines[:bank].to_d.positive? ? "receipt" : "journal"
      result = FundLedgerJournalAction.save(journal, { kind:, journal_date: on, description: description.truncate(250), lines_attributes: attributes }, user:)
      Result.new(journal:, errors: [result.error].compact)
    end

    # The approvers hear about the close, so not about its journal as well
    def submit(journal, user:)
      result = FundLedgerJournalAction.submit(journal, user:, notify: false)
      Result.new(journal:, errors: [result.error].compact)
    end

    def report(receipt, result)
      ErrorReport.notify(StandardError.new("Loan receipt #{receipt.id}: no ledger journal. #{result.errors.to_sentence}"), entity_id: receipt.entity_id, loan_id: receipt.loan_id)
      nil
    end
  end
end
