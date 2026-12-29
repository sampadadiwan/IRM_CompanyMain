# frozen_string_literal: true

# MCP tool: are a fund's rules sound, do they reach everyone, what does the next run need, what changed (FundFormulaChecks).
# Surface generated from the `fund_formula` ontology. It reads: no formula is run, tried or changed, and no rule's text is returned.
class CheckFundFormulasTool < ApplicationMcpTool
  ontology "check_fund_formulas"

  # Staff who may open fund formulas. Never an investor or an advisor; which funds is decided for each call
  def self.accessible_by?(user) = FundFormulaChecks.for?(user)

  def self.call(server_context:, fund_id:, view:, **asked)
    result = FundFormulaChecks.new(user: server_context[:user], fund_id:, view:, **asked).call
    result[:error] ? error(result[:error]) : json(result)
  end
end
