# ⑦ The Filings tab of one US SPV: its first sale date, SEC number and offering amount.
# Worked examples E12, X7 — openspec/changes/us-spv-filings/business-rules.md
class SpvOfferingPolicy < ApplicationPolicy
  def show?
    SpvFilingAccess.fund_viewable?(user, record.fund)
  end

  def update?
    SpvFilingAccess.fund_editable?(user, record.fund)
  end

  # Confirm, change or reject the first sale
  def first_sale?
    update?
  end

  def refresh?
    update?
  end

  def close?
    update? && record.closed_on.nil?
  end
end
