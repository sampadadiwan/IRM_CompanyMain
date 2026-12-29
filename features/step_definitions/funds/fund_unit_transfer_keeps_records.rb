# Steps for features/funds/commitments/fund_unit_transfer_keeps_records.feature — a transfer must never delete
# (or soft-delete) the source commitment's remittances, payments, distribution payments or units.

# Live and soft-deleted counts of the records a transfer touches on one commitment.
def transfer_record_counts(commitment)
  remittance_ids = CapitalRemittance.with_deleted.where(capital_commitment_id: commitment.id).select(:id)
  {
    remittances: CapitalRemittance.where(capital_commitment_id: commitment.id).count,
    payments: CapitalRemittancePayment.where(capital_remittance_id: remittance_ids).count,
    distribution_payments: CapitalDistributionPayment.where(capital_commitment_id: commitment.id).count,
    fund_units: FundUnit.where(capital_commitment_id: commitment.id).count,
    deleted_remittances: CapitalRemittance.only_deleted.where(capital_commitment_id: commitment.id).count,
    deleted_payments: CapitalRemittancePayment.only_deleted.where(capital_remittance_id: remittance_ids).count,
    deleted_distribution_payments: CapitalDistributionPayment.only_deleted.where(capital_commitment_id: commitment.id).count,
    deleted_fund_units: FundUnit.only_deleted.where(capital_commitment_id: commitment.id).count
  }
end

Given("I note the records of the transfer's from and to commitments") do
  # Same commitments the 'fund units are transferred {string}' step picks
  @fund.reload
  @keep_from_cc = @fund.capital_commitments.first
  @keep_to_cc = @fund.capital_commitments.last
  @from_counts_before = transfer_record_counts(@keep_from_cc)
  @to_counts_before = transfer_record_counts(@keep_to_cc)
  puts "From #{@keep_from_cc.folio_id} before: #{@from_counts_before}"
  puts "To #{@keep_to_cc.folio_id} before: #{@to_counts_before}"
  expect(@from_counts_before[:remittances]).to be_positive
  expect(@from_counts_before[:fund_units]).to be_positive
end

Then('no record of the from commitment is deleted by the transfer') do
  expect(@from_cc.id).to eq(@keep_from_cc.id)
  after = transfer_record_counts(@keep_from_cc)
  puts "From #{@keep_from_cc.folio_id} after: #{after}"
  %i[remittances payments distribution_payments].each do |key|
    expect(after[key]).to eq(@from_counts_before[key]), "#{key}: #{@from_counts_before[key]} -> #{after[key]}"
  end
  %i[deleted_remittances deleted_payments deleted_distribution_payments deleted_fund_units].each do |key|
    expect(after[key]).to eq(@from_counts_before[key]), "#{key}: #{@from_counts_before[key]} -> #{after[key]}"
  end
end

Then('the from commitment gains exactly one fund unit') do
  after = transfer_record_counts(@keep_from_cc)
  expect(after[:fund_units]).to eq(@from_counts_before[:fund_units] + 1)
end

Then('the to commitment gains a copy of every from commitment remittance, payment and distribution payment') do
  expect(@to_cc.id).to eq(@keep_to_cc.id)
  after = transfer_record_counts(@keep_to_cc)
  puts "To #{@keep_to_cc.folio_id} after: #{after}"
  %i[remittances payments distribution_payments].each do |key|
    expect(after[key]).to eq(@to_counts_before[key] + @from_counts_before[key]), "#{key}: #{@to_counts_before[key]} + #{@from_counts_before[key]} -> #{after[key]}"
  end
  expect(after[:fund_units]).to eq(@to_counts_before[:fund_units] + 1)
end

# As pressing Allocate Units on every call and Redeem Units on every distribution of the fund
def press_units_on_everything
  @fund.capital_calls.each { |call| FundUnitsJob.perform_now(call.id, "CapitalCall", nil, User.first.id) }
  @fund.capital_distributions.each { |dist| FundUnitsJob.perform_now(dist.id, "CapitalDistribution", nil, User.first.id) }
end

Then('allocating and redeeming units again changes nothing for either commitment') do
  # Verified, completed and priced: nothing but the transfer itself keeps the units from being given
  copies = [@keep_to_cc.capital_remittances, @keep_to_cc.capital_distribution_payments]
  copies.first.update_all(verified: true)
  copies.last.update_all(completed: true)
  before = [@keep_from_cc, @keep_to_cc].map { |cc| cc.fund_units.pluck(:id, :quantity) }
  # The copies this is about: the seller had units for them, and the buyer's own have none
  held = TransferredUnits.for_remittances(copies.first.pluck(:id)).settled
  expect(held).not_to be_empty
  press_units_on_everything
  expect([@keep_from_cc, @keep_to_cc].map { |cc| cc.fund_units.reload.pluck(:id, :quantity) }).to eq(before)
end

Then('only what the to commitment pays after the transfer is given units') do
  remittance = CapitalRemittance.find(TransferredUnits.for_remittances(@keep_to_cc.capital_remittances.pluck(:id)).settled.first)
  # The buyer still owed on this call, and pays 1,000 more
  more = 100_000
  remittance.update_columns(call_amount_cents: remittance.collected_amount_cents + more, collected_amount_cents: remittance.collected_amount_cents + more)
  CapitalRemittancePayment.insert_all!([{ fund_id: remittance.fund_id, entity_id: remittance.entity_id, investor_id: remittance.investor_id, capital_remittance_id: remittance.id,
                                          amount_cents: more, folio_amount_cents: more, payment_date: Date.current, created_at: Time.current, updated_at: Time.current }])
  2.times { press_units_on_everything }
  units = FundUnit.where(owner_type: "CapitalRemittance", owner_id: remittance.id)
  expect(units.count).to eq(1)
  expect(units.first.amount.cents).to be_within(1).of(more)
end
