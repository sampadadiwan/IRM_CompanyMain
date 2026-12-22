# frozen_string_literal: true

# Steps for add-jarvis-wow phase 1 (noticing briefing events): the records the 15-minute sweep reads, the sweep itself, and what it
# wrote. Gemini and the panel are not involved. Helpers are prefixed `jbe_` so they never collide with the other Jarvis step files.
# Business rules: openspec/changes/add-jarvis-wow/business-rules.md § 1.

module JarvisBriefingEventSteps
  def jbe_subjects = (@jbe_subjects ||= {})

  def jbe_entity(firm) = jarvis_firm(firm)

  def jbe_rule(firm)
    JarvisHouseRule.find_by(entity_id: jbe_entity(firm).id) || JarvisHouseRule.create!(entity: jbe_entity(firm))
  end

  def jbe_call(fund, name, due, outstanding_rupees, collected_rupees = 0)
    call = FactoryBot.build(:capital_call, fund:, entity: fund.entity, name:)
    call.save!(validate: false)
    call.update_columns(due_date: Date.strptime(due, "%d/%m/%Y"), call_amount_cents: (outstanding_rupees * 100) + (collected_rupees * 100),
                        collected_amount_cents: collected_rupees * 100, approved: true) # only an approved call can be overdue
    jbe_subjects[name] = ["CapitalCall", call.id]
    call
  end

  def jbe_payment(call, investor, rupees, paid_on, entered_at)
    remittance = jarvis_remittance(call.fund, call, investor, rupees)
    payment = CapitalRemittancePayment.new(fund: call.fund, capital_remittance: remittance, entity: call.entity, amount_cents: rupees * 100,
                                           payment_date: Date.strptime(paid_on, "%d/%m/%Y"))
    payment.save!(validate: false)
    payment.update_columns(created_at: jarvis_time(entered_at), updated_at: jarvis_time(entered_at))
    jbe_subjects["payment of #{investor} on #{paid_on}"] = ["CapitalRemittancePayment", payment.id]
    payment
  end

  def jbe_folder(firm)
    Folder.where(entity_id: firm.id).first || FactoryBot.build(:folder, entity: firm, name: "Docs #{SecureRandom.hex(3)}").tap { |f| f.save!(validate: false) }
  end

  # One document on the record, entered at the time; extra attributes mark it generated, a template and so on
  def jbe_document(owner, entered_at, **attrs)
    firm = owner.entity
    doc = FactoryBot.build(:document, entity: firm, folder: jbe_folder(firm), user: User.find_by(entity_id: firm.id) || FactoryBot.create(:user, entity: firm), owner:,
                                      name: "Doc #{SecureRandom.hex(3)}")
    doc.save!(validate: false)
    doc.update_columns(created_at: jarvis_time(entered_at), updated_at: jarvis_time(entered_at), **attrs)
    doc
  end

  def jbe_events(firm, kind = nil)
    scope = JarvisBriefingEvent.where(entity_id: jbe_entity(firm).id)
    kind ? scope.where(kind:) : scope
  end

  # Statements the code chose to make; schema reflection and transaction bookkeeping are not counted
  def jbe_count_queries
    count = 0
    sub = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
      next if %w[SCHEMA TRANSACTION].include?(payload[:name]) || payload[:cached] || payload[:sql].to_s.match?(/\A\s*(BEGIN|COMMIT|SAVEPOINT|RELEASE)/i)

      count += 1
    end
    yield
    count
  ensure
    ActiveSupport::Notifications.unsubscribe(sub)
  end
end

World(JarvisBriefingEventSteps)

# ── Setup ──

Given("{string} has Jarvis on") do |firm|
  jarvis_enable!(firm)
end

Given("{string} has no Jarvis") do |firm|
  jarvis_firm(firm)
end

Given("{string} switches on the briefings {string}") do |firm, kinds|
  jbe_rule(firm).update!(briefing_kinds: kinds.split(",").map(&:strip))
end

Given("the large payment line of {string} is {int}") do |firm, rupees|
  jbe_rule(firm).update!(briefing_large_amount: rupees)
end

Given("the briefing sweep of {string} last ran at {string}") do |firm, time|
  jbe_rule(firm).update_columns(briefing_swept_at: jarvis_time(time))
end

