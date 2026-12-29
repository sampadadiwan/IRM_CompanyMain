# The investors of an SPV with no login, so SpvMemberNoticeJob had nobody to tell. The same rule as
# Investor#notification_users: an approved investor access whose user still exists. Two queries, whatever the size.
# Worked example E27 — openspec/changes/us-spv-vehicle-and-conversion/business-rules.md
class SpvMembersWithoutLogin
  def self.for(fund)
    return [] unless fund&.spv?

    # The logins of the investor on the outer row
    logins = InvestorAccess.approved.joins(:user).where("investor_accesses.investor_id = investors.id")
    # investor_accesses: what is left on these investors is contacts waiting for approval, which the list says
    Investor.where(id: fund.capital_commitments.select(:investor_id)).where.not(logins.arel.exists)
            .includes(:investor_accesses).order(:investor_name, :id).to_a
  end
end
