# frozen_string_literal: true

# Money lent on a loan, as the Record draw popup saves it (LoanDrawRecorder): the fund's holding is bought and the payments worked out
class JarvisRecordLoanDraw < JarvisLoanAction
  KEY = "record_loan_draw"
  LABEL = "Record money lent on a loan"
  ABOUT = "records money the fund has lent to the borrower. It moves no money."
  FIELDS = [
    LOAN,
    Field.new(name: "amount", type: "number", label: "Amount lent", about: "in the loan's currency, in full (2 crore is 20000000)", required: true),
    Field.new(name: "drawn_on", type: "date", label: "Date lent", about: "YYYY-MM-DD", required: true)
  ].freeze
  def self.risk = "records money lent"

  def problem = loan_problem || refused_by { record(Loan.find(loan.id)) }

  def preview
    { "icon" => "cash", "tone" => "amber", "title" => "Record #{cash(cents('amount'))} lent on #{loan.name}", "desc" => "To #{loan.borrower_name}, on #{day(on('drawn_on'))}",
      "changes" => [{ "label" => "Left to draw", "before" => cash(loan.undrawn_cents), "after" => cash(loan.undrawn_cents - cents("amount")) }],
      "notes" => ["The fund's holding goes up and the payments are worked out again.", rate_note, "This records the money. It does not pay it."].compact,
      "sources" => [loan_source, heard("Amount and date")] }
  end

  def apply
    result = record(loan)
    done!(result)
    result.draw
  end

  def figures = { "left" => loan.undrawn_cents.to_s, "version" => loan.active_version&.id, "status" => loan.status, "credit" => loan.credit_status, "rate" => rate.to_s }

  private

  # The holding is kept in the fund's currency, at the rate of the day it was lent
  def rate
    return if loan.currency == loan.fund.currency

    @rate ||= FxRateResolver.lookup(entity_id: loan.entity_id, from: loan.currency, to: loan.fund.currency, as_of: on("drawn_on"), policy: SourcePolicy.for(loan.fund), store: false)&.rate
  end

  def rate_note = rate && "The holding is worked out at #{rate.to_d.round(4).to_s('F')} #{loan.fund.currency} for 1 #{loan.currency}."

  def record(for_loan) = LoanDrawRecorder.call(for_loan, drawn_on: on("drawn_on"), amount_cents: cents("amount"), client_token: token, user:)
end
