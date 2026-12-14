# Locks a ready statement set: copies every figure, the rendered statements (with comparatives),
# the mapping and the check results into frozen_data, records who and when, and locks the
# statements run. Re-locking after an unlock overwrites the frozen copy (E26).
# Worked examples H15, E26, X8, X9 — openspec/changes/fund-financial-statements/design.md#worked-examples
class FinancialStatementLock
  class Refused < StandardError; end

  # Fund ledger (openspec/changes/fund-ledger-derived, D11): when the cash check warns, a reason of 10–500 characters
  # is required and kept with the lock (H17, X18).
  LOCK_REASON_LENGTH = (10..500)

  def self.call(statement, user:, reason: nil)
    statement.with_lock do
      # Checked again under the row lock: a Regenerate may have started since the page loaded
      lockable, refusal = statement.lockable_with_reason
      raise Refused, refusal unless lockable

      # X18: locking with a cash difference needs a reason
      reason = reason.to_s.strip.presence
      # H34 / Q3: so do the ledger warnings (E84, E83, E82)
      if statement.reason_required? && !LOCK_REASON_LENGTH.cover?(reason.to_s.length)
        only_cash = statement.reason_warnings.all? { |c| c["key"] == "cash" }
        raise Refused, "Give a reason (10–500 characters) for locking with #{only_cash ? 'a cash difference' : 'these ledger warnings'}."
      end

      # H15: the published truth (E26: re-locking after an unlock overwrites the previous copy): figures for comparatives/drift, rendered statements for the locked view
      # and downloads, the mapping and checks as they were
      frozen = {
        "figures" => statement.figures.transform_keys(&:to_s).transform_values { |f| f.transform_values(&:to_s) },
        "statements" => FinancialStatementPresenter.new(statement).statements,
        "mapping" => FinancialStatementMappingRule.where(fund_id: statement.fund_id).includes(:account)
                                                  .map { |r| { "rule" => r.key_label, "target" => r.target_label } },
        "checks" => statement.checks_list,
        "locked_at" => Time.current.iso8601,
        # H17: the reason given for a cash difference travels with the frozen copy
        "lock_reason" => reason
      }
      statement.update!(status: "locked", frozen_data: frozen, locked_at: Time.current, locked_by: user, lock_reason: reason,
                        # Just locked from today's records: unchanged, as of now (FinancialStatementDriftJob compares later)
                        drift_lines: [], drift_checked_at: Time.current)
      # Locking the statements run makes an unlock of the period go through the warning (⑦). Only the
      # flag is set (no validations), as AllocationRunsController#lock does: a lock never runs the rule engine
      # (the retired rule "allocation_run_already_locked", still enabled in some databases, would refuse it)
      statement.statements_allocation_run&.update_column(:locked, true)
    end
    # Review A3 / E89: the ledger support as locked, built once in the background (after the lock has committed)
    FundLedgerLockSupportJob.perform_later(statement.id) if statement.fund.entity.permissions.enable_fund_ledger?
    statement
  end
end
