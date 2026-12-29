# frozen_string_literal: true

# MCP tool: what the firm owes investors under side letters (add-support-assistant-coverage, card ④; H16).
# Rows come from SideLetterObligationPolicy's scope (empty unless the side-letter agent is on); fulfilment
# counts are one grouped query for the page.
class ListSideLetterObligationsTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_side_letter_obligations"

  def self.call(server_context:, side_letter_id: nil, fund_id: nil, investor_id: nil, side_letter_obligation_id: nil, query: {},
                sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    obligations = lambda do |user|
      scope = Pundit.policy_scope(user, SideLetterObligation)
      scope = scope.where(side_letter_id: side_letter_id.to_i) if side_letter_id.present?
      scope = scope.where(id: side_letter_obligation_id.to_i) if side_letter_obligation_id.present?
      scope = of_source(scope, :fund_id, fund_id.to_i) if fund_id.present?
      scope = of_source(scope, :investor_id, investor_id.to_i) if investor_id.present?
      scope
    end
    counts = nil
    list_response(server_context:, model: SideLetterObligation, query:, sort:, limit:, aggregate:, aggregate_field:,
                  group_by_field:, base: obligations, includes: [:reviewed_by, { side_letter: { capital_commitment: :investor } }]) do |obligation|
      # H16 — fulfilments counted once for every obligation of the same side letters, grouped
      counts ||= ObligationFulfillment.where(side_letter_obligation_id: obligations.call(server_context[:user]).select(:id))
                                      .group(:side_letter_obligation_id).count
      { id: obligation.id, title: obligation.title, obligation_type: obligation.obligation_type,
        next_due_date: obligation.next_due_date, owner_team: obligation.owner_team, review_status: obligation.review_status,
        reviewed_by: obligation.reviewed_by&.full_name, reviewed_on: obligation.reviewed_at&.to_date,
        status: obligation.status, trigger_type: obligation.trigger_type, mfn_relevant: obligation.mfn_relevant,
        source_clause: obligation.source_clause, side_letter_id: obligation.side_letter_id,
        investor: obligation.side_letter&.capital_commitment&.investor&.investor_name,
        fulfilments: counts.fetch(obligation.id, 0), view_link: "/side_letter_obligations/#{obligation.id}" }
    end
  end

  # An obligation hangs off a side letter (its commitment) or off a portfolio investment; both carry the fund and the
  # investor / company, as on the obligation matrix
  def self.of_source(scope, column, id)
    commitments = CapitalCommitment.where(column => id)
    investments = PortfolioInvestment.where((column == :investor_id ? :portfolio_company_id : column) => id)
    scope.where(side_letter_id: SideLetter.where(capital_commitment_id: commitments.select(:id)).select(:id))
         .or(scope.where(sourceable_type: "PortfolioInvestment", sourceable_id: investments.select(:id)))
  end
end
