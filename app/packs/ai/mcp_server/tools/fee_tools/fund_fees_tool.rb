# frozen_string_literal: true

# MCP tool: a fund's fees, expenses and carry (FundFees). Surface generated from the `fund_fee` ontology.
class FundFeesTool < ApplicationMcpTool
  ontology "fund_fees"

  # Every investor's charge and side letter term is in it: the fund's own staff who may read account entries, never an investor or an advisor
  def self.accessible_by?(user) = FundFees.for?(user)

  def self.call(server_context:, view:, **asked)
    result = FundFees.new(user: server_context[:user], view:, **asked).call
    return error(result[:error]) if result.is_a?(Hash)

    json(result)
  end
end
