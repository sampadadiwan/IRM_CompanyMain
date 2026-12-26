# ② Rebuilds the floating loans a newly recorded benchmark rate affects: unpaid payments that waited for a rate or were
# an estimate. Paid ones never change. Worked examples H5, E8.
module LoanRateApplier
  module_function

  def call(rate)
    # Superseded terms count too: a payment from before a change still follows the old benchmark
    instruments = LoanTermsVersion.where(entity_id: rate.entity_id, status: %w[active superseded], rate_type: "floating")
                                  .select { |v| v.terms.dig("interest", "benchmark") == rate.benchmark }.map(&:investment_instrument_id).uniq
    LoanTermsVersion.where(investment_instrument_id: instruments, status: "active").find_each do |version|
      LoanTermsAction.loans_of(version).order(:id).each do |loan|
        loan.with_lock do
          # Nothing of it is owed any more (H57)
          next if loan.closed_by_write_off?

          # Only periods that end after the rate's date can use it
          LoanDuesRebuilder.call(loan, version, from: rate.rate_on)
          LoanPositionRefresher.call(loan)
        end
      end
    end
  end
end
