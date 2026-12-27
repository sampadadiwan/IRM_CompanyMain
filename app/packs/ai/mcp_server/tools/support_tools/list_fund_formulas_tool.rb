# frozen_string_literal: true

# MCP tool: a fund's allocation formulas (add-support-assistant, new tool 6).
class ListFundFormulasTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_fund_formulas"

  def self.call(server_context:, fund_ids: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil,
                group_by_field: nil)
    list_response(server_context:, model: FundFormula, fund_ids:, query:, sort:, limit:, aggregate:, aggregate_field:,
                  group_by_field:, includes: [:fund]) do |formula|
      { id: formula.id, fund: formula.fund&.name, name: formula.name, rule_type: formula.rule_type, entry_type: formula.entry_type,
        rule_for: formula.rule_for, enabled: formula.enabled, sequence: formula.sequence, roll_up: formula.roll_up, runs_in: runs_in(formula),
        description: formula.description.to_s.truncate(300), tag_list: formula.tag_list, view_link: "/fund_formulas/#{formula.id}" }
    end
  end

  # The statement lines' rule is on, and an ordinary allocation run leaves it out
  def self.runs_in(formula)
    return "nothing: it is switched off" unless formula.enabled

    formula.rule_type == FormulaRule::STATEMENTS ? "only when the financial statements are made" : "every run, unless the run is limited by tag or by accounting and reporting"
  end
  private_class_method :runs_in
end
