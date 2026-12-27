# ⑤ What the Restructure popup, its approval and the loan page say. Figures come from LoanRestructurePlan#figures, as text, so
# a request shows the same whether it is being typed or was approved a year ago.
# Worked examples H-A–H-F, E-A, E-H, E-M — openspec/changes/debt-fund-management/phase4-restructure.md
module LoanRestructureHelper
  # What happened → what to do instead, on the first step
  OTHER_ACTIONS = [
    ["Money came in", "Record receipt"],
    ["A draw was typed wrongly", "Correct, beside the draw"],
    ["You expect to lose money, but the borrower still owes it all", "Change value"],
    ["The money is lost, but you haven’t let the borrower off", "Mark as Default, then Write off"],
    ["A charge should not be paid", "Cancel charge, beside the charge"]
  ].freeze
  TIPS = {
    on: "The day the new deal starts. Interest changes from this day, even if it is approved later. Not in the future, and not before the last payment or draw",
    principal: "Principal is the money lent, without interest. Late principal is reduced first",
    forgive_dues: "Payments already due. What was received against them stays received",
    add_dues: "Interest and charges already due. Late principal isn’t listed: it is already part of the loan",
    worth: "Your estimate, used for the fund’s value. The approver checks it",
    share_name: "The swapped shares get a line of their own, so shares of this borrower you already hold keep their cost and value",
    share_price: "The price of one share on that day",
    final_loss: "Money the fund can’t get back. Accountants call it a realised loss",
    paper_loss: "Worth less than it cost, but could still recover. Accountants call it unrealised"
  }.freeze

  # ---------- Step 1 ----------

  # [choice, what it is, what it does, an example with this loan's own figures]
  def loan_restructure_choices(loan)
    borrower = loan.borrower_name
    owed = loan.outstanding_cents
    part = (owed / 6).round(-7)
    part = (owed / 6).round if part.zero?
    late = LoanRestructurePlan.new(loan, choice: "add", on: nil, principal_cents: nil).payable.sum(0.to_d, &:income)
    money = ->(cents) { loan_money(cents, loan.currency) }
    [
      ["terms", "New terms", "More time, a new rate or new dates. The same amount is owed.", "Example: the rate falls from 16% to 12%."],
      ["forgive", "Forgive part of the loan", "The borrower never has to pay that part. The fund takes the loss.",
       "Example: #{borrower} owes #{money.call(owed)}. You forgive #{money.call(part)}; it owes #{money.call(owed - part)}."],
      ["add", "Add unpaid interest to the loan", "#{borrower} still owes it, but later, and pays interest on it.",
       late.positive? ? "Example: #{money.call(late)} is unpaid. The loan grows to #{money.call(owed + late)}." : "No interest is overdue on this loan today, so there is nothing to add."],
      ["swap", "Swap for shares", "The fund gives up part of the loan and gets shares in the borrower.", "Example: #{money.call(part)} of loan becomes 20,000 shares."]
    ]
  end

  # H-B: over the ordinary Change terms popup
  def loan_new_terms_note(loan)
    late = " and the #{loan_money(loan.overdue_cents, loan.currency)} overdue stays overdue" if loan.overdue_cents.positive?
    "The amount owed stays #{loan_money(loan.outstanding_cents, loan.currency)}#{", #{late.strip}" if late}. To change either, go back to Actions, Restructure and choose Forgive or Add unpaid interest."
  end

  # ---------- Step 2 ----------

  def loan_restructure_intro(loan, choice)
    borrower = loan.borrower_name
    { "forgive" => "#{borrower} never has to pay what you forgive. The fund takes the loss.",
      "add" => "#{borrower} still owes this money, but pays it at the end, with interest on it. No cash moves.",
      "swap" => "The fund gives up part of the loan and gets shares in #{borrower} instead. That part is never repaid in cash." }.fetch(choice)
  end

  # What a listed payment is: "interest", or the name of the charge
  def loan_restructure_due_name(due)
    return loan_charge_name(due).downcase_first if due.kind == "charge"

    due.fee_cents.positive? ? "interest and fees" : "interest"
  end

  # E-H: when the interest was never counted, adding or forgiving it changes no income
  def loan_restructure_held_note(loan)
    "Interest isn’t counted as income on this loan since #{l(loan.non_accrual_from)}. That doesn’t change: it counts again only after Return to performing." if loan.interest_stopped?
  end

  # Below the fields, for whoever sends it
  def loan_restructure_approval_note(loan)
    names = LoanApprovers.names(loan.fund)
    return "Nothing changes until this is approved. Nobody has both the Approver role and edit access to this fund yet: ask your administrator." if names.empty?

    "Nothing changes until this is approved. #{names.first(3).to_sentence(last_word_connector: ', or ', two_words_connector: ' or ')}#{" or #{pluralize(names.size - 3, 'other')}" if names.size > 3} can approve."
  end

  # The other action people mix it up with
  def loan_restructure_instead(choice)
    { "forgive" => "Money lost, but you don’t want to let the borrower off? Use Write off, once the loan is in default. A later payment is then recorded as a recovery.",
      "add" => "Only want to give more time? Use New terms.",
      "swap" => "Shares received as well as full repayment? Add them in Investments." }.fetch(choice)
  end

  # ---------- Before and after ----------

  # [id, label, today, after approval, tooltip or nil]
  def loan_restructure_rows(decision, figures)
    loan = decision.loan
    swap = decision.choice == "swap"
    own = ->(cents) { cents.nil? ? "–" : loan_money(cents.to_d, loan.currency) }
    fund = ->(cents) { cents.nil? ? "–" : loan_money(cents.to_d, loan.fund.currency) }
    units = ->(count) { "#{loan_units(count.to_d, loan.currency)} units" }
    pair = ->(key, show) { figures.fetch(key).map(&show) }
    [
      ["outstanding", "Outstanding", *pair.call("owed", own)],
      ["overdue", "Overdue", *pair.call("overdue", own)],
      *loan_restructure_payment_rows(decision, figures, own),
      ["units", swap ? "Loan holding: units" : "Fund’s holding", *pair.call("units", units)],
      ["cost", swap ? "Loan holding: cost" : "What the holding cost", *pair.call("cost", fund)],
      ["value", swap ? "Loan holding: worth" : "What the holding is worth", *pair.call("value", own)],
      *(loan_restructure_share_rows(loan, figures["shares"]) if swap),
      ["final_loss", "Final loss", loan_money(0, loan.fund.currency), fund.call(figures["loss"]), TIPS[:final_loss]],
      ["paper_loss", swap ? "Paper loss, both together" : "Paper loss", *pair.call("paper", ->(cents) { loan_paper_loss(cents, loan.fund.currency) }), TIPS[:paper_loss]]
    ]
  end

  # Worth more than it cost is a gain, and must not read as a loss
  def loan_paper_loss(cents, currency)
    return "–" if cents.nil?

    cents.to_d.negative? ? "#{loan_money(cents.to_d.abs, currency)} gain" : loan_money(cents.to_d, currency)
  end

  # ---------- What happens, and what stays ----------

  def loan_restructure_effects(decision, figures)
    loan_decision_effects(decision, send(:"loan_#{decision.choice}_effects", decision.loan, figures))
  end

  def loan_restructure_unchanged(decision, figures)
    loan = decision.loan
    late = figures["overdue"].last.to_d
    rate = loan.active_version.uploaded? ? "The payment list" : "The rate (#{loan_rate(loan.active_version)}) and the end date"
    lent = "The #{loan_money(loan.drawn_cents, loan.currency)} lent, every receipt, and every payment already paid"
    [
      lent, rate,
      ("The #{loan_money(late, loan.currency)} overdue.#{' To swap it too, add it to the loan first' if decision.choice == 'swap'}" if late.positive?),
      ("Any #{loan.borrower_name} shares the fund already holds: their number, cost and value" if decision.choice == "swap"),
      loan_restructure_held_note(loan)
    ].compact
  end

  # E-M: forgiving doesn't lower these payments
  def loan_full_amount_note
    "This loan’s interest is charged on the full amount lent, so the payments don’t change. To lower them, agree new terms next."
  end

  # ---------- Approving ----------

  def loan_review_title(decision)
    borrower = decision.loan.borrower_name
    return "Approve this restructure? #{borrower}" if decision.restructure? && decision.requested? && policy(decision).approve?

    "#{decision.restructure? ? LoanCreditDecision::CHOICES.fetch(decision.choice) : decision.label}: #{borrower}"
  end

  # "If you approve, …", in one sentence
  def loan_restructure_consequence(decision, figures)
    loan = decision.loan
    own = ->(key) { loan_money(figures[key].to_d, loan.currency) }
    case decision.choice
    when "forgive"
      loss = figures["loss"].to_d
      total = loan_money(figures["principal"].to_d + figures["income"].to_d, loan.currency)
      "If you approve, #{loan.borrower_name} never has to pay #{total}#{", and the fund records a final loss of #{loan_money(loss, loan.fund.currency)}" if loss.positive?}."
    when "add" then "If you approve, #{own.call('added')} of unpaid interest stops being late and becomes part of the loan. #{loan.borrower_name} still owes it."
    when "swap" then "If you approve, #{own.call('principal')} of the loan is never repaid in cash. The fund gets #{loan_share_count(figures)} shares worth #{loan_money(figures.dig('shares', 'value').to_d, figures.dig('shares', 'currency'))} instead."
    end
  end

  # What only a person can check
  def loan_restructure_checks(decision, figures)
    loan = decision.loan
    own = ->(cents) { loan_money(cents.to_d, loan.currency) }
    agreed = case decision.choice
             when "swap" then "#{own.call(figures['principal'])} for #{loan_share_count(figures)} shares"
             else [figures["principal"], figures["income"]].select { |cents| cents.to_d.positive? }.map(&own).to_sentence
             end
    ["The signed agreement says #{agreed}", ("You agree that what is left is worth #{own.call(figures['value'].last)}" if figures["owed"].last.to_d.positive? && figures["value"].last)].compact
  end

  # ---------- On the loan page ----------

  # 1.6: the "What's next" line while it waits
  def loan_restructure_waiting(decision) = "A restructure is waiting for approval: #{decision.restructure_words}. The loan runs as before until then."

  # H-H: whoever asked can change a rejected request
  def loan_send_again?(decision) = decision.restructure? && decision.rejected? && decision.requested_by_id == current_user.id && LoanCreditDecider.loan_refusal(decision.loan).nil?

  # In the receipts list: what a restructure settled, as no money came in
  def loan_non_cash_words(receipt)
    currency = receipt.loan.currency
    principal = receipt.early_principal_cents + receipt.loan_receipt_matches.sum(&:principal_cents)
    income = receipt.loan_receipt_matches.sum { |m| m.fee_cents + m.interest_cents }
    [("#{loan_money(principal, currency)} of principal" if principal.positive?), ("#{loan_money(income, currency)} of unpaid interest and charges" if income.positive?)].compact.to_sentence
  end

  private

  def loan_restructure_payment_rows(decision, figures, own)
    loan = decision.loan
    show = ->(line, key) { line["waiting"] ? "Waiting for rate" : own.call(line[key]) }
    rows = []
    if (line = figures["next"])
      tip = "Interest is on #{own.call(figures['owed'].first)} until #{l(decision.effective_on)}, then on #{own.call(figures['owed'].last)}" unless loan.active_version.uploaded?
      rows << ["next_payment", "Next payment, #{l(Date.iso8601(line['on']))}", show.call(line, "before"), show.call(line, "after"), tip]
    end
    if (line = figures["later"])
      rows << ["later_payments", line["each"] ? "Payments after that, each" : "The payment after that, #{l(Date.iso8601(line['on']))}", show.call(line, "before"), show.call(line, "after")]
    end
    rows
  end

  def loan_restructure_share_rows(loan, shares)
    return [] if shares.nil?

    [["share_count", "Shares: number", "0", loan_units(shares["count"].to_d, loan.currency)],
     ["share_cost", "Shares: cost", "–", loan_money(shares["cost"].to_d, loan.fund.currency)],
     ["share_value", "Shares: worth", "–", loan_money(shares["value"].to_d, shares["currency"])]]
  end

  def loan_share_count(figures) = number_with_delimiter(number_with_precision(figures.dig("shares", "count").to_d, precision: 2, strip_insignificant_zeros: true))

  def loan_forgive_effects(loan, figures)
    own = ->(key) { loan_money(figures[key].to_d, loan.currency) }
    principal, income, loss = figures.values_at("principal", "income", "loss").map(&:to_d)
    parts = [("#{own.call('principal')} principal" if principal.positive?), ("#{own.call('income')} interest and charges" if income.positive?)].compact.join(", ")
    [
      ["amber", "ti-building-bank", "#{loan.borrower_name} owes #{loan_money(principal + income, loan.currency)} less", parts],
      (["red", "ti-trending-down", "The fund records a final loss of #{loan_money(loss, loan.fund.currency)} on the holding", "The units leave the holding for no money"] if loss.positive?),
      (["blue", "ti-calendar-off", "The #{own.call('income')} leaves the interest owed", "It was never received, so no cash income is taken back"] if income.positive?),
      (["grey", "ti-lock", "The loan closes if nothing else is owed", "It shows as Closed: forgiven"] unless figures["owed"].last.to_d.positive?)
    ].compact
  end

  def loan_add_effects(loan, figures)
    added = loan_money(figures["added"].to_d, loan.currency)
    rate = "#{loan.borrower_name} pays interest on it from then" if loan.active_version.uploaded?
    [
      ["amber", "ti-arrow-merge", "The #{added} stops being late and becomes part of the loan", "It is repaid with the principal"],
      ["blue", "ti-coins", rate || "#{loan.borrower_name} pays #{loan_rate(loan.active_version)} a year on it", "From the day the new deal starts"],
      ["grey", "ti-building-bank", "The holding’s cost stays #{loan_money(figures['cost'].last.to_d, loan.fund.currency)}", "The fund paid out no new money"]
    ]
  end

  def loan_swap_effects(loan, figures)
    [
      ["amber", "ti-arrows-exchange", "#{loan_money(figures.dig('shares', 'cost').to_d, loan.fund.currency)} of the holding’s cost moves from the loan to the shares", "#{loan.borrower_name} owes #{loan_money(figures['principal'].to_d, loan.currency)} less"],
      ["blue", "ti-chart-pie", "The shares appear as a new line in the fund’s investments", "Dated from when the money was lent, so the fund’s returns stay right"],
      ["grey", "ti-scale", "No gain or loss is final until the shares are sold", "Until then their value can change"]
    ]
  end
end
