# Step definitions for features/funds/ledger/allocation_coverage.feature (coverage review 2026-12-08,
# allocation runs / fund formulas, gaps C6 and C23).
#
# The data (fund, folios, exchange rates, the uploaded fund-level entry, the formula) is built in Given
# steps; every run is started from the Allocate screen and every result is read back from the folio's
# Account Entries list and the entry's own page. Step texts are prefixed "allocation coverage" so they
# cannot clash with the many allocation steps elsewhere in the suite.

# allocation_runs and account_entries are excluded from DatabaseCleaner's truncation (features/support/env.rb),
# so a reused fund id would see an earlier scenario's rows. Clean them before and after.
After("@allocation_coverage") do
  next if @fund.nil?

  AccountEntry.where(fund_id: @fund.id).delete_all
  AllocationRun.where(fund_id: @fund.id).delete_all
end

# Helpers live in a uniquely named World module, so no top-level method can be overwritten by another file
module AllocationCoverageHelpers
  # The period the Allocate screen defaults to (this quarter): every run here uses the form's own dates
  def acov_period
    today = Time.zone.today
    [today.beginning_of_quarter, today.end_of_quarter]
  end

  def acov_commitment!(folio_id)
    CapitalCommitment.find_by!(fund_id: @fund.id, folio_id:)
  end

  # Display string the screens use for an amount in cents
  def acov_money(cents, currency)
    money_to_currency(Money.new(cents, currency), {})
  end

  # The generated (allocated) rows of one folio for one name in the period
  def acov_folio_entries(folio_id, name)
    start_date, end_date = acov_period
    AccountEntry.where(fund_id: @fund.id, capital_commitment_id: acov_commitment!(folio_id).id, name:,
                       generated: true, reporting_date: start_date..end_date)
  end

  def acov_latest_run
    AllocationRun.where(fund_id: @fund.id).order(:id).last
  end
end
World(AllocationCoverageHelpers)

### Setup ######################################################################

Given("the allocation coverage ledger is empty") do
  AccountEntry.where(fund_id: @fund.id).delete_all
  AllocationRun.where(fund_id: @fund.id).delete_all
end

# "1 USD = 80 INR": both directions are stored, dated well before the period, so commitment creation
# (folio -> fund currency) and allocation (fund -> folio currency) both find a rate
Given("the allocation coverage exchange rate is 1 {string} = {int} {string}") do |from, rate, to|
  as_of = acov_period.first - 60.days
  ExchangeRate.create!(entity_id: @fund.entity_id, from:, to:, rate:, as_of:)
  ExchangeRate.create!(entity_id: @fund.entity_id, from: to, to: from, rate: (1.0 / rate).round(8), as_of:)
end

# A folio committing `amount` (major units) in `currency`, dated before the period
Given("the allocation coverage fund has folio {string} in {string} committing {string}") do |folio_id, currency, amount|
  holder = FactoryBot.create(:entity, entity_type: "Investor", name: "Folio #{folio_id} Holder #{SecureRandom.hex(2)}")
  investor = FactoryBot.create(:investor, entity_id: @fund.entity_id, investor_entity_id: holder.id,
                                          investor_name: holder.name)
  commitment = FactoryBot.build(:capital_commitment, fund: @fund, investor:, folio_id:, folio_currency: currency,
                                                     orig_folio_committed_amount_cents: amount.to_d * 100,
                                                     unit_type: @fund.unit_types.to_s.split(",").first&.strip,
                                                     fund_close: "First Close",
                                                     commitment_date: acov_period.first - 30.days)
  result = CapitalCommitmentCreate.call(capital_commitment: commitment)
  expect(result.success?).to be(true), commitment.errors.full_messages.inspect
end

# What the AccountEntry import saves for a fund-level row (no Folio No) with both "Amount (Fund Currency)"
# and "Amount (Folio Currency)" filled in (ImportAccountEntry keeps folio_amount_cents on fund-level rows)
Given("an uploaded fund-level {string} of {string} with {string} {string} in the period") do |name, amount, _column, folio_amount|
  @acov_fund_entry = AccountEntry.create!(entity_id: @fund.entity_id, fund_id: @fund.id, name:, entry_type: "Expense",
                                          amount_cents: amount.to_d * 100, folio_amount_cents: folio_amount.to_d * 100,
                                          reporting_date: acov_period.first + 10.days, generated: false, cumulative: false)
end

Given("an uploaded fund-level {string} of {string} in the period") do |name, amount|
  @acov_fund_entry = AccountEntry.create!(entity_id: @fund.entity_id, fund_id: @fund.id, name:, entry_type: "Expense",
                                          amount_cents: amount.to_d * 100,
                                          reporting_date: acov_period.first + 10.days, generated: false, cumulative: false)
end

