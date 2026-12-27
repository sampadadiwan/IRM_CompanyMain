# frozen_string_literal: true

# MCP tool: a fund's unit classes and their fee rates (add-support-assistant-coverage, card ④; H17). The fund
# must be one the user may open; the classes come from FundUnitSettingPolicy's scope (investors: none).
class ListFeeRatesTool < ApplicationMcpTool
  ontology "list_fee_rates"

  def self.call(server_context:, fund_id:)
    user = server_context[:user]
    fund, message = McpRecordLookup.find(user, "Fund", fund_id)
    return error(message) unless fund

    classes = Pundit.policy_scope(user, FundUnitSetting).where(fund_id: fund.id).order(:name)
    json(classes.map do |unit_class|
      { unit_class: unit_class.name, management_fee: unit_class.management_fee&.to_f, setup_fee: unit_class.setup_fee&.to_f,
        carry: unit_class.carry&.to_f, isin: unit_class.isin, gp_units: unit_class.gp_units, hurdle: hurdle_of(unit_class) }
    end)
  end

  # One of the class's own fields, kept as a fraction (0.08); no other key is read
  def self.hurdle_of(unit_class)
    rate = unit_class.json_fields.to_h["hurdle_rate"].presence
    rate && (rate.to_d * 100).to_f
  end
  private_class_method :hurdle_of
end
