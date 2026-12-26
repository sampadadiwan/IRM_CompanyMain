# ② Rebuilds the floating loans a newly recorded benchmark rate affects: unpaid payments that waited for a rate or were
# an estimate. Paid ones never change. Worked examples H5, E8.
module LoanRateApplier
  module_function

  # Why the rate can't be saved, or nil: a fund that follows it has closed that date
  def closed_refusal(rate)
    return if rate.rate_on.nil?

    closed = LoanPeriodClose.locked.where(entity_id: rate.entity_id, period_to: rate.rate_on..)
    # Most firms have closed nothing then, and nothing more is read
    return if closed.none?

    loan = Loan.where(investment_instrument_id: instruments(rate), fund_id: closed.select(:fund_id)).includes(:fund).order(:id).first
    "#{LoanReceiptPoster.period_refusal(loan, rate.rate_on)}, in #{loan.fund.name}" if loan
  end

  def instruments(rate)
    # Superseded terms count too: a payment from before a change still follows the old benchmark
    LoanTermsVersion.where(entity_id: rate.entity_id, status: %w[active superseded], rate_type: "floating")
                    .select { |v| v.terms.dig("interest", "benchmark") == rate.benchmark }.map(&:investment_instrument_id).uniq
  end

  def call(rate)
    LoanTermsVersion.where(investment_instrument_id: instruments(rate), status: "active").find_each do |version|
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
