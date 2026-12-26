# Step definitions for features/funds/ledger/tracking_amounts_in_run.feature. Runs are started from the Allocate
# screen and results read from the entry's page, with the helpers in allocation_coverage_steps.rb.
# "day N of the period" counts from the first day of this quarter (the Allocate screen's default period).

After("@tracking_in_run") do
  ENV.delete(AccountEntryAllocation::TrackingAmounts::FLAG)
  AccountEntry.where(fund_id: @trk_master.id).delete_all if @trk_master
end

module TrackingInRunHelpers
  def trk_day(day) = acov_period.first + day.days

  def trk_formula!(name, formula, rule_type: "GenerateAccountEntry", sequence: 20, **attrs)
    FundFormula.create!(fund: @fund, entity_id: @fund.entity_id, name:, rule_type:, formula: formula.strip, entry_type: "Tracked",
                        rule_for: "accounting", enabled: true, roll_up: false, sequence:, **attrs)
  end

  def trk_folio_entry!(folio_id, name, date, **attrs)
    commitment = acov_commitment!(folio_id)
    AccountEntry.create!(entity_id: @fund.entity_id, fund_id: @fund.id, capital_commitment_id: commitment.id, folio_id:, name:,
                         entry_type: "Tracked", reporting_date: date, generated: true, cumulative: false, **attrs)
  end

  def trk_repair(execute)
    AccountEntryAllocation::TrackingAmountRepair.new(@fund.reload, out: StringIO.new).call(execute:)
  end

  def trk_migration = AccountEntryAllocation::IncrementalMigration.new(@fund.reload, out: StringIO.new)
end
World(TrackingInRunHelpers)

### Setup

Given("tracking amounts in allocation runs are {string}") do |state|
  ENV[AccountEntryAllocation::TrackingAmounts::FLAG] = (state == "on").to_s
  # Every run warning, to assert on without depending on how long the toast stays on screen
  @trk_warnings = []
  warnings = @trk_warnings
  allow(UserAlert).to receive(:new).and_wrap_original do |original, *args, **attrs|
    warnings << attrs[:message] if attrs[:level] == :warning
    original.call(*args, **attrs)
  end
end

Given("1 INR is {string} USD from day {int} of the period") do |rate, day|
  ExchangeRate.create!(entity_id: @fund.entity_id, from: "INR", to: "USD", rate: rate.to_d, as_of: trk_day(day))
end

# New test entities come with a USD to INR rate, whose reverse is an accepted INR to USD rate
Given("the entity has no exchange rates") do
  ExchangeRate.where(entity_id: @fund.entity_id).delete_all
end

Given("tracking currency is {string} for the entity and {string} for the fund") do |state, currency|
  entity = @fund.entity
  state == "on" ? entity.permissions.set(:enable_tracking_currency) : entity.permissions.unset(:enable_tracking_currency)
  entity.save!
  @fund.update_columns(tracking_currency: currency.presence)
  @fund.reload
end

Given("an uploaded fund-level {string} of {string} tracked at {string} in the period") do |name, amount, tracking|
  AccountEntry.create!(entity_id: @fund.entity_id, fund_id: @fund.id, name:, entry_type: "Expense", amount_cents: amount.to_d * 100,
                       tracking_amount_cents: tracking.to_d * 100, reporting_date: trk_day(10), generated: false, cumulative: false)
end

Given(/^the tracking fund splits "([^"]*)" equally( with period totals)?$/) do |name, totals|
  trk_formula!(name, "fund_account_entry.amount_cents / 2", rule_type: "AllocateAccountEntry-Name", sequence: 10,
                                                            generate_ytd_qtly: totals.present?)
end

Given("the tracking fund has a formula {string} of:") do |name, formula|
  trk_formula!(name, formula)
end

Given("the tracking fund's master fund has {string} of {string} tracked at {string} in the period") do |name, amount, tracking|
  @trk_master = FactoryBot.create(:fund, entity: @fund.entity, name: "Tracking Master Fund", currency: "INR", tracking_currency: "USD", unit_types: "A")
  AccountEntry.where(fund_id: @trk_master.id).delete_all
  @fund.update_columns(master_fund_id: @trk_master.id)
  # The feeder's own folio in the master fund: a feeder only takes entries of commitments it holds there
  investor = FactoryBot.create(:investor, entity_id: @fund.entity_id, investor_entity_id: @fund.entity_id, investor_name: "Tracking Feeder")
  held = FactoryBot.build(:capital_commitment, fund: @trk_master, investor:, folio_id: "FEEDER", folio_currency: "INR",
                                               orig_folio_committed_amount_cents: 100_000_000, unit_type: "A", fund_close: "First Close",
                                               commitment_date: trk_day(-30))
  expect(CapitalCommitmentCreate.call(capital_commitment: held).success?).to be(true), held.errors.full_messages.inspect
  held.update_columns(feeder_fund_id: @fund.id)
  AccountEntry.create!(entity_id: @fund.entity_id, fund_id: @trk_master.id, capital_commitment_id: held.id, folio_id: "FEEDER",
                       name:, entry_type: "Expense", amount_cents: amount.to_d * 100,
                       tracking_amount_cents: tracking.to_d * 100, reporting_date: trk_day(10), generated: false, cumulative: false)
