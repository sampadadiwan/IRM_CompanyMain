# frozen_string_literal: true

# Steps for features/ai/support_assistant/allocation_answers.feature. Reused: the Support Assistant's window and
# scripted model (support_assistant_steps.rb) and "the fund has folios" (funds/allocation_run_checker.rb, which
# leaves the commitments in @arc_commitments).

module AllocationAnswerSteps
  PERIOD_COLUMNS = %w[start_date end_date].freeze

  # Stores what a finished run leaves: one entry of each figure for each folio, the total shared out equally
  def aas_allocate(fund, commitments, table)
    table.hashes.each do |row|
      run = WithValidationRules.skip do
        AllocationRun.create!(entity_id: fund.entity_id, fund:, user: @user, status: "Success", run_allocations: true, start_date: row["start_date"], end_date: row["end_date"])
      end
      row.except(*PERIOD_COLUMNS).each { |name, total| aas_entries(fund, commitments, run, name, total.to_i) }
    end
  end

  def aas_entries(fund, commitments, run, name, total)
    formula = FundFormula.find_by!(fund_id: fund.id, name:)
    share = total * 100 / commitments.size
    commitments.each do |commitment|
      AccountEntry.create!(entity_id: fund.entity_id, fund:, capital_commitment: commitment, investor: commitment.investor, folio_id: commitment.folio_id, name:, entry_type: formula.entry_type,
                           reporting_date: run.end_date, amount_cents: share, folio_amount_cents: share, cumulative: false, generated: true, fund_formula: formula, allocation_run_id: run.id)
    end
  end

  def aas_lookup(tool, name, period_end, more = {})
    @scripted_llm.calls << [tool, { "name" => name, "fund_id" => @fund.id, "period_end" => period_end }.merge(more)]
  end

  # What the lookup returned in this turn
  def aas_result(tool)
    _, result = @scripted_llm.last_results.rfind { |name, _| name == tool }
    JSON.parse(result.to_s)
  end

  def aas_money(amount, fund = @fund) = Money.new(amount.to_i * 100, fund.currency).format
end
World(AllocationAnswerSteps)

# env.rb leaves account_entries and allocation_runs out of the truncation
After("@allocation_answers") do
  fund_ids = [@fund&.id, @feeder_fund&.id].compact
  AccountEntry.where(fund_id: fund_ids).delete_all
  AllocationRun.where(fund_id: fund_ids).delete_all
end

Given("Golden Angels Fund I allocates with the formulas:") do |table|
  table.hashes.each_with_index do |row, index|
    FundFormula.new(entity_id: @fund.entity_id, fund: @fund, name: row["name"], rule_type: row["rule_type"], formula: row["formula"], entry_type: "Reporting", sequence: index + 1, enabled: true,
                    rule_for: "accounting").save!(validate: false)
  end
end

Given("Golden Angels Fund I was allocated for:") do |table|
  aas_allocate(@fund, @arc_commitments.values, table)
end

Given("the expense {string} of {string} was uploaded for {string}") do |name, amount, date|
  @uploaded_entry = AccountEntry.create!(entity_id: @fund.entity_id, fund: @fund, name:, entry_type: "Expense", reporting_date: date, amount_cents: amount.to_i * 100,
                                         folio_amount_cents: amount.to_i * 100, cumulative: false, generated: false)
end

# The feeder fund holds one folio of the master fund, has one investor of its own, and the same formulas
Given("the feeder fund {string} holds folio {string} and was allocated for:") do |fund_name, folio_id, table|
  @feeder_fund = FactoryBot.create(:fund, entity: @entity, name: fund_name, currency: @fund.currency, unit_types: @fund.unit_types, master_fund: @fund)
  @arc_commitments.fetch(folio_id).update_columns(feeder_fund_id: @feeder_fund.id)
  FundFormula.where(fund_id: @fund.id).order(:sequence).each { |formula| formula.dup.tap { |copy| copy.fund = @feeder_fund }.save!(validate: false) }
  own = @arc_commitments.values.last
  commitment = CapitalCommitment.create!(entity: @entity, fund: @feeder_fund, investor: own.investor, folio_id: "GF-1", folio_currency: @feeder_fund.currency, unit_type: own.unit_type,
                                         fund_close: "First Close", commitment_date: own.commitment_date, folio_committed_amount_cents: 1_000_000)
  aas_allocate(@feeder_fund, [commitment], table)
end

Given("the model will trace {string} for the period ending {string}") do |name, period_end|
  aas_lookup("trace_allocation_figure", name, period_end)
end

Given("the model will look up {string} for the period ending {string} with:") do |tool, period_end, json|
  more = JSON.parse(json)
  aas_lookup(tool, more.delete("name"), period_end, more)
end

Given("the model will compare the feeder fund with the master fund for {string}") do |name|
  @scripted_llm.calls << ["compare_feeder_with_master", { "name" => name, "fund_id" => @fund.id, "feeder_fund_id" => @feeder_fund.id }]
end

Then("the traced figure went through {string}") do |names|
  steps = aas_result("trace_allocation_figure").dig("biggest_move", "followed_down")
  expect(steps.pluck("figure")).to eq(names.split(", "))
end

Then("the trace ends at the uploaded entry of {string}") do |amount|
  source = aas_result("trace_allocation_figure").dig("biggest_move", "source").to_json
  expect(source).to include("/account_entries/#{@uploaded_entry.id}", aas_money(amount))
end

Then("the trace names {string} out of line in the period ending {string}") do |name, period_end|
  odd = aas_result("trace_allocation_figure").fetch("odd_inputs")
  expect(odd.map { |input| input.values_at("figure", "period_end") }).to eq([[name, period_end]])
end

Then("the trace shows {string} at {string} in every period") do |name, amount|
  trace = aas_result("trace_allocation_figure")
  expect(trace["name"]).to eq(name)
  expect(trace["recent_periods"].pluck("total").uniq).to eq([aas_money(amount)])
end

Then("the comparison says the feeder fund is {string} because of {string}") do |direction, figure|
  comparison = aas_result("compare_feeder_with_master")
  expect(comparison["feeder_is"]).to eq(direction)
  expect(comparison["made_of"].first["figure"]).to eq(figure)
end
