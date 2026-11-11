class FinancialStatementPolicy < FinancialStatementBasePolicy
  # Generate / Regenerate / Lock change what is published: fund update access
  def regenerate?
    update?
  end

  def lock?
    update?
  end

  def setup?
    update?
  end

  # Fund ledger drill-down (H18, X21): read access to the fund and the entity offers the ledger
  def legs?
    show? && record.fund.entity.permissions.enable_fund_ledger?
  end
end
