# ⑦ Every step of a period close, in one place: values typed, sent for approval, taken back, rejected, approved, reopened.
# Who may act is LoanPeriodClosePolicy's job.
#
# Lock order: the close, then all of the fund's loans by id, with no ordinary read in between, as MySQL would go on showing
# the loans as they were at that first read. Receipts, draws, charges and decisions lock their loan and then ask whether
# the date is closed, so when one arrives together with an approval either it is saved first and the approval finds
# different figures, or the approval is first and it finds the period closed.
#
# Approving works everything out again and refuses when a figure or the journal differs from what was sent. A second click
# finds the period closed and does nothing.
# Worked examples H65, H66, E55–E57, X38, X39, X42 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
class LoanCloseApprover
  REASON = 5..500

  Result = Struct.new(:close, :errors, keyword_init: true) do
    def ok? = errors.empty?
    def error = errors.to_sentence
  end

  class << self
    # Values typed for loans without a price in the period. Kept with the draft; they become prices when it is approved
    # @param values [Hash{Integer => BigDecimal, nil}] loan id => cents; nil takes a typed value away
    def save_values(fund, period, values)
      in_draft(fund, period) do |close|
        # Only loans of this fund
        ids = Loan.where(fund_id: fund.id, id: values.keys).pluck(:id)
        next ["Enter 0 or more"] if values.values.compact.any?(&:negative?)

        ids.each do |loan_id|
          figure = close.loan_period_figures.find_or_initialize_by(loan_id:)
          figure.update!(value_cents: values[loan_id], value_typed: !values[loan_id].nil?)
        end
        []
      end
    end

    # H63: saves the figures, prepares the journal and tells the approvers
    def submit(fund, period, user:)
      result = in_draft(fund, period) do |close|
        lock_loans(fund.id)
        LoanJournalBuilder.catch_up(fund, close.period_from, close.period_to, user:)
        built = LoanCloseBuilder.for(close)
        next built.blockers.map(&:text) unless built.ok?
        next ["No loan had anything owed, earned or received in this period"] if built.rows.empty?

        save_figures(close, built)
        journal, problems = prepare_journal(close, built, user)
        next problems if problems.any?

        close.update!(status: "submitted", submitted_by: user, submitted_at: Time.current, rejection_reason: nil, fund_ledger_journal: journal)
        []
      end
      announce(result, "submitted", user)
    end

    def approve(close, user:)
      result = step(close, from: "submitted") do |row|
        built = LoanCloseBuilder.for(row)
        next built.blockers.map(&:text) unless built.ok?

        problems = changes(row, built)
        next problems if problems.any?

        # Prices first: they revalue the holdings, and change nothing in the close
        save_prices(row, built)
        problems = row.fund_ledger_journal ? LoanJournalBuilder.approve(row.fund_ledger_journal, user:) : []
        next problems if problems.any?

        row.update!(status: "closed", closed_by: user, closed_at: Time.current)
        []
      end
      announce(result, "approved", user)
    end

    def reject(close, user:, reason:)
      result = send_back(close, reason:)
      announce(result, "rejected", user)
    end

    # The preparer wants to change something
    def withdraw(close) = send_back(close, reason: nil, reason_needed: false)

    # E55: asks to reopen the latest close, and prepares the reversal of its journal
    def request_reopen(close, user:, reason:)
      result = step(close, from: "closed") do |row|
        problems = reason_problems(reason).presence || reopen_problems(row)
        next problems if problems.any?

        if row.fund_ledger_journal
          reversal = LoanJournalBuilder.reverse_close(row, user:)
          next reversal.errors unless reversal.ok?
        end
        row.update!(status: "reopen_requested", reopen_requested_by: user, reopen_reason: reason.strip, reversal_journal: reversal&.journal)
        []
      end
      announce(result, "reopen_requested", user)
    end

    # The figures stay as history; the period can be closed again
    def approve_reopen(close, user:)
      result = step(close, from: "reopen_requested") do |row|
        problems = reopen_problems(row)
        problems = LoanJournalBuilder.approve(row.reversal_journal, user:) if problems.empty? && row.reversal_journal
        next problems if problems.any?

        row.update!(status: "reopened", reopened_by: user, reopened_at: Time.current)
        []
      end
      announce(result, "reopened", user)
    end

    def reject_reopen(close, user:, reason:)
      asked_by = close.reopen_requested_by
      result = step(close, from: "reopen_requested") do |row|
        problems = reason_problems(reason)
        next problems if problems.any?

        row.reversal_journal&.destroy!
        row.update!(status: "closed", rejection_reason: reason.strip, reopen_requested_by: nil, reversal_journal: nil)
        []
      end
      announce(result, "reopen_rejected", user, to: asked_by)
    end

    # E56: only the latest close, and nothing waiting on top of it
    def reopen_problems(close)
      later = LoanPeriodClose.live.where(fund_id: close.fund_id, period_to: (close.period_to + 1)..).where.not(status: "draft").order(:period_to).last
      return ["#{later.submitted? ? 'Take back' : 'Reopen'} #{later.label} first"] if later
      return [] if close.fund_ledger_journal.nil?

      locked = FinancialStatement.locked.where(fund_id: close.fund_id, end_date: close.period_to..).order(:end_date).first
      locked ? ["Unlock the #{LoanPeriodClose.label(locked.start_date, locked.end_date)} statement first"] : []
    end

    private

    # The period's draft, made when there is none, under its lock
    def in_draft(fund, period, &)
      close = LoanPeriodClose.live.find_by(fund_id: fund.id, period_to: period.last) ||
              LoanPeriodClose.create!(entity_id: fund.entity_id, fund:, period_from: period.first, period_to: period.last)
      step(close, from: "draft", loans: false, &)
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
      # Two people started it at once
      Result.new(close: nil, errors: ["Someone else has just started this close. Open the page again"])
    end

    # One step on a close that is still in the expected status; the block returns its problems, and any rolls it all back
    def step(close, from:, loans: true)
      errors = []
      row = nil
      LoanPeriodClose.transaction do
        row = LoanPeriodClose.lock.find(close.id)
        lock_loans(row.fund_id) if loans && row.status == from
        errors = row.status == from ? yield(row) : [too_late(row)]
        raise ActiveRecord::Rollback if errors.any?
      end
      Result.new(close: errors.empty? ? row : close, errors:)
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotDestroyed => e
      Result.new(close:, errors: e.record&.errors&.full_messages.presence || [e.message])
    end

    # Every loan, also closed ones: any of them could still get a recovery
    def lock_loans(fund_id) = Loan.where(fund_id:).order(:id).lock.pluck(:id)

    def too_late(row)
      case row.status
      when "closed" then "#{row.label} is already closed#{" by #{row.closed_by.full_name}" if row.closed_by}"
      when "submitted" then "#{row.label} is already waiting for approval"
      when "reopen_requested" then "Reopening #{row.label} is already waiting for approval"
      when "reopened" then "#{row.label} has already been reopened"
      else "#{row.label} is back in Draft, so this action is no longer available"
      end
    end

    def send_back(close, reason:, reason_needed: true)
      step(close, from: "submitted") do |row|
        problems = reason_needed ? reason_problems(reason) : []
        next problems if problems.any?

        # Its journal goes too: the next one is worked out afresh
        journal = row.fund_ledger_journal
        row.update!(status: "draft", rejection_reason: reason.to_s.strip.presence, fund_ledger_journal: nil)
        journal&.destroy!
        []
      end
    end

    def reason_problems(reason)
      REASON.cover?(reason.to_s.strip.length) ? [] : ["Give a reason (#{REASON.min}–#{REASON.max} characters)"]
    end

    # Written in one insert. Values typed for the close are part of the built rows
    def save_figures(close, built)
      close.loan_period_figures.delete_all
      now = Time.current
      LoanPeriodFigure.insert_all!(built.rows.map { |row| { loan_period_close_id: close.id, loan_id: row.loan.id, created_at: now, updated_at: now, **row.attributes } })
      close.loan_period_figures.reset
    end

    # @return [Array(FundLedgerJournal, Array<String>)]
    def prepare_journal(close, built, user)
      return [nil, []] if built.lines.empty?

      result = LoanJournalBuilder.close(close, built.lines, user:)
      [result.journal, result.errors]
    end

    # Compared as saved, two decimals of a cent
    def changes(close, built)
      saved = close.loan_period_figures.to_h { |figure| [figure.loan_id, figure.slice(*COMPARED).symbolize_keys] }
      now = built.rows.to_h { |row| [row.loan.id, row.attributes.slice(*COMPARED).transform_values { |value| value&.to_d&.round(2) }] }
      return ["The figures have changed since #{close.label} was sent for approval. Send it back, so it can be checked and sent again"] if saved != now
      return [] if LoanJournalBuilder.matches?(close.fund_ledger_journal, built.lines)

      ["The journal no longer matches the figures. Send the close back, so a new journal is prepared"]
    end

    COMPARED = %i[outstanding_cents opening_cents received_cents income_cents discount_cents unpaid_cents receivable_cents value_cents receivable_fund_cents].freeze
    private_constant :COMPARED

    def save_prices(close, built)
      built.rows.each do |row|
        next unless row.value_typed && row.units.positive?

        LoanHoldingPrice.new(row.loan).save!(row.value, units: row.units, on: close.period_to)
      end
    end

    # After commit
    def announce(result, what, user, to: nil)
      LoanCloseNotifier.announce(result.close, what, by: user, to:) if result.ok?
      result
    end
  end
end
