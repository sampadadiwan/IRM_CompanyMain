# frozen_string_literal: true

#
# Regression coverage for the currency-mixing fix in
# FundAssistantDataManager#perform_aggregation (CURRENCY_GROUPING / currency_aware_sum /
# currency_aware_group_by_sum) -- see that constant's comment for the full writeup of which
# models are currency-resolved vs deliberately left flagged as `currency_unresolved`.

Given('there is a capital call of {int} cents in a fund with currency {string}') do |cents, currency|
  fund = FactoryBot.create(:fund, entity: @entity, currency: currency)
  # call_basis: 'Upload' skips CapitalCall's auto-generate-remittances side effect (only
  # fires when call_basis != 'Upload'), which isn't needed for an aggregation-only test.
  FactoryBot.create(:capital_call, fund: fund, entity: @entity, call_basis: 'Upload', call_amount_cents: cents)
end

Given('there is a capital call of {int} cents in another fund with currency {string}') do |cents, currency|
  fund = FactoryBot.create(:fund, entity: @entity, currency: currency)
  FactoryBot.create(:capital_call, fund: fund, entity: @entity, call_basis: 'Upload', call_amount_cents: cents)
end

When('I sum capital calls by {string}') do |field|
  @aggregate_result = FundAssistantDataManager.new(user: @user).list_capital_calls(aggregate: 'sum', query: { aggregate_field: field })
end

Then('the sum result should be a single total of {int} with currency {string}') do |total, currency|
  expect(@aggregate_result[:total]).to eq(total)
  expect(@aggregate_result[:currency]).to eq(currency)
end

Then('the sum result should report separate totals for {string} and {string} instead of one blended number') do |currency_a, currency_b|
  breakdown = @aggregate_result[:totals_by_currency]
  expect(breakdown).not_to be_nil
  currencies = breakdown.pluck(:currency)
  expect(currencies).to include(currency_a, currency_b)
end

When('I sum capital commitments by {string}') do |field|
  @aggregate_result = FundAssistantDataManager.new(user: @user).list_capital_commitments(aggregate: 'sum', query: { aggregate_field: field })
end

Then('the sum result shows {string}') do |display|
  expect(@aggregate_result[:total_display]).to eq(display)
end

def aggregation_investor(name)
  Investor.create!(entity_id: @entity.id, investor_name: name, primary_email: "#{name.parameterize}@example.com", category: 'Investor')
end

Given('there is a commitment of {int} rupees in an {string} fund with folio currency {string}') do |rupees, fund_currency, folio_currency|
  fund = FactoryBot.create(:fund, entity: @entity, currency: fund_currency)
  commitment = FactoryBot.create(:capital_commitment, fund:, entity: @entity, investor: aggregation_investor("LP #{SecureRandom.hex(3)}"))
  # Written directly: the amounts are the point, not the exchange rate that would derive them
  commitment.update_columns(folio_currency:, committed_amount_cents: rupees * 100, folio_committed_amount_cents: rupees * 100)
end

Given('a call where one investor paid unverified, one paid nothing and one paid part') do
  fund = FactoryBot.create(:fund, entity: @entity, currency: 'INR')
  call = FactoryBot.create(:capital_call, fund:, entity: @entity, call_basis: 'Upload', call_amount_cents: 300_000)
  { 'LP A' => [1000, false], 'LP B' => [0, false], 'LP C' => [400, true] }.each do |name, (paid, verified)|
    investor = aggregation_investor(name)
    commitment = FactoryBot.create(:capital_commitment, fund:, entity: @entity, investor:)
    remittance = CapitalRemittance.new(entity: @entity, fund:, capital_call: call, capital_commitment: commitment, investor:,
                                       folio_id: commitment.folio_id, investor_name: name, remittance_date: Time.zone.today)
    remittance.save!(validate: false)
    remittance.update_columns(call_amount_cents: 100_000, other_fee_cents: 0, collected_amount_cents: paid * 100, verified:, status: 'Pending')
  end
end

def remittance_answer(**)
  FundAssistantDataManager.new(user: @user).list_capital_remittances(**)
end

When('I sum capital remittances by {string}') do |field|
  @aggregate_result = remittance_answer(aggregate: 'sum', query: { aggregate_field: field })
end

When('I list capital remittances with outstanding over {int}') do |amount|
  @remittance_rows = remittance_answer(query: { outstanding_gt: amount })
end

When('I list capital remittances owing on calls already due') do
  CapitalCall.where(entity_id: @entity.id).find_each { |call| call.update_columns(due_date: Time.zone.yesterday) }
  @remittance_rows = remittance_answer(query: { outstanding_gt: 10, capital_call_due_date_lt: Time.zone.today.iso8601 })
end

Then('the remittances listed are {string}') do |names|
  expect(@remittance_rows.pluck(:investor).sort).to eq(names.split(', '))
end

When('I group capital remittances by {string} summing {string}') do |group_by, field|
  @aggregate_result = remittance_answer(aggregate: 'group_by', query: { aggregate_field: field, group_by: })
end

Then('the grouped total is {int} in {string}') do |total, currency|
  expect(@aggregate_result[:groups].pluck(:total)).to eq([total])
  expect(@aggregate_result[:currency]).to eq(currency)
end

Then('the remittance payments and fund units sums are not marked currency_unresolved') do
  manager = FundAssistantDataManager.new(user: @user)
  money_fields = %w[amount folio_amount net_payable]
  [CapitalRemittancePayment, CapitalDistributionPayment, FundUnit].each do |model|
    money_fields.select { |f| model.column_names.include?("#{f}_cents") }.each do |field|
      expect(manager.send(:perform_aggregation, model.all, 'sum', field:)).not_to have_key(:currency_unresolved)
      expect(manager.send(:perform_aggregation, model.all, 'group_by', field:, group_by: 'fund_id')).not_to have_key(:currency_unresolved)
    end
  end
end

When('I group capital commitments by {string} summing {string}') do |group_by, field|
  @aggregate_result = FundAssistantDataManager.new(user: @user).list_capital_commitments(aggregate: 'group_by', query: { aggregate_field: field, group_by: })
end

Then('each commitment group carries its own currency') do
  expect(@aggregate_result[:groups].pluck(:currency).sort).to eq(%w[INR USD])
end
