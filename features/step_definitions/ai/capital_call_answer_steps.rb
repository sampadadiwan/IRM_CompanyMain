# frozen_string_literal: true

# Steps for the Support Assistant's capital call answers:
#   features/ai/support_assistant/capital_call_diagnosis.feature         (D — where a call is, what it waits for)
#   features/ai/support_assistant/capital_call_investor_answers.feature  (I — an investor's amount, remittance, units)
#   features/ai/support_assistant/capital_call_preview.feature           (P — a call before it is made)
# Worked examples: openspec/changes/add-support-assistant-capital-calls/business-rules.md
#
# Reused: the window and the scripted model (support_assistant_steps.rb: "the model will answer", "Meera asks the
# Support Assistant", "the lookup … returned …"), and the capital call journey steps (capital_call_journey_steps.rb),
# which read @capital_call. Amounts in these steps are whole rupees; they are compared as the lookups format them.

module CapitalCallAnswerSteps
  CALL_DATE = Date.new(2026, 12, 1)

  # folio id or investor name → commitment
  def cca_folios = (@cca_folios ||= {})

  def cca_commitment(key)
    cca_folios.fetch(key) { raise "No folio #{key.inspect} in #{cca_folios.keys}" }.reload
  end

  def cca_calls = (@cca_calls ||= {})

  def cca_call(name) = cca_calls.fetch(name) { raise "No call #{name.inspect} in #{cca_calls.keys}" }.reload

  def cca_money(rupees, currency = "INR") = Money.new(rupees.to_s.delete(",").to_d * 100, currency).format

  # One investor with a contact who receives Capital Call emails, a KYC and a commitment (in folio currency)
  def cca_add_folio(row)
    steps %(Given there is an existing investor "name=#{row['investor']}" with "1" users)
    AccessRight.create!(owner: @fund, access_type: "Fund", metadata: "Investor", access_to_investor_id: @investor.id, entity: @entity)
    currency = row["currency"].presence || @fund.currency
    amount = row["committed"].to_s.delete(",").to_d
    commitment = FactoryBot.build(:capital_commitment, fund: @fund, entity: @entity, investor: @investor, folio_id: row["folio"],
                                                       unit_type: row["unit_type"].presence, fund_close: row["close"], folio_currency: currency,
                                                       orig_folio_committed_amount_cents: [amount, 1].max * 100, commitment_date: Date.new(2026, 11, 1))
    result = CapitalCommitmentCreate.call(capital_commitment: commitment)
    raise "Commitment #{row['folio']} not created: #{commitment.errors.full_messages}" unless result.success?

    # E28 — a commitment of zero cannot be saved through the form; the test leaves it as old data does
    commitment.update_columns(committed_amount_cents: 0, folio_committed_amount_cents: 0, orig_folio_committed_amount_cents: 0) if amount.zero?
    cca_kyc(commitment, row["kyc"] != "unverified")
    cca_folios[row["folio"]] = cca_folios[row["investor"]] = commitment
  end

  def cca_kyc(commitment, verified)
    status = verified ? "verified" : "draft_saved"
    kyc = FactoryBot.build(:investor_kyc, investor: commitment.investor, entity: @entity, full_name: commitment.investor_name,
                                          verified:, completed_by_investor: verified, submission_status: status)
    kyc.save(validate: false)
    commitment.update_columns(investor_kyc_id: kyc.id)
  end

  # "pct=10;closes=First Close;excluded=GA-4;cover=on;basis=icp;amount=10000000;upload"
  def cca_build_call(name, spec, fund: @fund)
    # A bare flag ("imported") reads as true
    opts = spec.to_s.split(";").to_h do |kv|
      key, value = kv.split("=", 2).map(&:strip)
      [key, value || "true"]
    end
    call = CapitalCall.new(fund:, entity: fund.entity, name:, call_date: CALL_DATE, due_date: CALL_DATE + 15,
                           fund_closes: opts.fetch("closes", "All").split("|"), percentage_called: 0)
    case opts["basis"]
    when "icp"
      call.call_basis = "Investable Capital Percentage"
      call.amount_to_be_called_cents = opts.fetch("amount").to_d * 100
    when "upload"
      call.call_basis = "Upload"
    else
      call.call_basis = "Percentage of Commitment"
      pct = opts.fetch("pct", "10")
      call.percentage_called = pct.to_d
      call.close_percentages = call.fund_closes.include?("All") ? { "First Close" => pct, "Second Close" => pct } : call.fund_closes.index_with(pct)
    end
    call.excluded_commitment_ids = opts["excluded"].to_s.split("|").map { |key| cca_commitment(key).id }
    call.cover_shortfall = { "on" => true, "off" => false }[opts["cover"]]
    call.manual_generation = true if opts.key?("imported")
    # E4 — "Send call notice" off on the form
    call.send_call_notice_flag = false if opts.key?("no_notices")
    if opts["prices"]
      call.unit_prices = opts["prices"].split("|").to_h do |pair|
        type, price = pair.split(":")
        [type, { "price" => price, "premium" => "0" }]
      end
    end
    call
  end

  def cca_create_call(name, spec, fund: @fund)
    call = cca_build_call(name, spec, fund:)
    result = CapitalCallCreate.call(capital_call: call)
    raise "Call #{name} not created: #{call.errors.full_messages}" unless result.success?

    @capital_call = cca_calls[name] = call.reload
  end

  def cca_remittance(call_name, folio)
    cca_call(call_name).capital_remittances.find_by!(capital_commitment_id: cca_commitment(folio).id)
  end

  # Queues a lookup whose ids are known only when the scenario runs (ScriptedLlm calls the lambda)
  def cca_lookup(tool, &args) = @scripted_llm.calls << [tool, args]

  # What the lookup returned in this turn
  def cca_result(tool)
    _, result = @scripted_llm.last_results.rfind { |name, _| name == tool }
    raise "#{tool} was not looked up" unless result

    JSON.parse(result.to_s)
  end

  # Runs a block counting the SQL it issues (schema and cached reads left out)
  def cca_count_queries
    count = 0
    subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
      count += 1 unless payload[:name] == "SCHEMA" || payload[:cached]
    end
    yield
    count
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
  end
