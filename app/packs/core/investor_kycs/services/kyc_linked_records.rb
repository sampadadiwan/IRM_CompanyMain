# The KYCs linked to an interest in an opportunity, a deal investor or an interest in a secondary sale, and who sees them
# because of that. Commitments keep their own rule (InvestorKyc.for_investor_advisor, InvestorKycPolicy.staff_visible_kycs).
class KycLinkedRecords
  # What carries the KYC, and what the access right is on
  LINKS = {
    ExpressionOfInterest => ["InvestmentOpportunity", :investment_opportunity_id],
    DealInvestor => ["Deal", :deal_id],
    Interest => ["SecondarySale", :secondary_sale_id]
  }.freeze

  def self.linked?(kyc)
    LINKS.each_key.any? { |model| model.exists?(investor_kyc_id: kyc.id) }
  end

  # The ids of the KYCs an advisor may open: of a client whose contact they are (approved), linked to an opportunity,
  # deal or sale they were given access to for that client. The right is the client's (its entity_id), so access for one
  # client never opens another's KYC.
  def self.ids_for_advisor(user, across_all_entities: false)
    LINKS.flat_map do |model, (owner_type, foreign_key)|
      rights = "INNER JOIN access_rights ON access_rights.owner_type = '#{owner_type}' " \
               "AND access_rights.owner_id = #{model.table_name}.#{foreign_key} " \
               "AND access_rights.entity_id = investors.investor_entity_id AND access_rights.deleted_at IS NULL"
      records = model.joins(:investor_kyc, investor: :investor_accesses).joins(rights)
                     # The record names the KYC, but it must be this client's own: never another investor's
                     .where("investor_kycs.investor_id = #{model.table_name}.investor_id AND investor_kycs.entity_id = #{model.table_name}.entity_id")
                     .where(access_rights: { user_id: user.id })
                     .merge(InvestorAccess.approved_for_user(user, across_all_entities:))
      # In a sale an advisor acts as one side; an interest is the buyer's
      records = records.where(access_rights: { metadata: "Buyer" }) if model == Interest
      # Switched into one client: that client's only
      records = records.where(investors: { investor_entity_id: user.entity_id }) unless across_all_entities
      records.unscope(:order).distinct.pluck("#{model.table_name}.investor_kyc_id")
    end.uniq
  end

  # The same for the firm's own staff: linked to an opportunity, deal or sale they have an access right on
  def self.for_staff(entity_id:, user_id:)
    LINKS.map do |model, (owner_type, foreign_key)|
      owner_ids = AccessRight.where(entity_id:, user_id:, owner_type:).select(:owner_id)
      model.where(entity_id:, foreign_key => owner_ids).where.not(investor_kyc_id: nil).unscope(:order).select(:investor_kyc_id)
    end
  end
end
