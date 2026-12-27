# frozen_string_literal: true

# MCP tool: a fund's ledger and its financial statements (LedgerLookup). Surface generated from the `fund_ledger` ontology.
class FundLedgerTool < ApplicationMcpTool
  ontology "fund_ledger"

  # The firm's own staff only: never an investor, an advisor or a relationship manager. Each fund then passes the ledger's own policy
  def self.accessible_by?(user) = LedgerLookup.for?(user)

  def self.call(server_context:, view:, **asked)
    result = LedgerLookup.new(user: server_context[:user], view:, **asked).call
    result[:error] ? error(result[:error]) : json(result)
  end
end