end
World(CapitalCallAnswerSteps)

# env.rb leaves account_entries out of the truncation (E24 stores investable capital percentages)
After("@capital_call_answers") do
  AccountEntry.where(fund_id: @fund.id).delete_all if @fund
end

# ── Setup ───────────────────────────────────────────────────────────────────────

# Columns: folio | investor | committed (rupees, in the folio's currency) | close | unit_type | currency | kyc
Given("Golden Angels Fund I has the folios:") do |table|
  @fund.update_columns(unit_types: "Class A, Class B", currency: "INR")
  table.hashes.each { |row| cca_add_folio(row) }
end

Given("Golden Angels Fund I has no unit types") do
  @fund.update_columns(unit_types: nil)
end

Given("one US dollar is {string} rupees on {string}") do |rate, date|
  ExchangeRate.create!(entity_id: @entity.id, from: "USD", to: "INR", rate: rate.to_d, as_of: Date.parse(date))
end

# An account-entry call converts each share into the folio's currency, so a dollar folio needs this direction too
Given("one rupee is {string} US dollars on {string}") do |rate, date|
  ExchangeRate.create!(entity_id: @entity.id, from: "INR", to: "USD", rate: rate.to_d, as_of: Date.parse(date))
end

# Capital called in an earlier Upload call: this is what "left uncalled" subtracts
Given("{string} was called {string} rupees in an earlier call") do |folio, rupees|
  earlier = cca_calls["Earlier call"] || cca_create_call("Earlier call", "basis=upload")
  commitment = cca_commitment(folio)
  remittance = CapitalRemittance.new(capital_call: earlier, fund: @fund, entity: @entity, investor: commitment.investor, capital_commitment: commitment,
                                     folio_id: commitment.folio_id, folio_call_amount_cents: rupees.delete(",").to_d * 100, status: "Pending", created_by: "Upload")
  expect(CapitalRemittanceCreate.call(capital_remittance: remittance).success?).to be(true), remittance.errors.full_messages.inspect
