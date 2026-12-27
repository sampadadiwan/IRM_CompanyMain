# ⑤ What the Credit screens and the decision popup say.
# Worked examples H48, H49, H54–H57, E49, X35 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanCreditHelper
  # Kind => [Actions menu, popup title, icon]
  CREDIT_ACTIONS = {
    "watch" => ["Move to Watch", "Move to Watch", "ti-eye"],
    "default" => ["Mark as Default", "Mark as Default and stop counting interest", "ti-alert-octagon"],
    "performing" => ["Return to performing", "Return to performing", "ti-circle-check"],
    "value" => ["Change value", "Change the value", "ti-chart-line"],
    "write_off" => ["Write off", "Write off", "ti-building-bank"],
    "waiver" => ["Ask for a waiver", "Ask for a covenant waiver", "ti-file-pencil"],
    "restructure" => %w[Restructure Restructure ti-refresh]
  }.freeze
  # A waiver starts beside its breach
  CREDIT_MENU = %w[watch default performing restructure value write_off].freeze
  DECISION_BADGES = { "suggested" => "info", "requested" => "warning", "approved" => "success", "rejected" => "danger", "dismissed" => "secondary",
                      "withdrawn" => "secondary", "undone" => "secondary" }.freeze
  # Over the note in the review popup, by the first step this person can take
  NOTE_LABELS = { "approve" => "Note (needed to reject)", "dismiss" => "Reason to dismiss it", "withdraw" => "Note (optional)", "undo" => "Reason for undoing it" }.freeze
  # What each status means, in the Credit tab
  CREDIT_MEANING = {
    "performing" => "The loan is in order. Interest counts as income as it is earned.",
    "watch" => "Someone is keeping an eye on this loan. Interest still counts, and nothing is held back.",
    "default" => "The borrower still owes every payment, but interest counts as income only when it is received.",
    "restructured" => "The loan runs on renegotiated terms."
  }.freeze

  # The Actions menu's credit items: [kind, label, why it can't be used or nil]
  def loan_credit_menu(loan)
    waiting = loan_requested_decisions(loan).map(&:kind)
    CREDIT_MENU.map do |kind|
      refusal = "Already waiting for approval. See Credit" if kind.in?(waiting)
      [kind, CREDIT_ACTIONS[kind].first, refusal || LoanCreditDecider.refusal(loan, kind)]
    end
  end

  # Decisions waiting for approval on the loan page: read once
  def loan_requested_decisions(loan) = @loan_requested_decisions ||= loan.loan_credit_decisions.where(status: "requested").includes(:requested_by).to_a

  # Opens loan_credit_decisions/_modal. return_to: "credit" on the fund's Credit screen, nil on the loan page
  def loan_credit_link(label, path, icon: nil, colour: "primary", **)
    link_to(path, class: "btn btn-sm btn-outline-#{colour} d-inline-flex align-items-center gap-1 text-nowrap", data: { turbo_frame: "loan_credit_decision_frame" }, **) do
      safe_join([(tag.i(class: "ti #{icon}") if icon), label].compact)
    end
  end

  # The button beside an open decision, by who is looking
  def loan_decision_button(decision, return_to: nil)
    label = decision.requested? && policy(decision).approve? ? "Approve" : "Review"
    loan_credit_link(label, review_loan_credit_decision_path(decision, { return_to: }.compact), icon: label == "Approve" ? "ti-check" : "ti-eye", id: "review_#{dom_id(decision)}")
  end

  # What this person can do with the decision as it is now. Reject comes with approve
  def loan_decision_steps(decision)
    rules = policy(decision)
    steps = []
    steps << "approve" if decision.requested? && rules.approve?
    steps << "dismiss" if decision.suggested? && rules.dismiss?
    steps << "withdraw" if decision.requested? && rules.withdraw?
    # Its summary says why when it can't be undone now
    steps << "undo" if decision.approved? && rules.undo? && LoanCreditDecider.undo_refusal(decision).nil?
    steps
  end

  def loan_decision_badge(decision)
    colour = DECISION_BADGES.fetch(decision.status)
    tag.span(decision.status_label, class: "badge bg-#{colour}-subtle text-#{colour}")
  end

  # "Asked for by Meera Iyer on 31/03/2027", or that CapHive suggested it
  def loan_decision_origin(decision)
    return "Suggested by CapHive on #{l(decision.created_at.to_date)}" if decision.requested_by.nil?

    "Asked for by #{decision.requested_by.full_name} on #{l(decision.requested_at.to_date)}"
  end

  # Who ended it, when and why
  def loan_decision_outcome(decision)
    return if decision.open?

    who = decision.decided_by&.full_name || "CapHive"
    # An undone one keeps its approver; who undid it is in History
    verb = decision.undone? ? "Approved" : decision.status_label
    "#{verb} by #{who}#{" on #{l(decision.decided_at.to_date)}" if decision.decided_at}"
  end

  # "₹1,60,00,000.00 from 31/03/2027"
  def loan_decision_what(decision, currency)
    amount = if decision.restructure? then decision.restructure_words
             elsif decision.amount_cents then loan_money(decision.amount_cents, currency)
             end
    [amount, "from #{l(decision.effective_on)}", ("to #{l(decision.until_on)}" if decision.until_on)].compact.join(" ")
  end

  # Who decides next, under the popup's fields
  def loan_credit_approval_note(loan, kind)
    return "This takes effect as soon as you save it. It needs no approval." if LoanCreditDecider.immediate?(loan, kind)

    return loan_restructure_approval_note(loan) if kind == "restructure"

    "Nothing changes until someone with the Approver role, who can edit this fund, approves it. If that is you, you can approve it yourself."
  end
end
