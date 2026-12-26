# ⑤ What each kind of approved decision does to a loan: one class per kind, called only by LoanCreditDecider, with the
# decision and then the loan locked.
#   check(decision)       — why it can't go ahead, as sentences; none when it can. Runs before it is sent and again before
#                           it is approved, with nothing of it counted yet. It may fill in figures it works out itself
#                           (amount_cents, before_cents, principal_cents, recovery_pct); the decider saves them
#   apply(decision, user:)— makes it happen. The decision already counts as approved, so Loan#non_accrual_periods,
#                           #written_off_cents and #early_repayments include it. Ids set on the decision are saved
#   undo(decision, user:) — only where taking it back is allowed. The decision no longer counts
# decision.loan is the locked loan. The decider refreshes its position and writes History afterwards.
# Worked examples H49, H55–H57, E49 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanCreditEffects
  # Raised half way: nothing is kept, and the person reads the message
  class Refused < StandardError; end

  # Named here, so a kind from a request can never load another class
  CLASSES = { "watch" => "Watch", "default" => "Default", "performing" => "Performing", "value" => "Value", "write_off" => "WriteOff", "waiver" => "Waiver",
              "restructure" => "Restructure" }.freeze

  # The class for a kind, or nil when there is none
  def self.for(kind) = CLASSES.key?(kind) ? const_get(CLASSES[kind], false) : nil
end