end

Given("the capital call {string} of {string} was made") do |name, spec|
  cca_create_call(name, spec)
end

Given("the capital call {string} of {string} was made {int} minutes ago") do |name, spec, minutes|
  cca_create_call(name, spec)
  @capital_call.update_columns(created_at: minutes.minutes.ago)
end

# E31, E12 — the call is there, its remittances are not (yet)
Given("the capital call {string} of {string} has no remittances yet") do |name, spec|
  cca_create_call(name, spec)
  @capital_call.capital_remittances.delete_all
end

Given("the call was made before CapHive stored the working") do
  CapitalCall.where(id: @capital_call.id).update_all(cap_at_undrawn: false)
  @capital_call.capital_remittances.update_all(allocation_breakdown: nil)
end

Given("{string} is now committed {string} rupees") do |folio, rupees|
  cents = rupees.delete(",").to_d * 100
  cca_commitment(folio).update_columns(committed_amount_cents: cents, folio_committed_amount_cents: cents)
end

Given("{string} has a capital fee of {string} and other fees of {string} on {string}") do |folio, capital_fee, other_fee, call|
  remittance = cca_remittance(call, folio)
  capital = capital_fee.delete(",").to_d * 100
  remittance.update_columns(capital_fee_cents: capital, other_fee_cents: other_fee.delete(",").to_d * 100,
                            call_amount_cents: remittance.call_amount_cents + capital)
end

Given("the call was approved") do
  @capital_call.update_columns(approved: true, approved_by_user_id: @user.id)
end

