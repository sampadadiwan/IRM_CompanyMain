# frozen_string_literal: true

# The fixed list of what Jarvis may do. If an action is not here it can't be done, whatever the model asks for. To add one: write its class
# (JarvisAction) and name it here. To switch one off, take it out: a plan holding it then can't be approved, and a running one stops before it.
module JarvisActionCatalogue
  # Class names, so that Rails can reload the classes in development
  ACTIONS = {
    "create_task" => "JarvisCreateTask",
    "update_task" => "JarvisUpdateTask",
    "complete_task" => "JarvisCompleteTask",
    "create_note" => "JarvisCreateNote",
    "update_note" => "JarvisUpdateNote",
    "create_capital_call" => "JarvisCreateCapitalCall",
    "update_capital_call" => "JarvisUpdateCapitalCall",
    "request_call_approval" => "JarvisRequestCallApproval",
    "generate_call_notices" => "JarvisGenerateCallNotices",
    "approve_capital_call" => "JarvisApproveCapitalCall",
    "send_call_notices" => "JarvisSendCallNotices",
    "create_distribution" => "JarvisCreateDistribution",
    "change_distribution" => "JarvisChangeDistribution",
    "create_stakeholder" => "JarvisCreateStakeholder",
    "update_stakeholder" => "JarvisUpdateStakeholder",
    "create_commitment" => "JarvisCreateCommitment",
    "record_valuation" => "JarvisRecordValuation",
    "record_portfolio_investment" => "JarvisRecordPortfolioInvestment",
    "record_portfolio_cashflow" => "JarvisRecordPortfolioCashflow",
    "create_fund_scenario" => "JarvisCreateFundScenario",
    "send_reminders" => "JarvisSendReminders"
  }.freeze

  module_function

  def keys = ACTIONS.keys

  # @raise [KeyError] for a name that is not in the list
  def fetch(key) = ACTIONS.fetch(key.to_s).constantize

  def key?(key) = ACTIONS.key?(key.to_s)

  # Every value any action takes, once, for the plan tool's schema: the voice model needs the names spelled out
  def value_properties
    keys.flat_map { |key| fetch(key).fields }.uniq(&:name).to_h { |field| [field.name, { type: "string", description: field.label }] }
  end

  # One line an action, for the plan tool's description
  def words
    keys.map { |key| fetch(key) }.map do |action|
      fields = action.fields.map { |field| "#{field.name}#{' (needed)' if field.required}: #{field.about}" }
      "#{action.key} - #{action.about} Values: #{fields.join('; ')}."
    end.join("\n")
  end
end
