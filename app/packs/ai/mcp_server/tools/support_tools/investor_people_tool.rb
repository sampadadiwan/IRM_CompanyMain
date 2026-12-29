# frozen_string_literal: true

# MCP tool: the people at our investors: access, emails, notices, what is shared, and our own team (InvestorPeople).
# Surface generated from the `investor_access` ontology.
class InvestorPeopleTool < ApplicationMcpTool
  ontology "investor_people"

  # Company admins of the firm only, as the All Stakeholder Access screen. Never an investor, nor an advisor acting as one
  def self.accessible_by?(user)
    InvestorPeople.open_to?(user)
  end

  def self.call(server_context:, **asked)
    result = InvestorPeople.new(user: server_context[:user], **asked).call
    result[:error] ? error(result[:error]) : json(result)
  end
end
