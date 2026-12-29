# The investors of an SPV with no login of their own: an approved investor access whose user still exists. An advisor's
# access does not count: SpvMemberNoticeJob told the advisor, not the member. Two queries, whatever the size.
# Worked example E27 — openspec/changes/us-spv-vehicle-and-conversion/business-rules.md
class SpvMembersWithoutLogin
  def self.for(fund)
    return [] unless fund&.spv?

    # The logins of the investor on the outer row. An advisor whose own firm is the member is an ordinary contact there
    # (as InvestorAccess#block_investor_advisor_from_ui), so theirs counts
    logins = InvestorAccess.approved.joins(:user).where("investor_accesses.investor_id = investors.id")
    logins = logins.where("COALESCE(investor_accesses.is_investor_advisor, ?) = ? OR investor_accesses.investor_entity_id = COALESCE(users.advisor_entity_id, users.entity_id)",
                          false, false)
    # investor_accesses: what is left on these investors is advisors and contacts waiting for approval, which the list says
    Investor.where(id: fund.capital_commitments.select(:investor_id)).where.not(logins.arel.exists)
            .includes(:investor_accesses).order(:investor_name, :id).to_a
  end
end
