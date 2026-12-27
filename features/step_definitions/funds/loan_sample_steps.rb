# The shared loans of openspec/changes/debt-fund-management/business-rules.md#shared-setup, for the phase 2 features.
# Freeze today first ('today is "2027-03-31"'): draws and receipts can't be in the future.

module LoanSampleSteps
  # name => [borrower, loan, amount, from, to, rate, valued at % of face]
  SAMPLE_LOANS = {
    "Nila" => ["Nila Foods", "14% NCD 2029", 100_000_000, "2026-04-01", "2029-04-01", 14, 100],
    "Kaveri" => ["Kaveri Logistics", "16% term loan", 60_000_000, "2026-11-14", "2029-11-14", 16, 95],
    "Orion" => ["Orion Textiles", "18% term loan", 40_000_000, "2026-06-12", "2029-06-12", 18, 40]
  }.freeze

  def ln_loan_of(borrower) = Loan.where(fund_id: @fund.id).find_by!(borrower_name: borrower)

  def ln_sample_loan(key, penal: nil, valued: true)
    borrower, name, amount, from, to, rate, value = SAMPLE_LOANS.fetch(key)
    extra = penal ? { penal_rate_pct: penal.to_s } : {}
    loan = ln_make_loan(borrower, name, amount:, from:, to:, interest: ln_fixed(rate), stage: "approved", extra:)
    ln_lend(loan, amount, from)
    if valued && value != 100
      Valuation.create!(owner: loan.portfolio_company, entity_id: loan.entity_id, investment_instrument_id: loan.investment_instrument_id,
                        valuation_date: Date.new(2027, 3, 31), per_share_value_cents: LoanDrawRecorder::UNIT_CENTS["INR"] * value / 100, source: "manual")
    end
    loan.reload
  end
end
World(LoanSampleSteps)

# Nila paid on time; Kaveri unpaid since 14/02/2027; Orion unpaid since 12/09/2026
Given('{word} has its sample loan') do |key|
  loan = ln_sample_loan(key, penal: (2 if key == "Kaveri"))
  ln_pay_dues(loan, 3) if key == "Nila"
end

# Every loan of the shared setup, with Vela Solar waiting for approval
Given('the Alpha Credit Fund loans') do
  ln_pay_dues(ln_sample_loan("Nila"), 3)
  ln_sample_loan("Kaveri", penal: 2)
  ln_sample_loan("Orion")
  ln_make_loan("Vela Solar", "15% NCD 2030", amount: 80_000_000, from: "2027-04-15", to: "2030-04-15", interest: ln_fixed(15), stage: "submitted")
  Loan.where(fund_id: @fund.id).find_each { |loan| LoanPositionRefresher.call(loan) }
end

Given('the loans person {word} is tagged {word}') do |name, tag|
  # Tags are one comma-separated column
  ln_user(name).update!(tag_list: tag)
end

Given('the loan moves to a fixed {int}% from {string}') do |rate, from|
  loan = ln_loan
  latest = loan.latest_version
  # As Change terms starts one
  version = LoanTermsVersion.new(latest.slice(:entity_id, :investment_instrument_id, :terms, :schedule_source).merge(version_no: latest.version_no + 1))
  terms = latest.terms.merge("interest" => { "type" => "fixed", "rate_pct" => rate.to_s, "frequency" => "quarterly", "method" => "equal" })
  ln_ok(ln_request { LoanTermsAction.save(version, { terms:, effective_from: from }, user: @meera) })
  ln_ok(ln_request { LoanTermsAction.submit(version, user: @meera) })
  ln_ok(ln_request { LoanTermsAction.approve(version, user: @rahul) })
end
