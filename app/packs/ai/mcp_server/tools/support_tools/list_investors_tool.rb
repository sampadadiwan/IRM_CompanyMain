# frozen_string_literal: true

# MCP tool: the fund manager's investors (add-support-assistant, new tool 1). Surface from the
# `investor` ontology; rows from the user's Pundit scope.
class ListInvestorsTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_investors"

  def self.call(server_context:, fund_ids: nil, not_spoken_to_days: nil, with_commitment: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    return error("not_spoken_to_days is a number of days, 1 or more.") if not_spoken_to_days.present? && !not_spoken_to_days.to_i.positive?

    base = lambda do |user|
      investors = Pundit.policy_scope(user, Investor)
      investors = quiet_for(investors, not_spoken_to_days.to_i) if not_spoken_to_days.present?
      committed_only = ActiveModel::Type::Boolean.new.cast(with_commitment)
      next investors if fund_ids.blank? && !committed_only

      commitments = fund_ids.present? ? CapitalCommitment.where(fund_id: McpListToolSupport.funds_for(user, fund_ids)) : commitments_seen_by(user)
      investors.where(id: commitments.select(:investor_id))
    end
    # The days of all the rows' notes are read together
    days = {}
    list_response(server_context:, model: Investor, base:, query:, sort:, limit:, aggregate:, aggregate_field:, group_by_field:,
                  prepare: ->(rows) { days = LastContact.note_days(server_context[:user], rows) }) do |investor|
      { id: investor.id, investor_name: investor.investor_name, category: investor.category, city: investor.city,
        tag_list: investor.tag_list, investor_access_count: investor.investor_access_count,
        unapproved_investor_access_count: investor.unapproved_investor_access_count,
        last_note_on: LastContact.on(server_context[:user], investor, days:) || LastContact::NEVER,
        view_link: "/investors/#{investor.id}" }
    end
  end

  # Who to Contact Next's own list (IrDashboardWidgetsHelper): no note for longer than this many days, or none ever. Portfolio companies are
  # not investors to speak to
  def self.quiet_for(investors, days)
    investors.not_interacted(days).or(investors.where(last_interaction_date: nil)).where("investors.category IS NULL OR investors.category <> ?", "Portfolio Company")
  end

  def self.commitments_seen_by(user)
    CapitalCommitment.where(id: Pundit.policy_scope(user, CapitalCommitment).unscope(:order).reselect(CapitalCommitment.arel_table[:id]))
  end
end
