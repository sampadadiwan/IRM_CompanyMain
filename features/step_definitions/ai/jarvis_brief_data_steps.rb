# frozen_string_literal: true

# Steps for the data half of Jarvis "Brief me" (JarvisBrief.for). Records are written straight to the database and the hash is asserted
# on; the card, Gemini and the panel are not involved. Helpers are prefixed `jb_` so they never collide with the other Jarvis step files.
# Reuses jbe_call / jbe_payment (jarvis_briefing_events_steps.rb) and jarvis_remittance (jarvis_steps.rb).

module JarvisBriefDataSteps
  def jb_call(name) = CapitalCall.find(jbe_subjects.fetch(name).last)

  def jb_brief(window = "week") = (@jb_brief = JarvisBrief.for(jarvis_user_named("Meera").reload, window:))

  def jb_flags(kind = nil) = @jb_brief["flags"].select { |flag| kind.nil? || flag["kind"] == kind }

  # Everything the brief says in words, so isolation can be asserted on one string
  def jb_text = @jb_brief.to_json
end

World(JarvisBriefDataSteps)

Given("{string} on {string} has an unpaid investor {string} owing {int}") do |call_name, _fund, investor, rupees|
  call = jb_call(call_name)
  @jb_remittances ||= {}
  @jb_remittances[investor] = jarvis_remittance(call.fund, call, investor, rupees)
end

Given("{string} has an expired KYC dated {string}") do |investor, expiry|
  remittance = @jb_remittances.fetch(investor)
  kyc = FactoryBot.build(:investor_kyc, entity: remittance.entity, investor: remittance.investor, full_name: investor)
  kyc.save!(validate: false)
  kyc.update_columns(expiry_date: Date.strptime(expiry, "%d/%m/%Y"))
end

Given("{string} on {string} is fully collected by a payment entered at {string}") do |call_name, _fund, entered_at|
  call = jb_call(call_name)
  call.update_columns(collected_amount_cents: call.call_amount_cents)
  jbe_payment(call, "Anil Kulkarni", 1_000_000, "18/12/2026", entered_at)
end

Given("a compliance duty {string} on {string} of {string} due {string}") do |key, fund_name, firm, due|
  fund = jarvis_fund(fund_name, firm)
  fund.entity.permissions.set(:enable_compliance)
  fund.entity.save!(validate: false)
  pack = CompliancePack.create!(entity_id: fund.entity_id, name: "Pack #{SecureRandom.hex(2)}", regime: "Fund agreement", locked: false)
  fund_pack = FundCompliancePack.new(entity_id: fund.entity_id, fund:, compliance_pack: pack, classification: "AIF", attached_on: Date.new(2026, 4, 1))
  fund_pack.save!(validate: false)
  ComplianceDuty.new(entity_id: fund.entity_id, fund_compliance_pack: fund_pack, duty_key: key, due_on: Date.strptime(due, "%d/%m/%Y")).save!(validate: false)
end

Given("the outbox is on for {string}") do |firm|
  entity = jarvis_firm(firm)
  entity.permissions.set(:enable_agent_outbox)
  entity.save!(validate: false)
end

Given("Meera cannot open {string}") do |fund_name|
  meera = jarvis_user_named("Meera")
  meera.remove_role(:company_admin)
  AccessRight.create!(entity: meera.entity, owner: jarvis_fund("Fund Open"), user_id: meera.id, notify: false, permissions: [:read])
  expect(Fund.find_by(name: fund_name)).to be_present
end

When("Meera's brief is built for the {string} window") { |window| jb_brief(window) }

When("Meera's brief is built") { jb_brief }

Then("the brief has a {string} {string} flag mentioning {string}") do |severity, kind, text|
  match = jb_flags(kind).find { |flag| flag["severity"] == severity && flag["text"].include?(text) }
  expect(match).to be_present, "flags: #{jb_flags.pluck('severity', 'kind', 'text').inspect}"
end

Then("the brief has no flag mentioning {string}") { |text| expect(jb_flags.pluck("text").join(" ")).not_to include(text) }

Then("the brief verdict mentions {string}") { |text| expect(@jb_brief.dig("layout", "verdict", "text")).to include(text) }

Then("the brief has a {string} table with a row mentioning {string}") do |title, text|
  table = @jb_brief.dig("layout", "tables").find { |t| t["title"].start_with?(title) }
  expect(table).to be_present, "tables: #{@jb_brief.dig('layout', 'tables')&.pluck('title').inspect}"
  expect(table["rows"].flat_map { |row| row["cells"] }.join(" ")).to include(text)
end

Then("the brief has no {string} table") do |title|
  titles = Array(@jb_brief.dig("layout", "tables")).pluck("title")
  expect(titles.grep(/\A#{Regexp.escape(title)}/)).to be_empty
end

Then("the brief has a {string} tile") { |label| expect(@jb_brief.dig("layout", "tiles").pluck("label")).to include(label) }

Then("the brief has no {string} tile") { |label| expect(Array(@jb_brief.dig("layout", "tiles")).pluck("label")).not_to include(label) }

Then("the brief never mentions {string}") { |text| expect(jb_text).not_to include(text) }

Then("the brief is empty") do
  expect(@jb_brief["empty"]).to be(true)
  expect(@jb_brief["flags"]).to be_empty
end

Then("the brief is not empty") { expect(@jb_brief["empty"]).to be(false) }

Then("the brief says the window is {string} and reads {string}") do |window, words|
  expect(@jb_brief["window"]).to eq(window)
  expect(@jb_brief["window_words"]).to start_with(words)
end

Then("the brief offers the question {string}") { |question| expect(@jb_brief["ask_next"]).to include(question) }

Then("the brief does not offer the question {string}") { |question| expect(@jb_brief["ask_next"]).not_to include(question) }

Then("the brief flag mentioning {string} is marked new") { |text| expect(jb_flags.find { |f| f["text"].include?(text) }["new"]).to be(true) }

Then("the brief flag mentioning {string} is not marked new") { |text| expect(jb_flags.find { |f| f["text"].include?(text) }["new"]).to be_nil }

Then("the brief keys are the contract's") do
  expect(@jb_brief.keys).to include("since", "through", "firm", "window", "window_words", "layout", "flags", "ask_next", "spoken", "empty")
  expect(@jb_brief["ask_next"].size).to be <= 5
  expect(@jb_brief["layout"]["tiles"].size).to be <= 6
end
