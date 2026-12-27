# ④ The only writer of a loan's position columns, worked out from its draws, dues and receipts. Safe to run any number
# of times. Grace doesn't change a figure: it only holds back the reminder (E19).
# Worked examples H8, E12 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
# H18–H23, E19, E22–E26 — business-rules.md#2-dues-receipts-and-overdue--phase-2
# H57 — business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanPositionRefresher
  def self.call(loan, on: Time.zone.today) = new(loan, on).call

  # Principal owed at the end of `on`, worked out afresh. Saves nothing
  def self.principal_on(loan, on) = new(loan, on).principal

  def initialize(loan, on)
    @loan = loan
    @on = on
  end

  def call
    dues = @loan.loan_dues.live.reload.to_a
    drawn = @loan.loan_draws.reload.sum(&:amount_cents)
    # Before anything is lent, nothing is owed: the dues shown are the plan
    following = drawn.positive? ? dues.select { |d| d.state.in?(LoanDue::UNPAID) && d.due_on >= @on && (d.unpaid_cents.positive? || d.state == "waiting_for_rate") } : []
    next_on = following.map(&:due_on).min
    # Due today is not late yet (E24). A due waiting for its rate has no amount to be late with
    late = drawn.positive? ? dues.select { |d| d.state.in?(%w[open part]) && d.due_on < @on && d.unpaid_cents.positive? } : []
    receipts = @loan.loan_receipts.live.reload.to_a
    # update_columns: calculated figures, nothing to validate, and no audit row per refresh
    @loan.update_columns(outstanding_cents: outstanding(dues, drawn, receipts), next_due_on: next_on,
                         next_due_cents: following.select { |d| d.due_on == next_on }.sum(&:unpaid_cents),
                         overdue_cents: late.sum(&:unpaid_cents), oldest_unpaid_on: late.map(&:due_on).min,
                         accrued_interest_cents: LoanAccrual.as_of(@loan, @on, dues: dues.select { |d| d.kind == "scheduled" && d.state != "written_off" }),
                         on_account_cents: receipts.sum(&:on_account_cents), position_at: Time.current)
    @loan
  end

  def principal
    dues = @loan.loan_dues.live.reload.to_a
    outstanding(dues, @loan.loan_draws.reload.sum(&:amount_cents), @loan.loan_receipts.live.reload.to_a)
  end

  private

  # Lent, plus PIK added so far (a payment settled before its date has added it already), less principal received, whether as part of a due (even part paid) or early,
  # less principal written off, plus unpaid interest added to the loan by a restructure (H-D)
  def outstanding(dues, drawn, receipts)
    return 0 unless drawn.positive?

    added = dues.select { |d| d.due_on <= @on || d.state.in?(%w[part paid written_off]) }.sum(&:pik_cents)
    drawn + added - LoanReceiptMatch.live.where(loan_receipt_id: receipts.map(&:id)).sum(:principal_cents) - receipts.sum(&:early_principal_cents) + receipts.sum(&:added_principal_cents) - @loan.written_off_cents
  end
end
