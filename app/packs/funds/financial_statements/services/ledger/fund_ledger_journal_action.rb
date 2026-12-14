# ④ Every change to a manual journal, in one place (design card ④ "Responsibility"). Each action runs in one
# transaction under the journal's row lock, re-checks the status there, and sends its notification after commit.
# Who may act is the policy's job (FundLedgerJournalPolicy); the actions re-check the money rules anyway so a direct
# call can't skip them: the preparer never approves (X10), nothing is approved into a locked period (X11).
#
#   save    — create or edit (draft / submitted). Editing a submitted journal returns it to draft (E24); the person
#             saving is added to the preparer log (E25, E27).
#   submit  — draft → submitted; approvers are told (H11) — once per upload for imported journals (H26)
#   approve — submitted → approved by someone who is not a preparer (H12, X10, X11)
#   reject  — submitted → draft with a reason (E26)
#   reverse — approved → a new draft Reversal with every line negated (H14)
# Worked examples H10–H14, E24–E29, X10–X13 — openspec/changes/fund-ledger-derived/business-rules.md#3-manual-journals--phase-1
module FundLedgerJournalAction
  Result = Struct.new(:ok, :journal, :error, keyword_init: true) do
    def ok? = ok
  end

  module_function

  def save(journal, attributes, user:)
    saved = false
    ActiveRecord::Base.transaction do
      journal.assign_attributes(attributes)
      # E24: a submitted journal that is edited goes back to draft
      journal.status = "draft" if journal.submitted?
      saved = journal.save
      raise ActiveRecord::Rollback unless saved

      # E25 / E27: whoever saves it (support acting as a user counts as that user) is a preparer
      journal.record_preparer!(user, role: journal.previously_new_record? ? :created : :edited)
    end
    Result.new(ok: saved, journal:, error: saved ? nil : journal.errors.full_messages.to_sentence)
  end

  # notify: false — the Excel import submits many journals and tells the approvers once for all of them (H26)
  def submit(journal, user:, notify: true)
    changed = transition(journal, from: "draft") { journal.update!(status: "submitted", rejection_reason: nil) }
    return changed unless changed.ok?

    # H11: after commit
    FundLedgerNotices.journal_submitted(journal, user) if notify
    changed
  end

  def approve(journal, user:)
    # X10: the preparer can never approve (also refused by the policy)
    return refused(journal, "You prepared this journal, so someone else must approve it") if journal.preparer_ids.include?(user.id)

    changed = transition(journal, from: "submitted") do
      # X11: never into a locked statement's period
      locked_guard!(journal)
      journal.update!(status: "approved", approved_by: user, approved_at: Time.current)
    end
    FundLedgerNotices.journal_decided(journal, user, approved: true) if changed.ok?
    changed
  end

  def reject(journal, user:, reason:)
    reason = reason.to_s.strip
    return refused(journal, "Give a reason (5–500 characters)") unless reason.length.between?(5, 500)

    changed = transition(journal, from: "submitted") do
      locked_guard!(journal)
      journal.update!(status: "draft", rejection_reason: reason)
    end
    FundLedgerNotices.journal_decided(journal, user, approved: false) if changed.ok?
    changed
  end

  # H14: the original never changes; the reversal still needs a second person
  def reverse(journal, user:, date:)
    return refused(journal, "Only an approved journal can be reversed") unless journal.approved?
    return refused(journal, "Choose the date of the reversal") if date.nil?

    reversal = journal.fund.fund_ledger_journals.new(
      entity_id: journal.entity_id, kind: "reversal", journal_date: date, reversal_of: journal,
      description: "Reversal of journal ##{journal.id}: #{journal.description}".truncate(250)
    )
    journal.lines.each do |line|
      reversal.lines.build(financial_statement_account_id: line.financial_statement_account_id, amount_cents: -line.amount_cents)
    end
    begin
      locked_guard!(reversal)
    rescue ActiveRecord::RecordInvalid => e
      return refused(journal, e.record.errors.full_messages.to_sentence)
    end
    save(reversal, {}, user:)
  end

  # X11 / review #5: a locked statement set whose balances the journal would change — ledger balances run from go-live,
  # so any set ending on or after the journal's date (the earliest such set is named)
  def locked_period(journal)
    FinancialStatement.locked.where(fund_id: journal.fund_id).where(end_date: journal.journal_date..).order(:end_date).first
  end

  def locked_guard!(journal)
    statement = locked_period(journal)
    return unless statement

    journal.errors.add(:base, "#{statement.period_label} statements are locked. Unlock them first.")
    raise ActiveRecord::RecordInvalid, journal
  end

  # Runs the block under the journal's row lock when it is still in the expected status; a second click finds the new
  # status and gets a plain refusal instead of a double transition
  def transition(journal, from:)
    error = nil
    journal.with_lock do
      if journal.status == from
        yield
      else
        error = "This journal is #{journal.status_label.downcase}, so this action is no longer available"
      end
    end
    Result.new(ok: error.nil?, journal:, error:)
  rescue ActiveRecord::RecordInvalid => e
    Result.new(ok: false, journal:, error: e.record.errors.full_messages.to_sentence)
  end

  def refused(journal, message)
    Result.new(ok: false, journal:, error: message)
  end
end
