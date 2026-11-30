# The call page's Other Fees, broken down by fee name (fund-ledger-simplify, "option A"): each remittance keeps the
# fees it was charged in json_fields["other_fees_audit"] (CapitalRemittanceFees) — [[name, date, cents]] rows, grouped —
# and the remittance page already lists them. The call page showed only the total, so a fee the ledger treats
# differently (e.g. Default Interest moved to Interest income by an adjustment) couldn't be found on the call.
module CapitalCallFeesHelper
  # [[fee name, total cents, number of remittances charged]] for the call, largest first. Only the remittances that
  # carry Other Fees, and only their json_fields column (capital_remittances is a large table — CLAUDE.md)
  def capital_call_other_fee_breakdown(capital_call)
    totals = Hash.new { |h, k| h[k] = [0, 0] }
    capital_call.capital_remittances.where.not(other_fee_cents: [0, nil]).pluck(:json_fields).each do |fields|
      # Each remittance counts once per fee name, however many audit rows it has for it
      seen = {}
      Array(fields&.dig("other_fees_audit")).flatten(1).each do |name, _date, cents|
        next if name.blank?

        totals[name][0] += cents.to_d
        totals[name][1] += 1 unless seen[name]
        seen[name] = true
      end
    end
    totals.map { |name, (cents, count)| [name, cents, count] }.sort_by { |_n, cents, _c| -cents }
  end
end
