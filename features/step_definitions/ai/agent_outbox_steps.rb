# frozen_string_literal: true

# Steps for the Agent Outbox features (openspec/changes/add-jarvis-outbox, lld.md > Test Plumbing). The shared setup of
# business-rules.md is built here with factories: Demo Capital, Call 4 (7 unpaid + 2 paid remittances), Call 5 (notices not sent),
# the KYCs and the users. No email leaves the machine (ActionMailer :test delivery), no model is called, WhatsApp is forced off in
# test by BaseNotifier. Passkeys use the webauthn gem's fake client.
module AgentOutboxWorld
  UNPAID = { "Anil Kulkarni" => 7_000_000, "Arora Holdings" => 6_200_000, "Bhavna Shah" => 2_800_000, "Bluepeak Capital" => 11_000_000,
             "Iyer Ventures" => 4_500_000, "Mehta & Sons" => 5_500_000, "Nair Family Trust" => 5_000_000 }.freeze
  PAID = { "Saffron Partners" => 3_000_000, "Kestrel Family Office" => 2_000_000 }.freeze
  # contacts per investor (Arora 2, Mehta 3, Bhavna 1 with WhatsApp, the rest 1-2) — 9 across the five sent in H212
  CONTACTS = { "Anil Kulkarni" => 1, "Arora Holdings" => 2, "Bhavna Shah" => 1, "Bluepeak Capital" => 2, "Iyer Ventures" => 1, "Mehta & Sons" => 3,
               "Nair Family Trust" => 1, "Saffron Partners" => 1, "Kestrel Family Office" => 1 }.freeze

  def outbox_firm(name = "Demo Capital")
    @outbox_firms ||= {}
    @outbox_firms[name] ||= Entity.find_by(name:) || FactoryBot.create(:entity, name:, entity_type: "Investment Fund").tap do |entity|
      entity.permissions.set(:enable_agent_outbox)
      entity.permissions.set(:enable_funds)
      entity.save!(validate: false)
      entity.create_entity_setting! unless entity.entity_setting
    end
  end

  # roles: company_admin sees everything; an employee needs an access right on the fund (perm: [:read] = read-only)
  def outbox_user(full_name, firm: "Demo Capital", roles: %w[company_admin employee], fund: nil, perm: nil)
    first, last = full_name.split(" ", 2)
    user = FactoryBot.create(:user, entity: outbox_firm(firm), first_name: first, last_name: last)
    roles.each { |role| user.add_role(role) }
    user.update_columns(enable_funds: true) if user.respond_to?(:enable_funds=)
    AccessRight.create!(entity: user.entity, owner: fund, user_id: user.id, notify: false, permissions: perm) if fund && perm
    (@outbox_users ||= {})[first] = user
  end

  def outbox_user_named(first) = User.find(@outbox_users.fetch(first).id)

  def outbox_fund(firm = "Demo Capital", name = "Demo Fund II")
    @outbox_funds ||= {}
    @outbox_funds[[firm, name]] ||= FactoryBot.create(:fund, entity: outbox_firm(firm), name:, currency: "INR").tap do |fund|
      fund.update_columns(unit_types: "Series A")
    end
  end

  def outbox_investor(name, firm = "Demo Capital")
    @outbox_investors ||= {}
    @outbox_investors[[firm, name]] ||= begin
      entity = outbox_firm(firm)
      investor = FactoryBot.create(:investor, entity:, investor_name: name,
                                              investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Entity"))
      outbox_contacts(investor, CONTACTS.fetch(name, 1))
      investor
    end
  end

  # Approved, email-enabled contacts who can see the fund (so Investor#notification_users reaches them)
  def outbox_contacts(investor, count)
    count.times do |i|
      user = FactoryBot.create(:user, entity: investor.investor_entity, first_name: investor.investor_name.split.first, last_name: "Contact#{i + 1}",
                                      email: "#{investor.investor_name.parameterize}-#{i + 1}@example.com")
      user.add_role(:investor)
      InvestorAccess.create!(entity: investor.entity, investor:, user:, email: user.email, first_name: user.first_name, last_name: user.last_name,
                             approved: true, email_enabled: true)
    end
  end

  def outbox_grant_investor(investor, fund)
    AccessRight.create!(entity: fund.entity, owner: fund, access_to_investor_id: investor.id, notify: false, metadata: nil)
  rescue ActiveRecord::RecordInvalid
    nil
  end

  def outbox_call(fund, name, due: Date.new(2026, 12, 6), notice_sent: true)
    call = FactoryBot.build(:capital_call, fund:, entity: fund.entity, name:, due_date: due, call_date: due - 3.weeks)
    call.save!(validate: false)
    call.update_columns(approved: true, send_call_notice_flag: true, manual_generation: false)
    call.instance_variable_set(:@notice_sent, notice_sent)
    call
  end

  def outbox_remittance(call, investor_name, rupees, paid: false, firm: "Demo Capital")
    investor = outbox_investor(investor_name, firm)
    outbox_grant_investor(investor, call.fund)
    commitment = FactoryBot.build(:capital_commitment, fund: call.fund, entity: call.entity, investor:, folio_id: "DC-#{investor_name.parameterize}")
    commitment.save!(validate: false)
    remittance = FactoryBot.build(:capital_remittance, capital_call: call, fund: call.fund, entity: call.entity, investor:, capital_commitment: commitment,
                                                       folio_id: commitment.folio_id)
    remittance.save!(validate: false)
    remittance.update_columns(call_amount_cents: rupees * 100, other_fee_cents: 0, collected_amount_cents: paid ? rupees * 100 : 0,
                              status: paid ? "Paid" : "Pending", notification_sent: call.instance_variable_get(:@notice_sent), verified: false)
    remittance
  end

  def outbox_kyc(name, status: "pending", verified: false, firm: "Demo Capital")
    investor = outbox_investor(name, firm)
    kyc = FactoryBot.build(:investor_kyc, entity: outbox_firm(firm), investor:, full_name: name)
    kyc.save!(validate: false)
    kyc.update_columns(verified:, submission_status: verified ? "verified" : status, completed_by_investor: status == "completed")
    kyc
  end

  def outbox_remittances = CapitalRemittance.where(capital_call_id: @call4.id).includes(:investor)

  def outbox_remittance_of(name) = CapitalRemittance.joins(:investor).find_by!(capital_call_id: @call4.id, investors: { investor_name: name })

  # The records the requester may see, as the Jarvis tool will hand them over: policy scope, never a wider set
  def outbox_scope(user, record_class, relation) = Pundit.policy_scope!(user, record_class).merge(relation)

  def outbox_draft(kind, records, user: @outbox_meera, note: nil, source: "jarvis")
    @outbox_before_count = AgentOutboxMessage.count
    ActionMailer::Base.deliveries.clear
    @draft_result = outbox_scan { AgentOutboxDraft.call(kind:, records:, user:, note:, source:) }
  end

  # Prosopite only wraps controller actions; service code is scanned here when PROSOPITE=1 (the N+1 check of each phase)
  def outbox_scan
    return yield if ENV["PROSOPITE"].blank?

    Prosopite.scan
    yield
  ensure
    Prosopite.finish if ENV["PROSOPITE"].present?
  end

  def outbox_messages(scope = AgentOutboxMessage) = scope.where(entity_id: outbox_firm.id)

  def outbox_message_of(name, status: nil)
    scope = AgentOutboxMessage.joins(:investor).where(investors: { investor_name: name })
    scope = scope.where(status:) if status
    scope.order(:id).last
  end

  # The sentence a refusal or skip gave, by investor name
  def outbox_skip_of(name) = @draft_result.skipped.find { |s| s[:name] == name }
end

World(AgentOutboxWorld)

Before("@outbox") do
  ActionMailer::Base.deliveries.clear
  allow(ErrorReport).to receive(:notify)
end

# ── Setup ──

Given("Demo Capital has the outbox on") do
  outbox_firm
end

Given("Demo Capital's Call 4 with {int} unpaid remittances") do |count|
  @outbox_meera ||= outbox_user("Meera Iyer")
  @fund2 = outbox_fund
  @call4 = outbox_call(@fund2, "Call 4")
  AgentOutboxWorld::UNPAID.first(count).each { |name, rupees| outbox_remittance(@call4, name, rupees) }
  @entity = outbox_firm
end

Given("Call 4 also has {int} paid remittances") do |count|
  AgentOutboxWorld::PAID.first(count).each { |name, rupees| outbox_remittance(@call4, name, rupees, paid: true) }
end

Given("Demo Capital's Call 5 with notices not sent") do
  @call5 = outbox_call(outbox_fund("Demo Capital", "Demo Fund III"), "Call 5", notice_sent: false)
  outbox_remittance(@call5, "Anil Kulkarni", 1_000_000)
end

Given("{string} is a company admin of {string}") do |full_name, firm|
  @outbox_meera = outbox_user(full_name, firm:)
  @entity = outbox_firm(firm)
end

Given("the outbox is off for {string}") do |firm|
  entity = outbox_firm(firm)
  entity.permissions.unset(:enable_agent_outbox)
  entity.save!(validate: false)
end

Given("Demo Capital has {int} unpaid remittances on a call") do |count|
  @outbox_meera ||= outbox_user("Meera Iyer")
  @fund2 = outbox_fund
  @call4 = outbox_call(@fund2, "Call 4")
  count.times { |i| outbox_remittance(@call4, "Investor #{i + 1}", 100_000 + i) }
end

Given("{int} outbox drafts were made today by Demo Capital") do |count|
  requester = @outbox_meera || outbox_user("Meera Iyer")
  investor = outbox_investor("Filler Investor")
  now = Time.current
  rows = Array.new(count) do |i|
    { entity_id: requester.entity_id, kind: "capital_call_reminder", record_type: "CapitalRemittance", record_id: 9_000_000 + i, investor_id: investor.id, batch_ref: "OB-FILL",
      status: "discarded", open_slot: nil, content_hash: "0" * 64, source: "jarvis", requested_by_id: requester.id, expires_at: now + 72.hours,
      quoted_figures: {}, recipient_user_ids: [], created_at: now, updated_at: now }
  end
  AgentOutboxMessage.insert_all(rows)
end

Given("the remittance of {string} {word} the call notice is pending approval") do |name, _|
  remittance = outbox_remittance_of(name)
  doc = FactoryBot.build(:document, entity: remittance.entity, owner: remittance, owner_tag: "Generated", name: "Notice", user: @outbox_meera)
  doc.save!(validate: false)
  doc.update_columns(approved: false)
end

Given("the capital call is not approved") { @call4.update_columns(approved: false) }

Given("the capital call is set to not send notices") { @call4.update_columns(send_call_notice_flag: false) }

Given("{string} has no capital call contacts") do |name|
  outbox_investor(name).investor_accesses.each { |a| a.update_columns(approved: false) }
end

Given("the commitment of {string} skips doc generation") do |name|
  commitment = outbox_remittance_of(name).capital_commitment
  commitment.update_columns(json_fields: commitment.json_fields.to_h.merge("skip_doc_gen" => "Yes"))
end

# A document with a fabricated size and no bytes in storage (the attachment-size features' own trick), attached to the remittance
Given("the notice of {string} is {int} MB") do |name, megabytes|
  remittance = outbox_remittance_of(name)
  doc = Document.new(entity: remittance.entity, name: "Notice", owner: remittance, folder: remittance.document_folder, user: @outbox_meera)
  doc.file_data = { "id" => "size-guard/notice.pdf", "storage" => "store",
                    "metadata" => { "filename" => "Notice.pdf", "size" => megabytes * 1024 * 1024, "mime_type" => "application/pdf" } }.to_json
  doc.save!(validate: false)
end

Given("Rohan Desai, Leela Menon and Farhan Ali have pending KYCs") do
  @kycs = ["Rohan Desai", "Leela Menon", "Farhan Ali"].map { |name| outbox_kyc(name) }
  @outbox_meera ||= outbox_user("Meera Iyer")
end

Given("Vikram Rao has a verified KYC") { @kycs << outbox_kyc("Vikram Rao", verified: true) }

Given("Leela Menon has already submitted her KYC") { outbox_kyc_named("Leela Menon").update_columns(submission_status: "completed", completed_by_investor: true) }

def outbox_kyc_named(name) = InvestorKyc.joins(:investor).find_by!(investors: { investor_name: name })

Given("the discarded draft of {string}") do |name|
  outbox_message_of(name).transition!("discarded", by: @outbox_meera)
end

# ── Actions ──

When("Meera drafts capital call reminders for Call 4") do
  outbox_draft("capital_call_reminder", outbox_scope(@outbox_meera, CapitalRemittance, CapitalRemittance.where(capital_call_id: @call4.id)))
end

When("Meera drafts capital call reminders for Call 4 with the note {string}") do |note|
  outbox_draft("capital_call_reminder", outbox_scope(@outbox_meera, CapitalRemittance, CapitalRemittance.where(capital_call_id: @call4.id)), note:)
end

When("Meera drafts capital call reminders for Call 5") do
  outbox_draft("capital_call_reminder", outbox_scope(@outbox_meera, CapitalRemittance, CapitalRemittance.where(capital_call_id: @call5.id)))
end

When("Meera drafts capital call reminders for {int} of Call 4's remittances") do |count|
  ids = outbox_remittances.limit(count).pluck(:id)
  outbox_draft("capital_call_reminder", outbox_scope(@outbox_meera, CapitalRemittance, CapitalRemittance.where(id: ids)))
end

When("Meera drafts KYC reminders for the pending KYCs") do
  outbox_draft("kyc_reminder", outbox_scope(@outbox_meera, InvestorKyc, InvestorKyc.where(id: @kycs.map(&:id))))
end

When("Meera drafts KYC reminders for Vikram Rao") do
  outbox_draft("kyc_reminder", outbox_scope(@outbox_meera, InvestorKyc, InvestorKyc.where(id: @kycs.last.id)))
end

When("Meera drafts a {string} message for Call 4") do |kind|
  outbox_draft(kind, outbox_scope(@outbox_meera, CapitalRemittance, CapitalRemittance.where(capital_call_id: @call4.id)))
end

When("the clock is set to {string}") do |time|
  travel_to(Time.zone.parse(time))
end

After { travel_back }

# ── Results ──

Then("{int} drafts are pending in one batch") do |count|
  rows = AgentOutboxMessage.where(status: "pending")
  expect(rows.count).to eq(count)
  expect(rows.distinct.pluck(:batch_ref).size).to eq(1)
end

Then("{int} outbox drafts exist") { |count| expect(AgentOutboxMessage.count).to eq(count) }

Then("the draft result says drafted {int} skipped {int}") do |drafted, skipped|
  expect([@draft_result.drafted.size, @draft_result.skipped.size]).to eq([drafted, skipped])
end

Then("the draft result refuses with {string}") do |message|
  expect(@draft_result.ok?).to be(false)
  expect(@draft_result.refusal).to eq(message)
  expect(AgentOutboxMessage.count).to eq(@outbox_before_count)
end

Then("{string} was skipped with {string}") do |name, sentence|
  skip = outbox_skip_of(name)
  expect(skip).to be_present, @draft_result.skipped.inspect
  expect(skip[:detail]).to include(sentence)
end

Then("{string} was not reported as skipped") { |name| expect(outbox_skip_of(name)).to be_nil }

Then("every draft is for an outstanding amount, a due date and recipients") do
  AgentOutboxMessage.find_each do |m|
    expect(m.quoted_figures["outstanding"].to_d).to be_positive
    expect(m.quoted_figures["due_date"]).to eq("2026-12-06")
    expect(m.recipient_user_ids).not_to be_empty
    expect(m.status).to eq("pending")
  end
end

Then("no email was sent") { expect(ActionMailer::Base.deliveries).to be_empty }

Then("the draft of {string} has the note {string} written by the {word}") do |name, note, author|
  message = outbox_message_of(name)
  expect(message.note).to eq(note)
  expect(message.note_author).to eq(author)
end

Then("the draft of {string} has an outstanding figure {string}") do |name, figure|
  expect(outbox_message_of(name).quoted_figures["outstanding"]).to eq(figure)
end

Then("the stored fingerprint of {string} equals the recomputed one") do |name|
  message = outbox_message_of(name)
  expect(message.content_hash).to eq(AgentOutboxFingerprint.for(message))
end

Then("the fingerprint of {string} is stable across two runs and changes with the note") do |name|
  message = outbox_message_of(name)
  first = AgentOutboxFingerprint.for(message)
  expect(AgentOutboxFingerprint.for(message)).to eq(first)
  message.note = "A different note"
  expect(AgentOutboxFingerprint.for(message)).not_to eq(first)
end

Then("there are {int} create audits for the drafts by {string}") do |count, full_name|
  audits = Audited::Audit.where(auditable_type: "AgentOutboxMessage", action: "create")
  expect(audits.count).to eq(count)
  expect(audits.map { |a| a.user&.full_name }.uniq).to eq([full_name])
end

Then("the batched answer for Call 4 equals the single-record answer for each remittance") do
  remittances = outbox_remittances.includes(:capital_call, :capital_commitment, :investor, :fund).to_a
  batched = AgentOutboxKinds.eligible("capital_call_reminder", remittances)
  remittances.each do |r|
    next if r.call_amount_cents - r.collected_amount_cents <= 0

    single = r.notification_blocked_reasons
    verdict = batched[r.id]
    if single.any?
      expect(verdict&.first).to eq("blocked"), "#{r.investor.investor_name}: expected blocked, got #{verdict.inspect}"
      expect(verdict.last).to eq(single.join(", "))
    else
      expect(verdict&.first).not_to eq("blocked")
    end
  end
end

Given("a fixture agent file that sends directly") do
  @fixture_path = Rails.root.join("app/packs/ai/x_agent_fixture.rb")
  File.write(@fixture_path, "class XAgentFixture\n  def run(remittance)\n    remittance.send_notification(reminder: true)\n  end\nend\n")
end

When("the direct-send cop is run over the AI folder") do
  require "open3"
  @cop_output, = Open3.capture2e("bundle", "exec", "rubocop", "--only", "IRM/AgentDirectInvestorSend", "app/packs/ai")
ensure
  FileUtils.rm_f(@fixture_path) if @fixture_path
end

Then("the cop reports the fixture and not AgentOutboxKinds") do
  expect(@cop_output).to include("x_agent_fixture.rb")
  expect(@cop_output).not_to include("agent_outbox_kinds.rb")
end

Given("Meera is an employee with {word} access to Demo Fund II only") do |level|
  user = @outbox_meera
  Role.find_by(name: "company_admin")&.then { user.remove_role(:company_admin) }
  perms = level == "read" ? [:read] : %i[read update]
  AccessRight.create!(entity: user.entity, owner: @fund2, user_id: user.id, notify: false, permissions: perms)
  @outbox_meera = User.find(user.id)
end

Given("the allowance of Demo Capital is {int} drafts a day") do |n|
  outbox_firm.entity_setting.update!(outbox_drafts_per_day: n)
end

Given("{int} outbox drafts were made yesterday by Demo Capital") do |count|
  step "#{count} outbox drafts were made today by Demo Capital"
  AgentOutboxMessage.update_all(created_at: Time.zone.parse("2026-12-17 12:00"))
end

Given("the note is {int} characters long") { |n| @long_note = "a" * n }

When("Meera drafts capital call reminders for Call 4 with that note") do
  outbox_draft("capital_call_reminder", outbox_scope(@outbox_meera, CapitalRemittance, CapitalRemittance.where(capital_call_id: @call4.id)), note: @long_note)
end

# ── Demo seed (task 1.8) ──

When("the outbox demo seed is run twice") do
  allow(JarvisDemoSeed).to receive(:refuse_unless_safe!)
  2.times do
    JarvisDemoSeed.call
    AgentOutboxDemoSeed.call
  end
end

Then("Demo Capital has one Call 4 and the outbox switched on") do
  firm = Entity.find_by!(name: "Demo Capital")
  expect(firm.permissions.enable_agent_outbox?).to be(true)
  expect(CapitalCall.joins(:fund).where(name: "Call 4", funds: { name: "Fund II", entity_id: firm.id }).count).to eq(1)
  expect(InvestorKyc.where(entity_id: firm.id, full_name: AgentOutboxDemoSeed::PENDING_KYCS).count).to eq(3)
end
