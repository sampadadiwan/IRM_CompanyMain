# ④ One row per firm and day, so a repeated daily job sends no second email (E29) and a loan it couldn't work out is shown.
# Worked examples E29, E30 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
class LoanDailyRun < ApplicationRecord
  belongs_to :entity
  validates :run_on, presence: true, uniqueness: { scope: :entity_id }
end
