# frozen_string_literal: true

# Asks for a credit decision on a loan, as its popup does (LoanCreditDecider.request). Watch, and back from it, apply at once: nobody approves them.
# Restructures and waivers have a screen of their own, so they stay there.
class JarvisRequestCreditDecision < JarvisLoanAction
  KEY = "request_credit_decision"
  LABEL = "Ask for a credit decision"
  ABOUT = "asks to mark a loan as Watch, Default or performing again, to change its value, or to write part of it off. Restructures and waivers are asked for on the loan's page."
  DECISIONS = { "watch" => "watch", "default" => "default", "return to performing" => "performing", "change value" => "value", "write off" => "write_off" }.freeze
  FIELDS = [
    LOAN,
    Field.new(name: "decision", type: "list", label: "Decision", about: "what is asked for", required: true, in: DECISIONS.keys),
    Field.new(name: "reason", type: "text", label: "Reason", about: "why, as the user said it", required: true),
    Field.new(name: "amount", type: "number", label: "Amount", about: "the new value, or how much to write off, in the loan's currency, in full"),
    Field.new(name: "from_date", type: "date", label: "From", about: "YYYY-MM-DD. Leave out for today")
  ].freeze

  def problem
    return loan_problem if loan_problem
    return "Say the amount: #{kind == 'value' ? 'what the loan is worth now' : 'how much to write off'}." if kind.in?(%w[value write_off]) && inputs["amount"].nil?

    return "An amount goes only with a new value or a write-off. Ask for this decision again without one." if inputs["amount"] && !kind.in?(%w[value write_off])

    refused_by { ask(Loan.find(loan.id)) }
  end

  def preview
    row = LoanCreditDecider.preview(loan, kind:, attrs:).decision
    { "icon" => "scale", "tone" => at_once? ? "blue" : "amber", "title" => title(row),
      "desc" => [(cash(row.amount_cents) if inputs["amount"]), "from #{day(row.effective_on)}"].compact.join(", "),
      "notes" => ["Reason: #{inputs['reason'].truncate(300)}", (income_note(row) if kind == "default"), at_once? ? "It applies at once. Nobody is emailed." : "Nothing changes on the loan until it is approved. #{approvers_note}"].compact,
      "sources" => [loan_source, heard("Decision and reason"), (source("From today", "not said") unless inputs["from_date"])].compact }
  end

  def apply
    result = ask(loan)
    done!(result)
    result.decision
  end

  def figures
    row = LoanCreditDecider.preview(loan, kind:, attrs:).decision
    { "credit" => loan.credit_status, "outstanding" => loan.outstanding_cents.to_s, "amount" => row.amount_cents.to_s, "from" => row.effective_on.to_s, "approvers" => at_once? ? [] : approvers.map(&:id).sort }
  end

  private

  def kind = DECISIONS[inputs["decision"]]

  def title(row)
    return "Ask to approve: #{row.label.downcase} for #{loan.name}" unless at_once?

    "Mark #{loan.name} as #{kind == 'watch' ? 'Watch' : 'performing'}"
  end

  def at_once? = LoanCreditDecider.immediate?(loan, kind)

  def ask(for_loan) = LoanCreditDecider.request(for_loan, kind:, user:, attrs:)

  # Default works its own amount out
  def attrs = { reason: inputs["reason"], effective_on: on("from_date") || Time.zone.today, amount_cents: (cents("amount") if kind.in?(%w[value write_off])) }.compact

  def income_note(row) = row.amount_cents.to_d.positive? ? "Once approved, #{cash(row.amount_cents)} of interest is taken back out of income." : "Once approved, interest stops counting as income."
end
