# frozen_string_literal: true

# MCP tool: every capital call and distribution that is not finished, what it waits for and the money in it (OpenFundWork).
# Surface generated from the `fund_operations` ontology.
class ListCallAndDistributionWorkTool < ApplicationMcpTool
  ontology "list_call_and_distribution_work"

  # The fund's own staff: an investor sees their own calls and payments, never the firm's work
  def self.accessible_by?(user) = !user.curr_role_investor?

  def self.call(server_context:, fund_id: nil, kind: nil)
    # The enum is advertised, but a client can still send another word
    return error("`#{kind}` is not one of: #{OpenFundWork::KINDS.join(', ')}.") if kind.present? && OpenFundWork::KINDS.exclude?(kind)

    result = OpenFundWork.new(user: server_context[:user], fund_id:, kind:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
