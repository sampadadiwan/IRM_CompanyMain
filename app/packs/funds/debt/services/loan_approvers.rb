# ⑤ Who can approve a decision about a fund's loans, by name, so a popup can say whom to ask: the firm's staff with the
# Approver role and edit access to the fund, whoever asks included. The same rule as LoanTermsVersionsController#approvers.
# Worked example H-C — openspec/changes/debt-fund-management/phase4-restructure.md
module LoanApprovers
  # A popup names a few; a firm with more has a list somewhere
  LIMIT = 50

  module_function

  # @return [Array<String>]
  def names(fund)
    people = User.where(entity_id: fund.entity_id).with_role(:approver).order(:first_name).limit(LIMIT).to_a
    # FundPolicy#update? for all of them in two queries: a company admin, or edit access to this fund
    admins = User.where(id: people.map(&:id)).with_role(:company_admin).pluck(:id)
    editors = AccessRight.where(owner_type: "Fund", owner_id: fund.id, user_id: people.map(&:id)).select { |right| right.permissions.set?(:update) }.map(&:user_id)
    people.select { |user| (admins + editors).include?(user.id) }.map(&:full_name)
  end
end
