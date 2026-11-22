# The call-level allocation of a capital call: who is excluded, each investor's base share, the cap at
# undrawn commitment, and (with "Other investors make up any shortfall") the spreading of what the call
# can't collect from excluded or capped investors.
#
# openspec/changes/capital-call-excluded-investors/design.md cards ③ ④ (D1, D2).
# Worked examples H1–H9, E1–E14 — business-rules.md §1–3.
#
#   CapitalCallAllocation.call(call)          # => CapitalCallAllocationPlan
#
# Read-only: three grouped queries plus one FX lookup per folio currency (CapitalCallAllocationInputs),
# then pure arithmetic (CapitalCallAllocationCalculator). Works on an unsaved call too (the form preview).
class CapitalCallAllocation
  def self.call(capital_call)
    rows = CapitalCallAllocationInputs.call(capital_call)
    CapitalCallAllocationCalculator.call(rows, cover: capital_call.cover_shortfall ? true : false,
                                               cap: cap?(capital_call))
  end

  # An unsaved call will be capped once created (CapitalCall before_create), so its preview is too.
  def self.cap?(capital_call)
    capital_call.new_record? || capital_call.cap_at_undrawn
  end
end
