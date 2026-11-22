# Excluded investors in a capital call — openspec/changes/capital-call-excluded-investors/business-rules.md
# Amounts in steps are ₹ crore (1 cr = 10^9 cents) unless the step says rupees.

module CapitalCallExclusionsHelpers
  CRORE_CENTS = 10**9

  def exclusion_folios
    @exclusion_folios ||= {}
  end

  # "A" / "Asha Investments" / "F-001" → the commitment
  def exclusion_commitment(key)
    exclusion_folios.fetch(key) { raise "No commitment #{key.inspect} in #{exclusion_folios.keys}" }.reload
  end

  def create_exclusion_investor(name)
    investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name:)
    FactoryBot.create(:investor, investor_entity_id: investor_entity.id, entity_id: @entity.id, investor_name: name)
  end

  def create_exclusion_commitment(fund, key, name, crore, fund_close, folio_currency: fund.currency, folio_cents: nil)
    investor = create_exclusion_investor(name)
    commitment = FactoryBot.build(:capital_commitment, fund:, entity: fund.entity, investor:, unit_type: "Series A",
                                                       folio_id: "F-#{format('%03d', exclusion_folios.size + 1)}", fund_close:, folio_currency:,
                                                       orig_folio_committed_amount_cents: folio_cents || (crore.to_d * CRORE_CENTS),
                                                       commitment_date: Date.new(2026, 11, 1))
    result = CapitalCommitmentCreate.call(capital_commitment: commitment)
    raise "Commitment #{name} not created: #{commitment.errors.full_messages}" unless result.success?

    exclusion_folios[key] = commitment
    exclusion_folios[name] = commitment
    commitment
  end

  def create_icp_entry(commitment, percent)
    AccountEntry.create!(entity_id: commitment.entity_id, fund_id: commitment.fund_id, capital_commitment: commitment,
                         investor_id: commitment.investor_id, folio_id: commitment.folio_id,
                         name: "Investable Capital Percentage", entry_type: "Investable Capital",
                         reporting_date: Date.new(2026, 9, 30), amount_cents: percent.to_d)
  end

  def exclusion_fund(name, entity: @entity)
    FactoryBot.create(:fund, entity:, name:, currency: "INR", unit_types: "Series A")
  end

  # "A=4.00,B=3.00,C=none" → [["A", "4.00"], ...]
  def exclusion_pairs(list)
    list.split(",").map { |pair| pair.split("=", 2).map(&:strip) }
  end

  # Compares at the precision the expectation is written in ("3.1875" → 4 decimals)
  def expect_crore(actual_cents, expected, label)
    decimals = expected.include?(".") ? expected.split(".").last.size : 0
    actual = (actual_cents.to_d / CRORE_CENTS).round(decimals).to_d
    expect(actual).to eq(expected.to_d), "#{label}: expected #{expected} cr, got #{actual.to_s('F')} cr"
  end

  def exclusion_remittance(key)
    @capital_call.capital_remittances.find_by(capital_commitment_id: exclusion_commitment(key).id)
  end

  # "basis=commitment;pct=10;closes=All;excluded=C;cover=on" — see the feature for the keys
  def build_exclusion_call(spec, fund: @fund)
    opts = spec.split(";").to_h { |kv| kv.split("=", 2).map(&:strip) }
    closes = opts.fetch("closes", "All").split("|")
    call = CapitalCall.new(fund:, entity: fund.entity, name: "Exclusions #{SecureRandom.hex(3)}",
                           call_date: Date.new(2026, 11, 15), due_date: Date.new(2026, 11, 30),
                           fund_closes: closes, percentage_called: 0)
    if opts["basis"] == "icp"
      call.call_basis = "Investable Capital Percentage"
      call.amount_to_be_called_cents = opts["amount_inr"] ? opts["amount_inr"].to_d * 100 : opts.fetch("amount").to_d * CRORE_CENTS
    elsif opts["basis"] == "upload"
      call.call_basis = "Upload"
    else
      call.call_basis = "Percentage of Commitment"
      first = opts["first"] || opts.fetch("pct", "0")
      second = opts["second"] || opts.fetch("pct", "0")
      call.close_percentages = { "First Close" => first, "Second Close" => second }
    end
    call.excluded_commitment_ids = opts["excluded"].to_s.split("|").map { |k| exclusion_folios.fetch(k).id }
    call.cover_shortfall = { "on" => true, "off" => false }[opts["cover"]]
    call
  end
