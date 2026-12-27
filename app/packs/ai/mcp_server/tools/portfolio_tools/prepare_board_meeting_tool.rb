# frozen_string_literal: true

# MCP tool: what is on record for one company's next board meeting (PortfolioBoardPack).
# Surface generated from the `company_review` ontology.
class PrepareBoardMeetingTool < ApplicationMcpTool
  ontology "prepare_board_meeting"

  # The firm's own reading of its companies and their board papers
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, portfolio_company_id:)
    result = PortfolioBoardPack.new(user: server_context[:user], portfolio_company_id:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