Given("{string} has {string} due {string} with {int} outstanding") do |firm, name, due, rupees|
  @fund2 = jarvis_fund("Fund II", firm)
  jbe_call(@fund2, name, due, rupees)
end

Given("{string} has {string} due {string}, fully collected") do |firm, name, due|
  @fund2 = jarvis_fund("Fund II", firm)
  jbe_call(@fund2, name, due, 0, 1_000_000)
end

Given("{string} has {string} on {string} due {string} with {int} outstanding") do |firm, name, fund, due, rupees|
  jbe_call(jarvis_fund(fund, firm), name, due, rupees)
end

Given("{string} has a KYC for {string} that expires on {string}") do |firm, name, expiry|
  entity = jbe_entity(firm)
  investor = jarvis_named_investor(name, firm)
  kyc = FactoryBot.build(:investor_kyc, entity:, investor:, full_name: name)
  kyc.save!(validate: false)
  kyc.update_columns(expiry_date: Date.strptime(expiry, "%d/%m/%Y"))
  jbe_subjects["#{name} KYC"] = ["InvestorKyc", kyc.id]
end

Given("{string} paid {int} on {string} dated {string}, entered at {string}") do |investor, rupees, call_name, paid_on, entered_at|
  call = CapitalCall.find(jbe_subjects.fetch(call_name).last)
  jbe_payment(call, investor, rupees, paid_on, entered_at)
end

Given("{int} payments of {int} on {string}, entered one second apart from {string}") do |count, rupees, call_name, entered_at|
  call = CapitalCall.find(jbe_subjects.fetch(call_name).last)
  remittance = jarvis_remittance(call.fund, call, "Import Investor", rupees)
  start = jarvis_time(entered_at)
  rows = Array.new(count) do |i|
    at = start + i.seconds
    { fund_id: call.fund_id, capital_remittance_id: remittance.id, entity_id: call.entity_id, amount_cents: rupees * 100,
      payment_date: start.to_date, created_at: at, updated_at: at }
  end
  CapitalRemittancePayment.insert_all(rows)
end

Given("{int} documents were added to {string} of {string} between {string} and {string}") do |count, fund_name, firm, from, to|
  fund = jarvis_fund(fund_name, firm)
  jbe_subjects[fund_name] = ["Fund", fund.id]
  start = jarvis_time(from)
  span = jarvis_time(to) - start
  count.times { |i| jbe_document(fund, (start + (span * i / [count - 1, 1].max)).strftime("%d/%m/%Y %H:%M")) }
end

# E405 — a template, files generated from it, and files CapHive tagged as its own
Given("{int} notices were generated from a template on {string} of {string}, a template was added to {string} and a data download was tagged Generated") do |count, call_name, firm, fund_name|
  call = CapitalCall.find(jbe_subjects.fetch(call_name).last)
  fund = jarvis_fund(fund_name, firm)
  template = jbe_document(fund, "18/12/2026 09:00", template: true)
  count.times { jbe_document(call, "18/12/2026 09:30", from_template_id: template.id, owner_tag: "Generated") }
  jbe_document(call, "18/12/2026 09:35", owner_tag: "Generated")
  jbe_document(fund, "18/12/2026 09:36", owner_tag: "AML")
end

Given("a briefing event of {string} that occurred {string}") do |firm, time|
  entity = jbe_entity(firm)
  JarvisBriefingEvent.create!(entity:, kind: "call_overdue", subject_type: "CapitalCall", subject_id: rand(1..9999), occurred_at: jarvis_time(time),
                              dedupe_key: "call_overdue:#{SecureRandom.hex(4)}")
end

Given("the briefing sweep of {string} fails") do |firm|
  entity = jbe_entity(firm)
  @notified = []
  allow(ExceptionNotifier).to receive(:notify_exception) { |error, **opts| @notified << [error.message, opts[:data]] }
  allow(JarvisBriefingSweep).to receive(:call).and_wrap_original do |original, target, **opts|
    raise "boom at #{target.name}" if target.id == entity.id

    original.call(target, **opts)
  end
end

Given("sweep warnings are being collected") do
  @warnings = []
  allow(Rails.logger).to receive(:warn) { |message = nil, &block| @warnings << (message || block&.call).to_s }
end

# ── Actions ──

