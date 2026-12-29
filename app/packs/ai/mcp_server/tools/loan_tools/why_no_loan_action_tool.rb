# frozen_string_literal: true

# MCP tool: why something can't be done on a loan, in the words its screens refuse with, or that nothing stops it.
# Every answer comes from the check that runs when the button is pressed; nothing is saved.
# Worked examples H-MG, X-MB, X-MD — openspec/changes/debt-fund-management/phase7-assistant.md § 5
class WhyNoLoanActionTool < ApplicationMcpTool
  extend McpLoanSupport

  ontology "why_no_loan_action"

  # What the model may ask about => the button's name
  ACTIONS = { "draw" => "Record draw", "receipt" => "Record receipt", "change_terms" => "Change terms",
              **LoanCreditHelper::CREDIT_ACTIONS.slice(*LoanCreditHelper::CREDIT_MENU).transform_values(&:first),
              "delete_loan" => "Delete loan", "edit_purchase" => "Edit or delete the purchase", "edit_sale" => "Edit or delete the sale" }.freeze
  ROWS = %w[edit_purchase edit_sale].freeze

  # Who made an investment row => [why it is locked, where it is changed], as its page says (portfolio_investments/show)
  LOCKED = {
    "draw" => ["This purchase was created by a loan draw, so it can't be edited or deleted here", "Open the loan and choose Correct beside the draw. That updates both"],
    "receipt" => ["This sale was created by a loan receipt, so it can't be edited or deleted here", "Open the loan and choose Reverse beside the receipt"],
    "write_off" => ["This sale was created by a loan write-off, so it can't be edited or deleted here", "Open the loan, then Credit. Under Past decisions, click Review beside the write-off, then Undo write-off. An approver can do that until more money arrives"],
    "restructure" => ["This entry was created by a loan restructure, so it can't be edited or deleted here",
                      "Open the loan, then Credit. Under Past decisions, click Review beside the restructure, then Undo restructure. An approver can do that until another payment, draw or change is recorded on the loan"]
  }.freeze

  def self.call(server_context:, action:, loan_id: nil, portfolio_investment_id: nil, on_date: nil)
    dates = loan_dates(on_date, nil)
    # X-MD
    problem = unknown_value("action", action, ACTIONS.keys)
    return error(problem || dates) if problem || dates.is_a?(String)

    user = server_context[:user]
    return locked_row(user, portfolio_investment_id) if portfolio_investment_id.present?
    return error("Give loan_id, or portfolio_investment_id for a purchase or sale") if loan_id.blank?

    # X-MB
    loan, message = loan_record(user, loan_id)
    return error(message) unless loan

    json(answer(user, loan, action.to_s, dates.first || Time.zone.today))
  end

  def self.answer(user, loan, action, date)
    # A loan's own purchases and sales are always locked, whoever asks
    if ROWS.include?(action)
      why, instead = LOCKED.fetch(action == "edit_purchase" ? "draw" : "receipt")
      return reply(loan, ACTIONS.fetch(action), [why], instead)
    end

    reasons = refusals(loan, action, date)
    # The loan's own reason comes first: with edit access it would still be there
    reasons << "You need edit access to this fund" unless LoanPolicy.new(user, loan).record?
    reply(loan, ACTIONS.fetch(action), reasons)
  end

  def self.reply(loan, action, reasons, instead = nil)
    { **loan_name(loan), action:, can_be_done: reasons.empty?, reasons: reasons.presence, what_to_do: instead,
                         message: ("Nothing on this loan stops it" if reasons.empty?), view_link: loan_link(loan) }.compact
  end

  # @return [Array<String>] in the screens' own words
  def self.refusals(loan, action, date)
    case action
    when "draw" then LoanDrawCheck.new(loan, on: date).refusals
    when "receipt" then receipt_refusals(loan, date)
    when "change_terms" then terms_refusals(loan)
    when "delete_loan" then loan.loan_draws.any? ? ["Money has been lent on this loan, so it can't be deleted."] : []
    else credit_refusals(loan, action)
    end
  end

  # Only what the loan or the date refuses: the smallest amount, kept on account, asks nothing about the split
  def self.receipt_refusals(loan, date)
    LoanReceiptPoster.preview(loan, { received_on: date, cash_cents: 1, tax_cents: 0, excess_use: "on_account", client_token: SecureRandom.uuid }).errors
  end

  # The loan page offers Change terms once terms are approved and no newer version waits
  def self.terms_refusals(loan)
    latest = loan.latest_version
    return ["Version #{latest.version_no} of the terms is waiting for approval"] if latest&.submitted?

    loan.active_version ? [] : ["The first terms are not approved yet. Finish them and send them for approval"]
  end

  # As the Actions menu (LoanCreditHelper#loan_credit_menu)
  def self.credit_refusals(loan, kind)
    waiting = loan.loan_credit_decisions.exists?(status: "requested", kind:)
    [LoanCreditDecider.loan_refusal(loan) || ("Already waiting for approval. See Credit" if waiting) || LoanCreditDecider.refusal(loan, kind)].compact
  end

  # From the page of a purchase or sale: which loan made it, and where it is changed
  def self.locked_row(user, id)
    row, message = McpRecordLookup.find(user, "PortfolioInvestment", id)
    return error(message) unless row

    maker = LoanMadeRows.maker_of(row)
    return error("This purchase or sale wasn't made by a loan, so no loan stops it from being changed") if maker.nil?

    # X-MB — the loan itself must be one this user may open
    loan, message = loan_record(user, maker.loan_id)
    return error(message) unless loan

    why, instead = LOCKED.fetch(made_by(maker))
    json(reply(loan, ACTIONS.fetch(row.quantity.to_d.negative? ? "edit_sale" : "edit_purchase"), [why], instead))
  end

  def self.made_by(maker)
    case maker
    when LoanDraw then "draw"
    when LoanCreditDecision then "write_off"
    else maker.non_cash? ? "restructure" : "receipt"
    end
  end
end
