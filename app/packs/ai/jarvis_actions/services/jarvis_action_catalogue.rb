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
    "send_reminders" => "JarvisSendReminders",
    "create_deal" => "JarvisCreateDeal",
    "update_deal" => "JarvisUpdateDeal",
    "add_deal_investor" => "JarvisAddDealInvestor",
    "move_deal_stage" => "JarvisMoveDealStage",
    "update_deal_activity" => "JarvisUpdateDealActivity",
    "submit_loan_terms" => "JarvisSubmitLoanTerms",
    "approve_loan_terms" => "JarvisApproveLoanTerms",
    "record_loan_draw" => "JarvisRecordLoanDraw",
    "record_loan_receipt" => "JarvisRecordLoanReceipt",
    "add_loan_charge" => "JarvisAddLoanCharge",
    "add_loan_covenant" => "JarvisAddLoanCovenant",
    "record_covenant_test" => "JarvisRecordCovenantTest",
    "request_credit_decision" => "JarvisRequestCreditDecision",
    "approve_credit_decision" => "JarvisApproveCreditDecision",
    "record_fund_borrowing" => "JarvisRecordFundBorrowing"
  }.freeze

  module_function

  def keys = ACTIONS.keys

  # @raise [KeyError] for a name that is not in the list
  def fetch(key) = ACTIONS.fetch(key.to_s).constantize

  def key?(key) = ACTIONS.key?(key.to_s)

  # What Jarvis is told of: a firm without loans or deals is not offered theirs. Only a shorter list: each action still asks its own policy
  def offered(user) = keys.select { |key| fetch(key).offered_to?(user) }

  # Every value any of these actions takes, once, for the plan tool's schema: the voice model needs the names spelled out
  # Actions share names ("amount", "decision"), so each says all it can stand for
  def value_properties(user)
    offered(user).flat_map { |key| fetch(key).fields }.group_by(&:name).transform_values { |fields| { type: "string", description: fields.map(&:label).uniq.join(" / ") } }
  end

  # One line an action, for the plan tool's description
  def words(user)
    offered(user).map { |key| fetch(key) }.map do |action|
      fields = action.fields.map { |field| "#{field.name}#{' (needed)' if field.required}: #{field.about}#{" [one of: #{field.in.join(' | ')}]" if field.in}" }
      "#{action.key} - #{action.about} Values: #{fields.join('; ')}."
    end.join("\n")
  end
end
