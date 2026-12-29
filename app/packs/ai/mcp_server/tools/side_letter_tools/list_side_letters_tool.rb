# frozen_string_literal: true

# MCP tool: the firm's side letters (add-support-assistant-coverage, card ④). Rows come from SideLetterPolicy's
# scope, which is empty unless the firm's side-letter agent is on; obligation counts are one grouped query.
class ListSideLettersTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_side_letters"

  def self.call(server_context:, fund_ids: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    base = lambda do |user|
      letters = Pundit.policy_scope(user, SideLetter)
      next letters if fund_ids.blank?

      letters.where(capital_commitment_id: CapitalCommitment.where(fund_id: McpListToolSupport.funds_for(user, fund_ids)).select(:id))
    end
    counts = nil
    list_response(server_context:, model: SideLetter, base:, query:, sort:, limit:, aggregate:, aggregate_field:, group_by_field:,
                  includes: [{ capital_commitment: %i[investor fund] }]) do |letter|
      # One grouped COUNT of the firm's obligations, on the first row (the scope is the user's own firm)
      counts ||= SideLetterObligation.where(entity_id: letter.entity_id).group(:side_letter_id).count
      commitment = letter.capital_commitment
      { id: letter.id, investor: commitment&.investor&.investor_name, fund: commitment&.fund&.name,
        folio_id: commitment&.folio_id, executed_at: letter.executed_at, extraction_status: letter.extraction_status,
        obligations: counts.fetch(letter.id, 0) }
    end
  end
end
