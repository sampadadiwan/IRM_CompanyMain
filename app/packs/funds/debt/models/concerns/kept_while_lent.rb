# A borrower or instrument a loan uses can't be deleted. Deleting it also deletes the fund's holding, purchases and income,
# while the loan would go on showing money owed.
# Worked example X20 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
module KeptWhileLent
  extend ActiveSupport::Concern

  included do
    # First, before the holdings are deleted. Deleting the whole firm (or the borrower, checked itself) is not stopped here
    before_destroy(prepend: true) { refuse_delete_while_lent unless destroyed_by_association }
  end

  private

  def refuse_delete_while_lent
    return unless LoanMadeRows.used_by_loan?(self)

    errors.add(:base, LoanMadeRows::DELETE_REFUSED)
    throw(:abort)
  end
end
