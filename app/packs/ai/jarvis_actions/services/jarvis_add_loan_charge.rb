# frozen_string_literal: true

# An extra charge on a loan, as the Add charge popup saves it (LoanChargeRecorder)
class JarvisAddLoanCharge < JarvisLoanAction
  KEY = "add_loan_charge"
  LABEL = "Add a charge to a loan"
  ABOUT = "adds something extra the borrower owes: penal interest, a revenue share or another fee."
  TYPES = LoanChargeRecorder::TYPES.invert.freeze
  FIELDS = [
    LOAN,
    Field.new(name: "charge_type", type: "list", label: "Charge", about: "what it is for", required: true, in: TYPES.keys),
    Field.new(name: "amount", type: "number", label: "Amount", about: "in the loan's currency, in full", required: true),
    Field.new(name: "due_on", type: "date", label: "Due on", about: "YYYY-MM-DD", required: true),
    Field.new(name: "reason", type: "text", label: "Reason", about: "why it is owed, as the user said it", required: true)
  ].freeze

  def problem = loan_problem || refused_by { record(Loan.find(loan.id)) }

  def preview
    { "icon" => "receipt", "tone" => "blue", "title" => "Add #{inputs['charge_type'].downcase} of #{cash(cents('amount'))}", "desc" => "#{loan.name}, due #{day(on('due_on'))}",
      "notes" => ["Reason: #{inputs['reason'].truncate(300)}", suggested, "The borrower is not emailed."].compact, "sources" => [loan_source, heard("Charge, amount, date and reason")] }
  end

  def apply
    result = record(loan)
    done!(result)
    result.due
  end

  private

  def record(for_loan)
    LoanChargeRecorder.call(for_loan, { charge_type: TYPES[inputs["charge_type"]], amount_cents: cents("amount"), due_on: on("due_on"), charge_reason: inputs["reason"], client_token: token }, user:)
  end

  # The charge uses up the days late until today. The loan's own sum is said only when it differs, so the person can check what they asked for
  def suggested
    return unless TYPES[inputs["charge_type"]] == "penal_interest"

    worked_out = LoanChargeRecorder.suggest(loan, on: Time.zone.today)
    return unless worked_out

    ["Days late up to today then count as charged.", ("The loan's penal rate gives #{cash(worked_out.amount_cents)} for them." if worked_out.amount_cents != cents("amount"))].compact.join(" ")
  end
end
