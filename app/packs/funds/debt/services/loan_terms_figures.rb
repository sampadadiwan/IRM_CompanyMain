# ① What a set of terms would pay, worked out by the same schedule the loan will run on. Pure apart from reading
# benchmark rates; saves nothing. Used for the payments on the page, the before and after of a change, and known figures.
# Worked examples H43, H44, X27 — openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3
class LoanTermsFigures
  # The figures a person may know from a bank statement or the borrower's own list
  WHICH = { "first" => "First payment", "second" => "Second payment", "last" => "Last payment", "total" => "All payments together" }.freeze

  attr_reader :terms

  def initialize(entity_id, terms)
    @entity_id = entity_id
    @terms = terms
  end

  def problems = @problems ||= LoanTermsValidator.call(@terms)

  # Empty while the terms are incomplete
  def lines
    @lines ||= problems.any? ? [] : LoanSchedule.lines(LoanTermsVersion.new(entity_id: @entity_id, terms: @terms, schedule_source: "built"))
  end

  # What is paid after the first day. An upfront fee isn't the "first payment" anyone means, and PIK is never paid
  def payments = @payments ||= lines.select { |l| l.period_to > l.period_from && l.total.positive? }

  # Cents, or nil when there is no such payment yet
  def value(which)
    case which
    when "first" then payments.first&.total
    when "second" then payments.second&.total
    when "last" then payments.last&.total
    when "total" then payments.sum(&:total) if payments.any?
    end
  end

  # Exactly the same, except that a figure given in whole rupees isn't compared to the paisa
  def match?(which, cents)
    found = value(which) or return false
    cents = cents.to_i
    (cents % 100).zero? ? (found / 100).round * 100 == cents : found.to_i == cents
  end
end
