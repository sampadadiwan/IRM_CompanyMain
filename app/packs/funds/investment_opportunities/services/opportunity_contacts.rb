# The people an opportunity's notices go to: the contacts of investors with access, who have an approved login and
# follow opportunities (as Investor#notification_users). A fixed number of queries, whatever the number of investors
class OpportunityContacts
  TOPIC = "InvestmentOpportunity".freeze

  def initialize(opportunity)
    @opportunity = opportunity
  end

  # { contacts:, investors: } without loading anyone, for the popup
  def counts
    # joins(:user): a contact whose login was removed is told nothing
    contacts, investors = self.class.accesses.joins(:user).where(investor_id: @opportunity.investors.select(:id))
                              .pick(Arel.sql("COUNT(*)"), Arel.sql("COUNT(DISTINCT investor_accesses.investor_id)"))
    { contacts:, investors: }
  end

  # [[investor, [user, ...]], ...] by name, investors without a contact included
  def by_investor
    @by_investor ||= begin
      # An investor given access twice (by name and by category) is listed, and told, once
      investors = Investor.where(id: @opportunity.investors.select(:id)).order(:investor_name, :id).to_a
      accesses = self.class.accesses.where(investor_id: investors.map(&:id)).includes(user: %i[roles entity]).group_by(&:investor_id)
      investors.map { |investor| [investor, accesses.fetch(investor.id, []).filter_map(&:user)] }
    end
  end

  def each
    by_investor.each { |investor, users| users.each { |user| yield investor, user } }
  end

  # { investor_id => number of contacts }, for a page of interests
  def self.count_by_investor(investor_ids)
    accesses.joins(:user).where(investor_id: investor_ids.uniq).group("investor_accesses.investor_id").count
  end

  def self.accesses
    InvestorAccess.approved.subscribed_to(TOPIC)
  end
end
