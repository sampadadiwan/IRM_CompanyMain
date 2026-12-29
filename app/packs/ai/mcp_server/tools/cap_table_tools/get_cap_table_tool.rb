# frozen_string_literal: true

# MCP tool for a portfolio company's cap table: who holds what (CapTableReading, through {PortfolioAssistantDataManager#get_cap_table}), or our
# own share round by round, after a new round and against what our funds hold (CapTableOwnership).
# Surface generated from the `investment` ontology.
class GetCapTableTool < ApplicationMcpTool
  ontology "get_cap_table"

  HOLDERS = "holders"
  VIEWS = [HOLDERS, *CapTableOwnership::VIEWS].freeze

  def self.call(server_context:, portfolio_company_id: nil, view: nil, funding_rounds: nil, group_by_field: nil, raise_amount: nil, pre_money: nil)
    view = view.presence || HOLDERS
    # The enum is advertised, but a client can still send another word: refuse it rather than answer another question
    return error("`#{view}` is not one of: #{VIEWS.join(', ')}.") if VIEWS.exclude?(view)
    return ownership(server_context[:user], view, portfolio_company_id:, raise_amount:, pre_money:, others: [funding_rounds, group_by_field]) unless view == HOLDERS
    return error("portfolio_company_id is needed: find it with list_portfolio_companies.") if portfolio_company_id.blank?
    return error("raise_amount and pre_money are only for view new_round.") if [raise_amount, pre_money].any?(&:present?)

    result = PortfolioAssistantDataManager.new(user: server_context[:user]).get_cap_table(
      portfolio_company_id: portfolio_company_id,
      funding_rounds: funding_rounds,
      group_by_field: group_by_field.presence || :investor_name
    )
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end

  def self.ownership(user, view, others:, **)
    # What a view does not use is refused, never dropped in silence
    return error("funding_rounds and group_by_field are only for view #{HOLDERS}.") if others.any?(&:present?)

    result = CapTableOwnership.new(user:, view:, **).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
  private_class_method :ownership
end