When("the briefing sweep of {string} runs at {string}") do |firm, time|
  travel_to(jarvis_time(time))
  @sweep = JarvisBriefingSweep.call(jbe_entity(firm))
end

When("the briefing sweep of {string} runs at {string} counting queries") do |firm, time|
  travel_to(jarvis_time(time))
  entity = jbe_entity(firm)
  @query_count = jbe_count_queries { @sweep = JarvisBriefingSweep.call(entity) }
end

When("the briefing sweep job runs at {string}") do |time|
  travel_to(jarvis_time(time))
  JarvisBriefingSweepJob.perform_now
end

When("the nightly Jarvis retention job runs at {string}") do |time|
  travel_to(jarvis_time(time))
  JarvisRetentionJob.perform_now
end

# ── Outcomes ──

Then("the sweep inserted {int}") do |count|
  expect(@sweep[:inserted]).to eq(count)
end

Then("the sweep was capped") do
  expect(@sweep[:capped]).to be(true)
end

Then("{string} has {int} briefing events") do |firm, count|
  expect(jbe_events(firm).count).to eq(count)
end

Then("{string} has {int} {string} briefing events") do |firm, count, kind|
  expect(jbe_events(firm, kind).count).to eq(count)
end

Then("{string} has a {string} briefing event for {string} that occurred {string}") do |firm, kind, subject, time|
  type, id = jbe_subjects.fetch(subject)
  event = jbe_events(firm, kind).find_by(subject_type: type, subject_id: id)
  expect(event).to be_present
  expect(event.occurred_at).to eq(jarvis_time(time))
end

Then("{string} has no {string} briefing event for {string}") do |firm, kind, subject|
  type, id = jbe_subjects.fetch(subject)
  expect(jbe_events(firm, kind).exists?(subject_type: type, subject_id: id)).to be(false)
end

Then("the briefing events of {string} hold references only") do |firm|
  columns = JarvisBriefingEvent.column_names - %w[id entity_id kind subject_type subject_id fund_id occurred_at dedupe_key created_at updated_at]
  expect(columns).to eq([])
  jbe_events(firm).pluck(:dedupe_key).each { |key| expect(key).to match(/\A[a-z_]+:[\w:-]+\z/) }
end

Then("the sweep used at most {int} queries") do |limit|
  expect(@query_count).to be <= limit
end

Then("a warning names {string} and {int} events") do |firm, count|
  id = jbe_entity(firm).id
  expect(@warnings.grep(/entity #{id} has #{count} new events/)).not_to be_empty
end

Then("the briefing sweep of {string} would next read from {string}") do |firm, time|
  expect(jbe_rule(firm).reload.briefing_swept_at).to eq(jarvis_time(time))
end

Then("the briefing sweep of {string} moved its cursor") do |firm|
  expect(jbe_rule(firm).reload.briefing_swept_at).to be_present
end

Then("the briefing sweep of {string} has not moved its cursor") do |firm|
  expect(jbe_rule(firm).reload.briefing_swept_at).to eq(@cursor_before)
end

Given("the cursor of {string} is remembered") do |firm|
  @cursor_before = jbe_rule(firm).reload.briefing_swept_at
end

Then("the failure of {string} was reported once with its firm id") do |firm|
  expect(@notified.size).to eq(1)
  expect(@notified.first.last).to include(entity_id: jbe_entity(firm).id)
end

Given("the rules history of {string} is remembered") do |firm|
  @history_before = jbe_rule(firm).audits.count
end

# The cursor is bookkeeping: it adds no entry to the firm's house-rules history
Then("the rules history of {string} is unchanged") do |firm|
  expect(jbe_rule(firm).audits.count).to eq(@history_before)
end

Then("the demo firm has one Fund IX, one expired KYC for {string} and the briefings {string} on") do |name, kinds|
  firm = Entity.find_by!(name: JarvisDemoSeed::FIRM)
  expect(Fund.where(entity_id: firm.id, name: "Fund IX").count).to eq(1)
  expect(InvestorKyc.where(entity_id: firm.id, full_name: name, expiry_date: Date.new(2026, 12, 17)).count).to eq(1)
  expect(JarvisHouseRule.find_by!(entity_id: firm.id).briefing_kinds).to match_array(kinds.split(",").map(&:strip))
end