# Every remittance's notice generated, approved and sent, except those named
Given("every notice is sent except those of {string}") do |folios|
  steps %(Given the call's notices are generated and approved)
  @capital_call.capital_remittances.update_all(notification_sent: true)
  ids = folios.split(", ").map { |key| cca_commitment(key).id }
  @capital_call.capital_remittances.where(capital_commitment_id: ids).update_all(notification_sent: false)
end

# H3 — notices generated (not approved) for every remittance but those named
Given("every notice is generated except that of {string}") do |folios|
  ids = folios.split(", ").map { |key| cca_commitment(key).id }
  @capital_call.capital_remittances.where.not(capital_commitment_id: ids).find_each { |remittance| create_generated_notice(remittance) }
end

# H2 — Allocate Units has run: each verified remittance has its units
Given("every verified remittance was issued units") do
  @capital_call.capital_remittances.where(verified: true).find_each do |remittance|
    FundUnit.create!(entity_id: @entity.id, fund: @fund, capital_commitment: remittance.capital_commitment, investor_id: remittance.investor_id, owner: remittance,
                     unit_type: remittance.capital_commitment.unit_type, quantity: 100, price_cents: 100_00, issue_date: CapitalCallAnswerSteps::CALL_DATE + 20, reason: "Allocation")
  end
end

Given("Golden Angels turns on maker-checker for approvals") do
  setting = @entity.entity_setting || @entity.create_entity_setting!
  setting.update_columns(approval_maker_checker: true)
end

Given("{string} has nobody subscribed to Capital Call emails") do |folio|
  InvestorAccess.where(investor_id: cca_commitment(folio).investor_id).update_all(approved: false)
end

Given("{string} is set to skip doc gen") do |folio|
  commitment = cca_commitment(folio)
  commitment.update_column(:json_fields, (commitment.json_fields || {}).merge("skip_doc_gen" => "Yes"))
end

# Payments recorded on the remittances, not verified (E9)
Given("{string} paid in full and the payment is not verified") do |folios|
  folios.split(", ").each do |folio|
    remittance = cca_remittance(@capital_call.name, folio)
    remittance.update_columns(collected_amount_cents: remittance.call_amount_cents, folio_collected_amount_cents: remittance.folio_call_amount_cents,
                              status: "Paid", verified: false, payment_date: CapitalCallAnswerSteps::CALL_DATE + 5)
  end
end

Given("{string} paid in full and the payment is verified") do |folios|
  folios.split(", ").each do |folio|
    remittance = cca_remittance(@capital_call.name, folio)
    remittance.update_columns(collected_amount_cents: remittance.call_amount_cents, folio_collected_amount_cents: remittance.folio_call_amount_cents,
                              status: "Paid", verified: true, payment_date: CapitalCallAnswerSteps::CALL_DATE + 5)
  end
end

Given("{string} was issued {int} {string} units at {string} rupees on {string}") do |folio, quantity, unit_type, price, call|
  remittance = cca_remittance(call, folio)
  FundUnit.create!(entity_id: @entity.id, fund: @fund, capital_commitment: remittance.capital_commitment, investor_id: remittance.investor_id, owner: remittance,
                   unit_type:, quantity:, price_cents: price.delete(",").to_d * 100, issue_date: CapitalCallAnswerSteps::CALL_DATE + 20, reason: "Allocation for #{call}")
end

# The firm's approval rule: the call cannot be approved while a remittance has no notice (H3)
Given("the firm blocks approval while a remittance has no notice") do
  # Same condition as the default rule capital_call_remittances_without_notices (ValidationRulesDefaults), as a blocker
  ValidationRule.create!(entity_id: @entity.id, target_model: "CapitalCall", name: "remittances_without_notices_blocker", severity: "blocker", enabled: true,
                         condition_tree: { "op" => "AND", "conditions" => [{ "field" => "context.remittances_without_notices", "op" => "not_blank" }] },
                         params: {}, message_template: "Call notices have not been generated for: %{remittances_without_notices}")
end

# Rows of a failed remittance upload (E14, E30): an upload's errors name rows, not investors
Given("the remittance upload of {string} failed on row {int} with {string}") do |call, row, message|
  # The upload's page partial (broadcast on save) reads the file, so it has one
  ImportUpload.new(entity: @entity, owner: cca_call(call), user: @user, name: "Remittances", import_type: "CapitalRemittance",
                   status: "Failed", total_rows_count: 8, processed_row_count: 7, failed_row_count: 1,
                   import_file: File.open(Dir["public/sample_uploads/*.xlsx"].min, "rb"),
                   row_errors: [{ "row" => row, "message" => message }]).tap { |upload| upload.save!(validate: false) }
  # The rows that did import point at the upload, as the import leaves them (CreateRemittances reads it through them)
  cca_call(call).capital_remittances.update_all(import_upload_id: ImportUpload.where(owner: cca_call(call)).maximum(:id))
end

Given("{string} also holds {string} of {string} rupees in {string}") do |investor, folio, rupees, close|
  existing = cca_commitment(investor)
  commitment = FactoryBot.build(:capital_commitment, fund: @fund, entity: @entity, investor: existing.investor, folio_id: folio, unit_type: existing.unit_type,
                                                     fund_close: close, folio_currency: @fund.currency, orig_folio_committed_amount_cents: rupees.delete(",").to_d * 100,
                                                     commitment_date: Date.new(2026, 11, 1))
  expect(CapitalCommitmentCreate.call(capital_commitment: commitment).success?).to be(true), commitment.errors.full_messages.inspect
  commitment.update_columns(investor_kyc_id: existing.investor_kyc_id)
  cca_folios[folio] = commitment
end

# H7 — a commitment added after the call's remittances were made
# Adding a commitment makes its remittance in open calls by itself; the test removes it, as a generation that stopped leaves it
Given("{string} committed {string} rupees in {string} after the remittances were made") do |investor, rupees, close|
  commitment = cca_add_folio("folio" => "GA-14", "investor" => investor, "committed" => rupees, "close" => close, "unit_type" => "Class A")
  CapitalRemittance.where(capital_call_id: @capital_call.id, capital_commitment_id: commitment.id).delete_all
end

# E24 — the account entry an Investable Capital Percentage call reads, per folio
Given("the investable capital percentages are {string}") do |list|
  list.split(", ").each do |pair|
    folio, pct = pair.split("=")
    commitment = cca_commitment(folio)
    AccountEntry.create!(entity_id: @entity.id, fund_id: @fund.id, capital_commitment: commitment, investor_id: commitment.investor_id, folio_id: commitment.folio_id,
                         name: "Investable Capital Percentage", entry_type: "Investable Capital", reporting_date: Date.new(2026, 9, 30), amount_cents: pct.to_d)
  end
end

# E21 — an Upload call's remittance, as the remittance sheet leaves it
Given("{string} was uploaded for {string} rupees in {string}") do |folio, rupees, call|
  commitment = cca_commitment(folio)
  cents = rupees.delete(",").to_d * 100
  remittance = CapitalRemittance.new(capital_call: cca_call(call), fund: @fund, entity: @entity, investor: commitment.investor, capital_commitment: commitment,
                                     folio_id: commitment.folio_id, created_by: "Upload", call_basis: "Upload", status: "Pending",
                                     call_amount_cents: cents, folio_call_amount_cents: cents)
  expect(CapitalRemittanceCreate.call(capital_remittance: remittance).success?).to be(true), remittance.errors.full_messages.inspect
end

# E41 — a dollar folio whose only rate starts after the call date being previewed
Given("{string} holds the dollar folio {string} of {string} dollars in {string}, at {string} rupees a dollar from {string}") do |investor, folio, dollars, close, rate, date|
  ExchangeRate.create!(entity_id: @entity.id, from: "USD", to: "INR", rate: rate.to_d, as_of: Date.parse(date))
  cca_add_folio("folio" => folio, "investor" => investor, "committed" => dollars, "close" => close, "unit_type" => "Class A", "currency" => "USD")
end

# E37 — verified, with nothing collected
Given("{string} is verified with nothing collected") do |folio|
  cca_remittance(@capital_call.name, folio).update_columns(verified: true, collected_amount_cents: 0, folio_collected_amount_cents: 0)
end

# E17 — the firm took the CFO sign-off out of its Full journey before the call was made
Given("the firm's Full journey has no {string} step") do |name|
  template = WorkflowTemplate.find_by!(entity: @entity, system_key: CapitalCallJourneySetup::FULL_KEY)
  template.workflow_steps.find_by!(name:).destroy!
end

# E13 — a remittance the team means to leave out (the investor's remittance removed after the call was made)
Given("the remittance of {string} was removed from the call") do |folio|
  cca_remittance(@capital_call.name, folio).destroy!
end

# E13 — Mark reviewed with a reason on the journey panel (the panel's own service; the screen is covered by
# features/funds/capital_calls/capital_call_journey_review.feature)
Given("Meera marked {string} reviewed with the reason {string}") do |task, reason|
  instance = journey_instance(@capital_call.reload)
  result = WorkflowAcknowledge.call(instance:, step_position: journey_position(instance, task), user: @user, note: reason)
  expect(result.success?).to be(true), "#{task}: #{result[:errors]}"
end

# E26 — the cent the call moved so its total is exact, as the allocation stored it on the remittance
Given("the stored working of {string} in {string} has a rounding of {string} rupees") do |folio, call, rupees|
  remittance = cca_remittance(call, folio)
  breakdown = remittance.allocation_breakdown
  breakdown = JSON.parse(breakdown) if breakdown.is_a?(String)
  expect(breakdown).to be_present, "#{folio} has no stored working in #{call}"
  remittance.update_columns(allocation_breakdown: breakdown.merge("rounding_cents" => rupees.to_d * 100))
end

# The other firm (X1, X5, X6, X8)
Given("Blue Peak Capital has the fund {string} with the call {string}") do |fund_name, call_name|
  entity = FactoryBot.create(:entity, name: "Blue Peak Capital", entity_type: "Investment Fund")
  @other_fund = FactoryBot.create(:fund, entity:, name: fund_name, currency: "INR")
  # Only its id matters here: a call needs commitments to pass the form (capital_call_requires_commitments)
  @other_call = CapitalCall.new(fund: @other_fund, entity:, name: call_name, call_basis: "Upload", call_date: CapitalCallAnswerSteps::CALL_DATE, due_date: CapitalCallAnswerSteps::CALL_DATE + 15, percentage_called: 0)
  @other_call.save!(validate: false)
end

# X7 — a colleague who may see calls in the fund but not create them
Given("Arjun Rao of Golden Angels may view but not create capital calls") do
  @arjun = FactoryBot.create(:user, entity: @entity, first_name: "Arjun", last_name: "Rao")
  @arjun.add_role(:employee)
  # As employee_fund_access_steps.rb grants it: read, without create
  AccessRight.create!(owner: @fund, entity_id: @entity.id, user_id: @arjun.id, permissions: ["read"])
end

# ── The model's script ─────────────────────────────────────────────────────────

Given("the model will diagnose {string}") do |name|
  cca_lookup("diagnose_capital_call") { { "capital_call_id" => cca_call(name).id } }
end

Given("the model will diagnose Blue Peak's call") do
  cca_lookup("diagnose_capital_call") { { "capital_call_id" => @other_call.id } }
end

Given("the model will explain the amount of {string} in {string}") do |investor, call|
  cca_lookup("explain_remittance_amount") { { "capital_call_id" => cca_call(call).id, "investor_name" => investor } }
end

# X5 — Blue Peak's call asked for by its id, with an investor name: the call itself reads as missing
Given("the model will explain the amount of {string} in Blue Peak's call") do |investor|
  cca_lookup("explain_remittance_amount") { { "capital_call_id" => @other_call.id, "investor_name" => investor } }
end

Given("the model will ask why {string} has no remittance in {string}") do |investor, call|
  cca_lookup("why_no_remittance") { { "capital_call_id" => cca_call(call).id, "investor_name" => investor } }
end

Given("the model will ask why {string} has no remittance in Blue Peak's call") do |investor|
  cca_lookup("why_no_remittance") { { "capital_call_id" => @other_call.id, "investor_name" => investor } }
end

# H13 — the notices guide's own lookup, for one investor's remittance in the call
Given("the model will ask why {string}'s call notice in {string} was not sent") do |folio, call|
  cca_lookup("explain_notice_status") { { "record_type" => "CapitalRemittance", "record_id" => cca_remittance(call, folio).id, "notice" => "call_notice" } }
end

# E46 — the payments guide's list: the call's remittances with money recorded but not verified
Given("the model will list the payments not verified in {string}") do |call|
  cca_lookup("list_capital_remittances") do
    { "query" => { "capital_call_id_eq" => cca_call(call).id, "verified_eq" => false, "collected_amount_gt" => 0 } }
  end
end

Given("the model will ask why {string} has no units in {string}") do |investor, call|
  cca_lookup("why_no_units") { { "capital_call_id" => cca_call(call).id, "investor_name" => investor } }
end

# Arguments as JSON; the fund is Golden Angels Fund I unless fund_id names Blue Peak's ("other")
Given("the model will preview a call with:") do |json|
  cca_lookup("preview_capital_call") do
    args = JSON.parse(json)
    fund = args.delete("fund") == "other" ? @other_fund : @fund
    args.merge("fund_id" => fund.id)
  end
end

When("Arjun asks the Support Assistant {string}") do |question|
  log_in(@arjun)
  @user = @arjun
  sa_ask(question)
end

When("Meera opens the capital call {string}") do |name|
  visit capital_call_path(cca_call(name))
end

# X2 — the registry's own gate, as the chat and the /mcp server both ask it
Then("Meera is not offered {string}") do |names|
  offered = McpToolRegistry.for(@user.reload).map(&:tool_name)
  names.split(", ").each { |name| expect(offered).not_to include(name) }
end

# ── Diagnosis (D) ──────────────────────────────────────────────────────────────

Then("the call is {string}, waiting on {string}") do |overall, step|
  result = cca_result("diagnose_capital_call")
  expect(result["overall"]).to eq(overall)
  expect(result.dig("current_step", "name")).to eq(step)
end

Then("the call is {string} with no step waiting") do |overall|
  result = cca_result("diagnose_capital_call")
  expect(result["overall"]).to eq(overall)
  expect(result["current_step"]).to be_nil
end

Then("the waiting step says {string}") do |message|
  expect(cca_result("diagnose_capital_call").dig("current_step", "message")).to include(message)
end

Then("the waiting step's button is {string}") do |label|
  expect(cca_result("diagnose_capital_call").dig("current_step", "action", "label")).to eq(label)
end

# Columns: step | state  (only the rows listed are checked, in order)
Then("the call's steps are:") do |table|
  steps = cca_result("diagnose_capital_call")["steps"].to_h { |step| [step["name"], step["state"]] }
  table.hashes.each { |row| expect(steps[row["step"]]).to eq(row["state"]), "#{row['step']}: #{steps.inspect}" }
end

# E2 — the diagnosis's message for the waiting step is the step bar's, word for word
Then("the waiting step reads as the step bar does") do
  instance = journey_instance(@capital_call.reload)
  bar = instance.step_results.values.find { |result| result["status"] == "current" }
  expect(cca_result("diagnose_capital_call").dig("current_step", "message")).to eq(bar["message"])
end

Then("the call's steps are only {string}") do |names|
  expect(cca_result("diagnose_capital_call")["steps"].pluck("name")).to eq(names.split(", "))
end

Then("the call's steps do not include {string}") do |name|
  expect(cca_result("diagnose_capital_call")["steps"].pluck("name")).not_to include(name)
end

# A finding of that severity whose text includes the message and which names the investors listed ("" for none)
Then("the diagnosis has a {string} saying {string} naming {string}") do |severity, message, names|
  findings = cca_result("diagnose_capital_call")["findings"].select { |finding| finding["severity"] == severity }
  finding = findings.find { |candidate| candidate["message"].to_s.include?(message) }
  expect(finding).to be_present, "no #{severity} with #{message.inspect} in #{findings.inspect}"
  # Names as a list (investors) or, for the firm rule's own wording, as text (investors_named)
  named = Array(finding["investors"]).pluck("investor").join(", ") + finding["investors_named"].to_s
  names.split(", ").each { |name| expect(named).to include(name) }
end

Then("the diagnosis has no finding saying {string}") do |message|
  expect(cca_result("diagnose_capital_call")["findings"].to_json).not_to include(message)
end

Then("the waiting step names {int} investors and {int} more") do |named, more|
  finding = cca_result("diagnose_capital_call")["findings"].find { |candidate| candidate["investors"].present? && candidate["severity"] == "problem" }
  expect(finding["investors"].size).to eq(named)
  expect(finding["more"]).to eq(more)
end

Then("the diagnosis says {string} rupees were paid but not verified on {int} remittances") do |rupees, count|
  text = cca_result("diagnose_capital_call")["findings"].to_json
  expect(text).to include(cca_money(rupees), count.to_s)
end

Then("diagnosing {string} takes at most {int} queries") do |name, budget|
  call = cca_call(name)
  used = cca_count_queries { CallReview::Diagnosis.new(call).call }
  expect(used).to be <= budget
end

Then("the call {string} is still not approved") do |name|
  expect(cca_call(name).approved).to be(false)
end

# ── Investor answers (I) ───────────────────────────────────────────────────────

# Columns: label (part of it) | amount (rupees; "-" before it for a cut). The lines listed appear in this order;
# other lines (a rounding cent) may sit between them.
Then("the amount is worked out as:") do |table|
  lines = cca_result("explain_remittance_amount")["lines"]
  position = -1
  table.hashes.each do |row|
    found = lines.each_index.find { |i| i > position && lines[i]["label"].include?(row["label"]) }
    expect(found).to be_present, "no line #{row['label'].inspect} after line #{position} in #{lines.inspect}"
    expected = row["amount"].start_with?("-") ? "-#{cca_money(row['amount'].delete('-'))}" : cca_money(row["amount"])
    expect(lines[found]["amount"]).to eq(expected)
    position = found
  end
end

Then("the amount has no line {string}") do |label|
  expect(cca_result("explain_remittance_amount")["lines"].pluck("label").join("\n")).not_to include(label)
end

Then("the amount was explained as {string}") do |mode|
  expect(cca_result("explain_remittance_amount")["mode"]).to eq(mode)
end

Then("the explanation says {string}") do |text|
  expect(cca_result("explain_remittance_amount").to_json).to include(text)
end

Then("the explanation does not say {string}") do |text|
  expect(cca_result("explain_remittance_amount").to_json).not_to include(text)
end

Then("the commitment changed from {string} to {string} rupees since") do |then_rupees, now_rupees|
  changed = cca_result("explain_remittance_amount")["changed_since"]
  expect(changed).to include("committed_when_called" => cca_money(then_rupees), "committed_now" => cca_money(now_rupees))
end

Then("the explanation offers the folios {string}") do |folios|
  expect(cca_result("explain_remittance_amount")["candidates"].pluck("folio_id")).to eq(folios.split(", "))
end

Then("the reason there is no remittance is {string}") do |reason|
  expect(cca_result("why_no_remittance")["reason"]).to eq(reason)
end

Then("the reason says {string}") do |text|
  expect(cca_result("why_no_remittance").to_json).to include(text)
end

Then("the failed row {int} reads {string}") do |row, message|
  rows = cca_result("why_no_remittance")["failed_rows"]
  expect(rows).to include("row" => row, "message" => message)
end

Then("no investor matched, the closest being {string}") do |names|
  result = cca_result("why_no_remittance")
  expect(result["not_found"]).to be_present
  names.split(", ").each { |name| expect(result["closest_names"]).to include(name) }
end

Then("the units are withheld because {string}") do |reasons|
  expect(cca_result("why_no_units")["reasons"]).to eq(reasons.split("; "))
end

Then("{string} has {string} {string} units at {string} rupees") do |_folio, quantity, unit_type, price|
  unit = cca_result("why_no_units")["units"].first
  expect(unit).to include("unit_type" => unit_type, "price" => cca_money(price))
  expect(unit["quantity"].to_d).to eq(quantity.to_d)
end

# ── Preview (P) ────────────────────────────────────────────────────────────────

Then("the preview calls {int} investors for {string} rupees") do |count, rupees|
  result = cca_result("preview_capital_call")
  expect(result["investors_count"]).to eq(count)
  expect(result["called"]).to eq(cca_money(rupees))
end

Then("the preview caps {string} by {string} rupees") do |investor, rupees|
  capped = cca_result("preview_capital_call")["capped"].find { |row| row["investor"] == investor }
  expect(capped).to be_present
  expect(capped["cut"]).to eq(cca_money(rupees))
end

Then("the preview leaves out {string} whose share was {string} rupees") do |investor, rupees|
  expect(cca_result("preview_capital_call")["excluded"]).to include(include("investor" => investor, "share" => cca_money(rupees)))
end

Then("the preview is short {string} rupees for {string}") do |rupees, reason|
  expect(cca_result("preview_capital_call")["shortfall"]).to include(reason => cca_money(rupees))
end

Then("the preview is not short") do
  expect(cca_result("preview_capital_call")["shortfall"]).to be_nil
end

Then("the preview warns {string} naming {string}") do |message, names|
  warning = cca_result("preview_capital_call")["warnings"].find { |candidate| candidate["message"].include?(message) }
  expect(warning).to be_present
  names.split(", ").each { |name| expect(warning["investors"].pluck("investor")).to include(name) }
end

Then("the preview warns {string}") do |message|
  expect(cca_result("preview_capital_call")["warnings"].pluck("message").join("\n")).to include(message)
end

Then("the preview gives no amounts") do
  result = cca_result("preview_capital_call")
  expect(result).not_to have_key("called")
end

When("the counts of calls, remittances, documents and audits are noted") do
  @cca_counts = [CapitalCall.count, CapitalRemittance.count, Document.count, Audited::Audit.count]
end

Then("no call, remittance, document or audit was added") do
  expect([CapitalCall.count, CapitalRemittance.count, Document.count, Audited::Audit.count]).to eq(@cca_counts)
end

Then("previewing {string} percent takes at most {int} queries") do |pct, budget|
  used = cca_count_queries { CallReview::Preview.new(@user, @fund, percentage: pct, fund_closes: ["First Close"], call_date: CapitalCallAnswerSteps::CALL_DATE.iso8601).call }
  expect(used).to be <= budget
end