Given("the allocation coverage fund has an {string} formula {string} with formula:") do |rule_type, name, formula|
  FundFormula.create!(fund: @fund, entity_id: @fund.entity_id, name:, rule_type:, formula: formula.strip,
                      entry_type: "Allocated #{name}", rule_for: "accounting", enabled: true, roll_up: false,
                      sequence: 10)
end

# The data change between the two runs: a Top Up commitment adjustment on one folio
Given("folio {string} is topped up by {string} through a commitment adjustment") do |folio_id, amount|
  commitment = acov_commitment!(folio_id)
  adjustment = CommitmentAdjustment.new(entity_id: @fund.entity_id, capital_commitment: commitment, fund: @fund,
                                        as_of: Time.zone.today, reason: "Coverage top up", adjustment_type: "Top Up",
                                        folio_amount_cents: amount.to_d * 100)
  expect(AdjustmentCreate.wtf?(commitment_adjustment: adjustment).success?).to be(true), adjustment.errors.full_messages.inspect
  expect(commitment.reload.committed_amount_cents).to be > commitment.orig_committed_amount_cents
end

### Runs (from the Allocate screen) ############################################

# Reuses the same screen path as "that Account Entries are allocated", then waits for the run to end
When("I allocate this quarter from the Allocate screen") do
  visit allocate_form_fund_path(@fund.id, run_allocations: true)
  click_on("Submit")
  eventually(timeout: 60) do
    run = acov_latest_run
    expect(run).to be_present
    expect(run.reload.unfinished?).to be(false)
  end
  @allocation_run = acov_latest_run
end

When("I re-run this quarter from the Allocate screen, confirming the replace popup") do
  @runs_before = AllocationRun.where(fund_id: @fund.id).count
  visit allocate_form_fund_path(@fund.id, run_allocations: true)
  click_on("Submit")
  within("#allocationReplaceModal") do
    check("allocation_replace_acknowledge")
    click_on("Delete and re-run")
  end
  eventually(timeout: 60) do
    expect(AllocationRun.where(fund_id: @fund.id).count).to eq(@runs_before + 1)
    expect(acov_latest_run.unfinished?).to be(false)
  end
  @allocation_run = acov_latest_run
end

Then("the allocation coverage run succeeded") do
  expect(acov_latest_run.status).to eq("Success")
end

### Assertions #################################################################

# Reads the folio's Account Entries list (one row for the name, with the amount), then the entry's own page
# (Amount and Amount (Folio)). Amounts are major units in the fund's / folio's currency.
Then("folio {string} shows {string} with amount {string} and folio amount {string}") do |folio_id, name, amount, folio_amount|
  commitment = acov_commitment!(folio_id)
  amount_text = acov_money(amount.to_d * 100, @fund.currency)
  folio_text = acov_money(folio_amount.to_d * 100, commitment.folio_currency)

  # The list, limited to this folio
  visit account_entries_path(capital_commitment_id: commitment.id, fund_id: @fund.id)
  rows = all("table tbody tr", text: name)
  expect(rows.size).to eq(1), "expected one #{name} row for folio #{folio_id}, saw #{rows.size}"
  expect(rows.first).to have_content(amount_text)

  # The entry's page shows both amounts
  entry = acov_folio_entries(folio_id, name).first
  visit account_entry_path(entry)
  amount_item = find(:xpath, "//li[contains(@class,'list-group-item')][span[normalize-space()='Amount']]")
  expect(amount_item).to have_content(amount_text)
  folio_item = find(:xpath, "//li[contains(@class,'list-group-item')][span[normalize-space()='Amount (Folio)']]")
  expect(folio_item).to have_content(folio_text)
end

Then("the allocated {string} amounts tie to the fund entry in both currencies") do |name|
  fund_total = @acov_fund_entry.amount_cents
  entries = AccountEntry.where(fund_id: @fund.id, name:, generated: true).where.not(capital_commitment_id: nil)
                        .includes(:capital_commitment).to_a
  # Fund currency: the shares add up to the fund-level entry
  expect(entries.sum(&:amount_cents)).to eq(fund_total)
  # Folio currency: each folio amount, converted back at the stored rate, adds up to the same total
  rates = { @fund.currency => 1 }
  in_fund_currency = entries.sum do |e|
    currency = e.capital_commitment.folio_currency
    rates[currency] ||= ExchangeRate.where(entity_id: @fund.entity_id, from: currency, to: @fund.currency).order(:as_of).last.rate
    e.folio_amount_cents * rates[currency]
  end
  expect(in_fund_currency.round).to eq(fund_total.round)
end

Then("folio {string} has exactly {int} {string} row(s) in the period") do |folio_id, count, name|
  expect(acov_folio_entries(folio_id, name).count).to eq(count)
end

Then("every {string} row in the period belongs to the latest run") do |name|
  start_date, end_date = acov_period
  run_ids = AccountEntry.where(fund_id: @fund.id, name:, generated: true, reporting_date: start_date..end_date)
                        .distinct.pluck(:allocation_run_id)
  expect(run_ids).to eq([acov_latest_run.id])
end