end
World(CapitalCallExclusionsHelpers)

Given("the Acme exclusions fund") do
  @fund = exclusion_fund("Acme Growth Fund")
  [["A", "Asha Investments", 40, "First Close"], ["B", "Bharat Holdings", 30, "First Close"],
   ["C", "Chitra Family Trust", 20, "Second Close"], ["D", "Dev Ventures", 10, "Second Close"]].each do |key, name, crore, close|
    create_exclusion_commitment(@fund, key, name, crore, close)
  end
end

Given("investable capital percentages of {string}") do |list|
  exclusion_pairs(list).each { |key, pct| create_icp_entry(exclusion_commitment(key), pct) }
end

Given("{string} has no investable capital percentage") do |key|
  AccountEntry.where(capital_commitment_id: exclusion_commitment(key).id, name: "Investable Capital Percentage").delete_all
end

# Capital called in an earlier Upload call, per folio, in crore — this is what "room" subtracts (D9)
Given("earlier calls of {string}") do |list|
  earlier = CapitalCall.new(fund: @fund, entity: @fund.entity, name: "Earlier call #{SecureRandom.hex(3)}", call_basis: "Upload",
                            call_date: Date.new(2026, 6, 1), due_date: Date.new(2026, 6, 30), percentage_called: 0)
  expect(CapitalCallCreate.call(capital_call: earlier).success?).to be(true)
  exclusion_pairs(list).each do |key, crore|
    cc = exclusion_commitment(key)
    cr = CapitalRemittance.new(capital_call: earlier, fund: @fund, entity: @fund.entity, investor: cc.investor, capital_commitment: cc,
                               folio_id: cc.folio_id, folio_call_amount_cents: crore.to_d * CRORE_CENTS, status: "Pending", created_by: "Upload")
    expect(CapitalRemittanceCreate.call(capital_remittance: cr).success?).to be(true)
  end
end

Given("an equal fund of four investors with {string} each and investable capital {string}") do |crore, pct|
  @fund = exclusion_fund("Equal Fund")
  %w[P Q R S].each do |key|
    cc = create_exclusion_commitment(@fund, key, "Investor #{key}", crore, "First Close")
    create_icp_entry(cc, pct)
  end
end

Given("the Acme exclusions fund with Dev Ventures in USD {string} at {string} rupees per dollar") do |dollars, rate|
  @fund = exclusion_fund("Acme Growth Fund")
  ExchangeRate.create!(entity_id: @fund.entity_id, from: "USD", to: "INR", rate: rate.to_d, as_of: Date.new(2026, 11, 1))
  [["A", "Asha Investments", 40, "First Close"], ["B", "Bharat Holdings", 30, "First Close"],
   ["C", "Chitra Family Trust", 20, "Second Close"]].each do |key, name, crore, close|
    create_exclusion_commitment(@fund, key, name, crore, close)
  end
  create_exclusion_commitment(@fund, "D", "Dev Ventures", nil, "Second Close", folio_currency: "USD",
                                                                               folio_cents: dollars.delete(",").to_d * 100)
end

Given("another fund of the firm with commitment {string}") do |name|
  @other_fund = exclusion_fund("Acme Venture Fund")
  create_exclusion_commitment(@other_fund, name, name, 5, "First Close")
end

When("an exclusions call {string} is created") do |spec|
  @capital_call = build_exclusion_call(spec)
  @call_result = CapitalCallCreate.call(capital_call: @capital_call)
  @capital_call.reload if @capital_call.persisted?
end

Then("the call is created") do
  expect(@call_result.success?).to be(true), "Call not created: #{@capital_call.errors.full_messages}"
end

Then("the call is refused with {string}") do |message|
  expect(@call_result.success?).to be(false)
  expect(@capital_call.errors.full_messages).to include(message)
  expect(@capital_call).not_to be_persisted
end

Then("the remittances are {string}") do |list|
  @capital_call.reload
  exclusion_pairs(list).each do |key, expected|
    rem = exclusion_remittance(key)
    if expected == "none"
      expect(rem).to be_nil, "#{key} should have no remittance"
    else
      expect(rem).to be_present, "#{key} has no remittance"
      expect_crore(rem.computed_amount_cents, expected, key)
    end
  end
end

Then("the remittances in rupees are {string}") do |list|
  exclusion_pairs(list).each do |key, expected|
    rem = exclusion_remittance(key)
    if expected == "none"
      expect(rem).to be_nil
    else
      expect((rem.computed_amount_cents / 100).round(2)).to eq(expected.to_d), "#{key}: #{rem.computed_amount_cents / 100}"
    end
  end
