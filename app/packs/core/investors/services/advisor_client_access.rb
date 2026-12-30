# What an investor advisor may see of ALL their clients at once: the one shared access check of Advisor KYC Status
# (AdvisorKycStatusReport) and My Clients (MyClientsReport). The rule for both: nothing they would not see by switching
# into each client in turn. The app's own lists know only the client switched into, so the same questions are asked
# here for every client together, in a fixed number of queries.
#
# A right on a fund / opportunity / sale / deal counts only when every answer is yes (docs/rm_removal_plan.md, piece C):
#   1. the advisor still has a grant on the client (a right left behind by a removed grant is not enough)
#   2. the client is an active investor company, not the advisor's own firm
#   3. the module is on for both the client and the grant
#   4. the right names the advisor and that client
#   5. the owning firm has approved the advisor as a contact of that client
#   6. records are matched on that client AND that owner: #investors_for gives the stakeholders, and the caller must
#      always look records up by both ids
# 1 to 3 are InvestorAdvisorPolicy#acts_for_client?.
class AdvisorClientAccess
  # What can be granted to an advisor => the module that shows it
  MODULES = { "Fund" => :enable_funds, "InvestmentOpportunity" => :enable_inv_opportunities,
              "SecondarySale" => :enable_secondary_sale, "Deal" => :enable_deals }.freeze

  def initialize(user)
    @user = user
    @rights = {}
  end

  # The advisor's access rights on owners of this type, one per owner and client, with the owners loaded.
  # includes: associations of the owner to load with it
  def rights(owner_type, includes: :entity)
    @rights[owner_type] ||= begin
      scope = AccessRight.where(owner_type:, user_id: user.id, entity_id: client_ids(owner_type)).includes(:user, owner: includes)
      # A right on a deleted record or on a snapshot fund has no owner here
      scope.to_a.select { |right| right.owner && right.owner.entity_id != right.entity_id && approved_clients.include?([right.owner.entity_id, right.entity_id]) }
           .uniq { |right| [right.owner_id, right.entity_id] }
    end
  end

  # The client's stakeholder records in the firm that owns what this right is on
  def investors_for(right)
    investors_by_client.fetch([right.owner.entity_id, right.entity_id], [])
  end

  # The advisor's grant on a client, which switching into that client needs
  def grant_id(client_id)
    grants_by_client[client_id]&.id
  end

  private

  attr_reader :user

  def grants_by_client
    @grants_by_client ||= InvestorAdvisor.where(user_id: user.id).includes(:entity).index_by(&:entity_id)
  end

  # The client companies whose grant would let this advisor see this kind of record after switching into them
  def client_ids(owner_type)
    grants_by_client.values.select { |grant| InvestorAdvisorPolicy.new(user, grant).acts_for_client?(MODULES.fetch(owner_type)) }.map(&:entity_id)
  end

  # [firm id, client company id] the advisor is approved for. Firm and client together: one firm's approval says
  # nothing about another's.
  def approved_clients
    @approved_clients ||= InvestorAccess.approved.where(user_id: user.id, investor_entity_id: grants_by_client.keys)
                                        .distinct.pluck(:entity_id, :investor_entity_id).to_set
  end

  # Every stakeholder record of the clients in the firms that approved the advisor. Read once for all owner types
  def investors_by_client
    @investors_by_client ||= Investor.where(entity_id: approved_clients.map(&:first).uniq, investor_entity_id: approved_clients.map(&:last).uniq)
                                     .includes(:entity).group_by { |investor| [investor.entity_id, investor.investor_entity_id] }
                                     .slice(*approved_clients)
  end
end
