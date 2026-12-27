# frozen_string_literal: true

# Money received from a borrower, as the Record receipt popup saves it (LoanReceiptPoster): the oldest unpaid payments first.
# Using money on account, settling for less and recoveries stay on the loan's page: each needs its own screen to decide.
class JarvisRecordLoanReceipt < JarvisLoanAction
  KEY = "record_loan_receipt"
  LABEL = "Record money received on a loan"
  ABOUT = "records money received from the borrower against the oldest unpaid payments. Settlements, recoveries and using money on account are done on the loan's page."
  EXTRA = { "keep on account" => "on_account", "repay early" => "early" }.freeze
  FIELDS = [
    LOAN,
    Field.new(name: "amount", type: "number", label: "Amount received", about: "what reached the bank, in the loan's currency, in full", required: true),
    Field.new(name: "received_on", type: "date", label: "Date received", about: "YYYY-MM-DD", required: true),
    Field.new(name: "tax", type: "number", label: "Tax deducted", about: "tax the borrower held back, only if said"),
    Field.new(name: "reference", type: "line", label: "Bank reference", about: "only if said"),
    Field.new(name: "extra", type: "list", label: "Any extra", about: "what to do with more than is owed. Ask only when told there is extra", in: EXTRA.keys)
  ].freeze
  def self.risk = "records money received"

  def problem
    return loan_problem if loan_problem
    return "#{planned.error}." unless planned.ok?

    refused_by { post(Loan.find(loan.id)) }
  end

  def preview
    plan = planned.plan
    { "icon" => "cash", "tone" => "amber", "title" => "Record #{cash(cents('amount'))} received on #{loan.name}", "desc" => ["From #{loan.borrower_name}, on #{day(on('received_on'))}", inputs["reference"]].compact.join(", "),
      "split" => parts(plan), "notes" => notes(plan), "sources" => [loan_source, heard("Amount and date"), source("How it is split", "the oldest unpaid first")] }
  end

  def apply
    result = post(loan)
    done!(result)
    result.receipt
  end

  # How it is split now: another receipt, or a payment falling due, changes it
  def figures = { "split" => planned.plan ? parts(planned.plan) : [], "closes" => planned.plan&.closes.present?, "rate" => planned.plan&.rate.to_s }

  private

  # A receipt can take back a suggested decision, and in a plan that happens before the step is saved. Everyone else locks a decision before
  # its loan (LoanCreditDecider), so this does too, or the two could wait for each other
  def post(for_loan)
    # By id: a search under lock would also block a colleague's new request on this loan, which already holds the loan
    open = LoanCreditDecision.where(loan_id: for_loan.id, status: LoanCreditDecision::OPEN).order(:id).ids
    LoanCreditDecision.where(id: open).order(:id).lock.load if open.any?
    LoanReceiptPoster.call(for_loan, attrs, user:)
  end

  def planned = @planned ||= LoanReceiptPoster.preview(loan, attrs)

  def attrs
    @attrs ||= { received_on: on("received_on"), cash_cents: cents("amount"), tax_cents: cents("tax") || 0, reference: inputs["reference"], excess_use: EXTRA[inputs["extra"]], client_token: token }
  end

  def parts(plan)
    { "Fees" => plan.matches.sum(0.to_d, &:fee), "Interest" => plan.matches.sum(0.to_d, &:interest), "Principal" => plan.matches.sum(0.to_d, &:principal), "Repaid early" => plan.early, "Kept on account" => plan.on_account }
      .select { |_, amount| amount.to_d.positive? }.map { |name, amount| [name, cash(amount)] }
  end

  def notes(plan)
    [("#{cash(cents('tax'))} of tax the borrower held back is counted as paid." if inputs["tax"]),
     (plan.overdue_cents.to_d.positive? ? "#{cash(plan.overdue_cents)} is still overdue after this." : "Nothing is overdue after this."),
     ("This repays the loan in full, and closes it." if plan.closes)].compact
  end
end
