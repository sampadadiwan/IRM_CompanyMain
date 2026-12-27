# frozen_string_literal: true

# What the deal lookups (list_deal_pipeline, list_deal_steps) read the same way: which deal is meant, which of its investors the user may see, and
# who is still in it.
module DealPipelineReading
  WHO = %w[still_in declined all].freeze
  WHO_REFUSED = "who must be one of: #{WHO.join(', ')}.".freeze
  # A deal keeps its own list of statuses; these two are what a finished investor is called
  COMPLETED = %w[Complete Completed].freeze
  NAME_ONE = "Give deal_id (find it with list_deals) or deal_investor_id."
  OTHER_DEAL = "That investor's row is on another deal. Give one of the two ids, not both."

  module_function

  # The deal asked about, by its own id or by one of its investors' rows
  # @return [Array(Deal, DealInvestor, String)] the deal, the row when one was named, or the reason there is none
  def find(user, deal_id: nil, deal_investor_id: nil)
    return [nil, nil, NAME_ONE] if deal_id.blank? && deal_investor_id.blank?
    # Investors and their advisors never read the firm's pipeline
    return [nil, nil, McpRecordLookup::NOT_FOUND] if user.curr_role_investor?

    if deal_investor_id.present?
      row, message = McpRecordLookup.find(user, "DealInvestor", deal_investor_id)
      return [nil, nil, message] unless row
      return [nil, nil, OTHER_DEAL] if deal_id.present? && deal_id.to_i != row.deal_id
    end
    # X7 — another firm's deal (or one this user may not open) reads as not found
    deal, message = McpRecordLookup.find(user, "Deal", row ? row.deal_id : deal_id)
    deal ? [deal, row, nil] : [nil, nil, message]
  end

  # The deal's investors this user may see, each once (the scope joins access rights and can give a row twice)
  # @return [ActiveRecord::Relation<DealInvestor>]
  def investors(user, deal, who: "all")
    may_see = Pundit.policy_scope!(user, DealInvestor).unscope(:order).reselect(DealInvestor.arel_table[:id])
    rows = DealInvestor.where(deal_id: deal.id, id: may_see)
    case who.to_s
    when "still_in" then rows.where.not(status: DealInvestor::DECLINED)
    when "declined" then rows.where(status: DealInvestor::DECLINED)
    else rows
    end
  end

  # @return [String, nil] an amount in the deal's currency
  def money(deal, cents) = (Money.new(cents.to_d.round, deal.currency).format unless cents.nil?)
end