end

Given("the tracking fund takes a tenth of the master fund's {string}") do |name|
  trk_formula!(name, "account_entry.amount_cents / 10", rule_type: "AllocateMasterFundAccountEntryIndividual-Name", sequence: 10)
end

# Earlier periods' generated entries: the main amount is what the 0.0125 rate gives back
Given("folio {string} was allocated {string} tracked at {string} on day {int} and {string} on day {int}") do |folio, name, first, day1, second, day2|
  [[first, day1], [second, day2]].each do |tracking, day|
    trk_folio_entry!(folio, name, trk_day(day), amount_cents: tracking.to_d * 100 / "0.0125".to_d, tracking_amount_cents: tracking.to_d * 100)
  end
end

Given("folio {string} stored {string} as {string} on day {int} and {string} on day {int}") do |folio, name, first, day1, second, day2|
  formula = FundFormula.find_by!(fund_id: @fund.id, name:)
  [[first, day1], [second, day2]].each do |total, day|
    trk_folio_entry!(folio, name, trk_day(day), amount_cents: total.to_d * 100, fund_formula_id: formula.id)
  end
end

### Actions

When("the nightly tracking currency job runs for the fund") do
  TrackingCurrencyJob.perform_now(fund_id: @fund.id)
end

When("the tracking totals fix is previewed") do
  expect(trk_migration.fix_tracking!(apply: false)).to eq(:dry_run)
end

When("the tracking totals fix is applied") do
  expect(trk_migration.fix_tracking!(apply: true)).to eq(:fixed)
end

### Results

# The entry's own page: Amount in the fund's currency, Amount (Tracking) in the tracking currency
Then("folio {string} shows {string} of {string} tracked at {string}") do |folio, name, amount, tracking|
  entries = acov_folio_entries(folio, name).to_a
  expect(entries.size).to eq(1), "expected one #{name} row for folio #{folio}, saw #{entries.size}"
  # Exact stored figure first: the page rounds to 2 decimals
  expect(entries.first.tracking_amount_cents).to eq((tracking.to_d * 100).round(2))

  visit account_entry_path(entries.first)
  { "Amount" => [amount, @fund.currency], "Amount (Tracking)" => [tracking, @fund.tracking_currency] }.each do |label, (value, currency)|
    item = find(:xpath, "//li[contains(@class,'list-group-item')][span[normalize-space()='#{label}']]")
    expect(item).to have_content(acov_money(value.to_d * 100, currency))
  end
end

Then("folio {string} has {string} stored with tracking amount {string}") do |folio, name, tracking|
  expect(acov_folio_entries(folio, name).pluck(:tracking_amount_cents)).to eq([tracking.to_d * 100])
end

Then("folio {string} has {string} stored as {string} on day {int} and {string} on day {int}") do |folio, name, first, day1, second, day2|
  stored = AccountEntry.where(fund_id: @fund.id, capital_commitment_id: acov_commitment!(folio).id, name:).pluck(:reporting_date, :amount_cents).to_h
  expect(stored).to eq(trk_day(day1) => first.to_d * 100, trk_day(day2) => second.to_d * 100)
end

Then("the fund-level total of {string} is {string} tracked at {string}") do |name, amount, tracking|
  rows = AccountEntry.where(fund_id: @fund.id, name:, generated: true, capital_commitment_id: nil)
  expect(rows.pluck(:amount_cents, :tracking_amount_cents)).to eq([[amount.to_d * 100, tracking.to_d * 100]])
end

Then("the uploaded {string} is still tracked at {string}") do |name, tracking|
  expect(AccountEntry.where(fund_id: @fund.id, name:, generated: false).pluck(:tracking_amount_cents)).to eq([tracking.to_d * 100])
end

Then("the run warned once that there was no INR to USD rate") do
  expect(@trk_warnings.grep(/No INR to USD rate/).size).to eq(1)
end

Then("the fund is not on incremental allocation") do
  expect(CommitmentAccountEntry.incremental_since_inception?(@fund.reload)).to be_falsey
end

Then(/^the tracking repair, (previewed|applied), (?:reports|corrects) (\d+) entries$/) do |mode, count|
  expect(trk_repair(mode == "applied")).to eq(count.to_i)
end

Then("the tracking totals fix is refused") do
  expect { trk_migration.fix_tracking!(apply: true) }.to raise_error(AccountEntryAllocation::IncrementalMigration::NotApplicable)
end