end

Then("the remittance percentages are {string}") do |list|
  exclusion_pairs(list).each do |key, expected|
    expect(exclusion_remittance(key).percentage.round(4)).to eq(expected.to_d), "#{key} percentage"
  end
end

Then("the folio amount of {string} is {string} dollars") do |key, dollars|
  expect(exclusion_remittance(key).folio_call_amount_cents / 100).to eq(dollars.delete(",").to_d)
end

Then("the call has {int} remittances") do |count|
  expect(@capital_call.capital_remittances.count).to eq(count)
end

Then("the call shortfall is {string}") do |list|
  shortfall = @capital_call.reload.allocation_summary.fetch("shortfall")
  exclusion_pairs(list).each { |source, expected| expect_crore(shortfall.fetch(source), expected, "shortfall #{source}") }
end

Then("the call summary has target {string}, called {string} and {int} passes") do |target, called, passes|
  summary = @capital_call.reload.allocation_summary
  expect_crore(summary["target_cents"], target, "target")
  expect_crore(summary["called_cents"], called, "called")
  expect(summary["passes"]).to eq(passes)
end

Then("the call summary lists {string} as excluded with base {string}") do |key, base|
  row = @capital_call.reload.allocation_summary["excluded"].find { |r| r["commitment_id"] == exclusion_commitment(key).id }
  expect(row).to be_present
  expect_crore(row["base_cents"], base, "excluded base")
end

# "base=3.00;excluded=0.75;capped=0.30;cut=0;room=;capital=4.05;rounding_rupees=0.01"
Then("the breakdown of {string} is {string}") do |key, spec|
  b = exclusion_remittance(key).allocation_breakdown
  expect(b).to be_present, "#{key} has no breakdown"
  spec.split(";").each do |kv|
    field, expected = kv.split("=", 2)
    case field
    when "base" then expect_crore(b["base_cents"], expected, "base")
    when "excluded" then expect_crore(b["excluded_share_cents"], expected, "excluded share")
    when "capped" then expect_crore(b["capped_share_cents"].sum, expected, "capped share")
    when "cut" then expect_crore(b["cap_cut_cents"], expected, "cap cut")
    when "room" then expect_crore(b["room_cents"], expected, "room")
    when "capital" then expect_crore(b["capital_cents"], expected, "capital")
    when "rounding_rupees" then expect((b["rounding_cents"].to_d / 100).round(2)).to eq(expected.to_d)
    when "excluded_names" then expect(b["excluded_names"]).to eq(expected.split("|"))
    when "capped_names" then expect(b["capped_names"].flatten).to eq(expected.split("|"))
    end
  end
end

Then("no remittance has a breakdown") do
  expect(@capital_call.capital_remittances.where.not(allocation_breakdown: nil).count).to eq(0)
end

When("the call is recomputed") do
  @amounts_before = @capital_call.capital_remittances.order(:id).pluck(:computed_amount_cents)
  CapitalRemittancesRecomputeFeesJob.perform_now(@capital_call.id, @user.id)
  @capital_call.reload
end

Then("the amounts are unchanged") do
  expect(@capital_call.capital_remittances.order(:id).pluck(:computed_amount_cents)).to eq(@amounts_before)
end

# A call that existed before the release: cap_at_undrawn is false on every such row (D4)
Given("the call was created before the release") do
  # attr_readonly guards it in the app; the test sets it the way the migration left old rows
  CapitalCall.where(id: @capital_call.id).update_all(cap_at_undrawn: false)
  @capital_call.reload
end

Given("{string} has a zero folio commitment") do |key|
  # Seen on dev data: committed_amount_cents set, folio_committed_amount_cents 0 (a remittance can't be saved for it)
  exclusion_commitment(key).update_columns(folio_committed_amount_cents: 0)
end

Then("the breakdown of {string} adds up exactly") do |key|
  rem = exclusion_remittance(key)
  b = rem.allocation_breakdown
  lines = b["base_cents"].to_d + b["excluded_share_cents"].to_d - b["cap_cut_cents"].to_d +
          b["capped_share_cents"].sum(BigDecimal(0), &:to_d) + b["rounding_cents"].to_d
  expect(lines.round(2)).to eq(b["capital_cents"].to_d.round(2))
  expect(b["capital_cents"].to_d).to eq(rem.computed_amount_cents)
end
