# ⑦ One loan's figures in one close, in the loan's currency, with the rate and the receivable in the fund's. Written by
# LoanCloseApprover from LoanCloseBuilder; never changed once the period is closed.
# Worked examples H63, H65 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
class LoanPeriodFigure < ApplicationRecord
  belongs_to :loan_period_close
  belongs_to :loan
  attr_readonly :loan_period_close_id, :loan_id
end
