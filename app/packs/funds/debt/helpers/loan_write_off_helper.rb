# ⑤ What Change value, Write off, settlements and recoveries say on screen, with the figures before and after.
# Worked examples H56, H57, X36 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanWriteOffHelper
  # Which action fits what happened, in both popups
  VALUE_GUIDE = [
    ["You expect less money back, or more, but some may still come", "Change value. The borrower still owes everything"],
    ["Part or all of the money is lost for good", "Write off, once the loan is in default. The fund stops counting it as owed. If the borrower pays later, record it as a recovery"],
    ["The borrower pays part to end the loan", "Record receipt first, as part of a settlement. Then write off the rest"],
    ["You agree with the borrower that it never has to pay part of it", "Restructure, then Forgive part of the loan"],
    ["The borrower gets more time or a new rate", "Change terms. What is owed stays the same"]
  ].freeze

  # Labels in the receipts list; an ordinary receipt has none
  RECEIPT_KINDS = {
    "settlement" => ["Settlement", "Paid to end the loan for less than was owed, so all of it reduced principal"],
    "recovery" => ["Recovery", "Received after the loan was written off, so all of it is the fund’s income"],
    "forgiven" => ["Forgiven", "Agreed in a restructure. No money came in, and the borrower never has to pay it"],
    "added" => ["Added to the loan", "Agreed in a restructure. No money came in: unpaid interest became part of the principal"],
    "swapped" => ["Swapped for shares", "Agreed in a restructure. No money came in: part of the loan became shares in the borrower"]
  }.freeze

  def loan_receipt_kind(receipt) = RECEIPT_KINDS[receipt.kind]

  # Units without needless zeros: "4,00,000" or "1,234.5"
  def loan_units(units, currency) = number_with_delimiter(number_with_precision(units, precision: 4, strip_insignificant_zeros: true), **loan_unit_format(currency))

  # An amount for a form field, as typed: "16000000" or "0.5"
  def loan_typed_amount(cents) = cents && (cents.to_d / 100).to_s("F").delete_suffix(".0")

  def loan_value_guide
    rows = VALUE_GUIDE.map { |what, action| tag.tr(tag.td(what) + tag.td(action)) }
    tag.div(class: "table-responsive") do
      tag.table(class: "table table-bordered align-middle mb-0", id: "loan_value_guide") do
        tag.thead(tag.tr(tag.th("What happened") + tag.th("What to do"))) + tag.tbody(safe_join(rows))
      end
    end
  end

  # A settlement or a recovery in the Record receipt popup, as [icon, sentence]
  def loan_write_off_receipt_effects(loan, plan)
    plan.recovery ? recovery_effects(loan, plan) : settlement_effects(loan, plan)
  end

  # Reverse popup for a recovery: it settled no payment and sold nothing
  def loan_reverse_recovery_summary(receipt)
    loan = receipt.loan
    fs_action_summary([
                        ["red", "ti-coins", "#{loan_money(receipt.gross_cents, loan.currency)} leaves the fund's income", "Its income entry is removed"],
                        ["grey", "ti-lock", "The loan stays closed", "What was written off stays written off"],
                        ["grey", "ti-list-details", "The receipt stays on record", "Shown as reversed, with your reason"]
                      ], intro_action: "Reverse receipt")
  end

  # What a credit decision does. Sending it only asks, so whoever sends it reads that nothing has changed yet
  def loan_decision_effects(decision, cards)
    return fs_action_summary(cards, intro_action: "Approve") if decision.status == "requested"

    fs_action_summary(cards, intro_action: "Send for approval",
                             intro: ["Once approved", safe_join([tag.strong("Send for approval"), " only asks. Nothing changes until an approver agrees. Then:"])])
  end

  # H56
  def loan_value_summary(loan, decision, pct)
    loan_decision_effects(decision, [
                            ["amber", "ti-chart-line", "The loan is valued at #{loan_money(decision.amount_cents, loan.currency)}#{" from #{l(decision.effective_on)}" if decision.effective_on}",
                             pct ? "That expects #{loan_pct(pct)} of the principal back" : "In every fund listed here"],
                            ["blue", "ti-building-bank", "Fund value, returns and loan ratios follow", "They use the new value as soon as it is approved"],
                            ["grey", "ti-cash", "#{loan.borrower_name} still owes everything", "Payments, interest and days late don't change"],
                            ["green", "ti-arrow-back-up", "It can be changed again", "Send another value for approval, for the same date or a later one"]
                          ])
  end

  # H57
  def loan_write_off_summary(loan, decision, sums)
    loan_decision_effects(decision, [
      ["red", "ti-building-bank", "#{loan_money(sums.amount, loan.currency)} of principal is given up", "The fund’s holding sells those units for nothing, so their cost becomes a loss"],
      (["red", "ti-calendar-off", "#{loan_money(sums.unpaid_income, loan.currency)} of unpaid interest and fees is given up", "Those payments show as Written off and are no longer overdue"] if sums.everything? && sums.unpaid_income.positive?),
      if sums.everything?
        ["grey", "ti-lock", "The loan closes", "Money that still comes is recorded as a recovery, which is income"]
      else
        ["blue", "ti-calendar", "The loan stays open", "Payments already due stay owed. Later ones are worked out again on #{loan_money(sums.left, loan.currency)}"]
      end,
      ["green", "ti-receipt", "Money already received doesn't change", "An approver can undo the write-off until more money arrives"]
    ].compact)
  end

  private

  # Units are grouped the way the currency's amounts are
  def loan_unit_format(currency) = currency == "INR" ? { delimiter_pattern: /(\d+?)(?=(\d\d)+(\d)(?!\d))/ } : {}

  def in_fund_currency(loan, cents, rate) = rate ? " as #{loan_money((cents * rate).round, loan.fund.currency)}, at #{loan_fx_rate(rate)}" : ""

  def recovery_effects(loan, plan)
    [["ti-coins text-success", "#{loan_money(plan.recovery, loan.currency)} is added to the fund’s income#{in_fund_currency(loan, plan.recovery, plan.rate)}, labelled Recovery."],
     ["ti-lock text-secondary", "The loan stays closed. What was written off, and the loss on it, don’t change."]]
  end

  def settlement_effects(loan, plan)
    lines = [["ti-building-bank text-primary", "#{loan_money(plan.principal, loan.currency)} is principal: the loan and the fund’s holding fall by that share. None of it is income."]]
    lines << ["ti-arrows-exchange text-primary", "The holding may show a gain or loss on it, from the change in the exchange rate since the money was lent."] if plan.rate
    lines << ["ti-clock-exclamation text-danger", "#{loan_money(plan.overdue_cents, loan.currency)} stays overdue, from #{l(plan.overdue_from)}."] if plan.overdue_cents.positive?
    lines << ["ti-arrow-right text-info", "Next, write off what the borrower won’t pay. That gives up the rest of the principal and the unpaid interest, and closes the loan."] unless plan.closes
    lines << ["ti-lock text-secondary", "The loan is repaid and closes."] if plan.closes
    lines
  end
end
