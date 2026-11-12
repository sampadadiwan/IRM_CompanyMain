# ① The fund ledger is offered only to entities with the Fund ledger permission (CapHive support switches it on);
# then, like every Financial Statements record: read access to the fund to view, update access to change.
# Every allow/refuse rule for the Ledger tab lives here (enforced at the action, not only by hiding buttons).
# Worked examples E1, X19, X21 — openspec/changes/fund-ledger-derived/business-rules.md#5-security--all-phases
class FundLedgerSettingPolicy < FinancialStatementBasePolicy
  def show?
    # E1: no permission → no ledger at all; X21: another entity's fund is refused by same_entity?
    ledger_available? && super
  end

  def create?
    # X19: a read-only user can view but never change
    ledger_available? && super
  end

  # ⑨ Transactions page (H23, X23, X24): read only, so whoever can see the Ledger tab
  def transactions?
    show?
  end

  # Switch on / off: update access (the checks themselves decide whether switching on is possible)
  def switch?
    update?
  end

  private

  def ledger_available?
    record.fund&.entity&.permissions&.enable_fund_ledger?
  end
end
