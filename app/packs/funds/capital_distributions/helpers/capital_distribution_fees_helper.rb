# The distribution page's gross → net breakdown (fund-ledger-simplify, like CapitalCallFeesHelper for calls): each payment
# keeps every amount kept back as a fee row in json_fields["ae_audit"] — [name, date, cents, type] (CapitalDistributionFees)
# — and the payment page lists them. The distribution page showed only Gross and Net, so nobody could see what made the
# difference (tax withheld, carry kept back, reinvested).
module CapitalDistributionFeesHelper
  # The fee types that come off the gross, in the order a waterfall reads (Display Only, Income and FV rows aren't deductions)
  DEDUCTION_TYPES = %w[Tax Expense Reinvestment].freeze

  # [[fee type, fee name, total cents, number of payments]] for the distribution, in DEDUCTION_TYPES order. Only the
  # payments that kept something back, and only their json_fields column (capital_distribution_payments is large — CLAUDE.md)
  def capital_distribution_deduction_breakdown(capital_distribution)
    totals = Hash.new { |h, k| h[k] = [0, 0] }
    capital_distribution.capital_distribution_payments
                        .where("tax_with_fees_cents > 0 OR expense_with_fees_cents > 0 OR reinvestment_with_fees_cents > 0")
                        .pluck(:json_fields).each do |fields|
      seen = {}
      Array(fields&.dig("ae_audit")).flatten(1).each do |name, _date, cents, type|
        next unless DEDUCTION_TYPES.include?(type) && name.present?

        key = [type, name]
        totals[key][0] += cents.to_d
        totals[key][1] += 1 unless seen[key]
        seen[key] = true
      end
    end
    totals.map { |(type, name), (cents, count)| [type, name, cents, count] }.sort_by { |type, _n, cents, _c| [DEDUCTION_TYPES.index(type), -cents] }
  end
end
