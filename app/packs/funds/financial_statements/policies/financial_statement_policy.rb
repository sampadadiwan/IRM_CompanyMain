class FinancialStatementPolicy < FinancialStatementBasePolicy
  # E23, X20 — statements are listed only for funds the user may open (show? already needed the fund's
  # show?; the list was firm-wide). add-support-assistant-coverage, card ⑤
  class Scope < FinancialStatementBasePolicy::Scope
    def resolve
      super.where(fund_id: Pundit.policy_scope(user, Fund).unscope(:order).select(:id))
    end
  end

  # Generate / Regenerate / Lock change what is published: fund update access
  def regenerate?
    update?
  end

  def lock?
    update?
  end

  # "Check now" on a locked statement: queues the comparison with today's records (it stores its result on the record)
  def check_drift?
    update? && record.locked?
  end

  def setup?
    update?
  end

  # Fund ledger drill-down (H18, X21): read access to the fund and the entity offers the ledger
  def legs?
    show? && record.fund.entity.permissions.enable_fund_ledger?
  end

  # E90: the ledger support filed at lock — whoever may read the statements and their ledger lines
  def support?
    legs?
  end
end
