# frozen_string_literal: true

# ② ⑦ Who counts as an approver of a fund's payout files: active staff of the fund's firm with the Approver role who
# may change the fund (FundPolicy#update?). One rule for the policy's "another approver exists" check (E20), the
# page's "… were notified" note, and the alert recipients (H8, H24).
# Worked examples H8, H9, E20, H24 — openspec/changes/distribution-payout-files/business-rules.md
module PayoutApprovers
  module_function

  # Every such approver except the given user (the maker or downloader). One query for the users and one for their
  # roles; the access check runs per user (a firm has few approvers).
  def for(fund, except_id: nil)
    # preload, not includes: with_role joins roles, and includes would then load only each user's approver role,
    # hiding company_admin from FundPolicy
    candidates = fund.entity.employees.active.with_role(:approver).preload(:roles)
    candidates = candidates.where.not(id: except_id) if except_id
    candidates.to_a.select { |user| user.enable_funds && FundPolicy.new(user, fund).update? }
  end
end
