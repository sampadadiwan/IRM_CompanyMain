# ③ One payment the borrower owes. Scheduled dues come from the terms and are rebuilt when terms change; a paid due
# is never touched, and a replaced one stays as history.
# Written off: given up with the rest of the loan. It stays on the page, but is no longer owed, overdue or part of what is due.
# Worked examples H9, H11, E8 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
# H57 — business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanDue < ApplicationRecord
  STATES = { "open" => "Due", "part" => "Part paid", "paid" => "Paid", "replaced" => "Replaced",
             "cancelled" => "Cancelled", "waiting_for_rate" => "Waiting for rate", "written_off" => "Written off" }.freeze
  UNPAID = %w[open part waiting_for_rate].freeze

  belongs_to :entity
  belongs_to :fund
  belongs_to :loan
  belongs_to :loan_terms_version, optional: true
  belongs_to :user, optional: true
  has_many :loan_receipt_matches, dependent: :restrict_with_error, inverse_of: :loan_due
  has_many :live_matches, -> { live }, class_name: "LoanReceiptMatch", inverse_of: :loan_due, dependent: nil
  attr_readonly :entity_id, :fund_id, :loan_id

  validates :state, inclusion: { in: STATES.keys }
  validates :kind, inclusion: { in: %w[scheduled charge] }

  scope :live, -> { where.not(state: %w[replaced cancelled]) }
  scope :unpaid, -> { where(state: UNPAID) }

  # PIK is added to principal, so it is never part of the cash owed
  def total_cents = interest_cents + principal_cents + fee_cents

  def unpaid_cents = total_cents - settled_cents

  # What came in for it. The rest of what is settled was forgiven, or added to the loan (H-C, H-D, E-C)
  def received_cents = settled_cents - non_cash_cents

  # Settled in full, and none of it with money
  def settled_without_money? = state == "paid" && non_cash_cents.positive? && !received_cents.positive?

  # The PIK's own share of when interest is earned (LoanScheduleBuilder#earned_parts); nil when it is earned evenly
  def pik_earned_from = earned_from&.map { |on, _interest, pik| [on, 0, pik] }

  # What is still owed of each part. Read from the live matches, not the settled total: after a reversal the part that
  # is left may be any of the three
  def left_by_part
    { fee: fee_cents - live_matches.sum(&:fee_cents), interest: interest_cents - live_matches.sum(&:interest_cents),
      principal: principal_cents - live_matches.sum(&:principal_cents) }
  end

  # Set from the live matches after a receipt or a reversal, so running it again changes nothing
  def settle!
    matches = live_matches.reload.includes(:loan_receipt).to_a
    paid = matches.sum(&:total_cents)
    state = if paid.zero? then "open"
            else paid >= total_cents ? "paid" : "part"
            end
    non_cash = matches.select { |m| m.loan_receipt.non_cash? }.sum(0.to_d, &:total_cents)
    update!(settled_cents: paid, non_cash_cents: non_cash, state:, settled_on: (matches.map { |m| m.loan_receipt.received_on }.max if state == "paid"))
  end

  # Owed again after a write-off is undone, from its own date
  def reopen!
    settle!
    # Its floating rate was never recorded, so it still has no amount
    update!(state: "waiting_for_rate") if estimated && total_cents.zero? && pik_cents.zero?
  end

  # Whole days past the due date; a payment due today is not late (E24)
  def days_late(on = Time.zone.today) = [((settled_on || on) - due_on).to_i, 0].max

  # A payment list that applies from `date` leaves this due alone: it falls earlier, or money has come in against it
  def fixed_before?(date) = due_on < date || settled_cents.positive? || state.in?(%w[part paid])

  def state_label = settled_without_money? ? "Settled without money" : STATES[state]
end
