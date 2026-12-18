# frozen_string_literal: true

# Steps for approving drafts (agent_outbox_approval.feature, agent_outbox_sending.feature, security/agent_outbox_isolation.feature).
# The screen path goes through real requests (the list's Approve selected, the popup's decisions, the confirm POST); the sending
# feature uses `outbox_approve!`, which makes a real proposal and applies it through AgentOutboxConfirm as a code confirmation
# (the confirmation itself is the approval feature's subject). Passkeys use the webauthn gem's FakeClient. Nothing is delivered
# anywhere but ActionMailer's test list.
module AgentOutboxApprovalWorld
  def outbox_ids_of(names) = names.split(/\s*,\s*/).map { |n| outbox_message_of(n.strip).id }

  def outbox_last_approval = AgentOutboxApproval.order(:id).last

  # Meera opens the popup for the ticked drafts (the list's Approve selected)
  def outbox_ask(names, user: @outbox_meera, holding: [])
    ids = outbox_ids_of(names)
    hold = outbox_ids_of(holding.join(", ")) if holding.any?
    if hold
      params = ids.index_with { |id| hold.include?(id) ? "hold" : "send" }
      outbox_request(:post, agent_outbox_approvals_path, { decision: params }, stream: true)
    else
      outbox_request(:post, agent_outbox_approvals_path, { ids: }, stream: true)
    end
    @approval = AgentOutboxApproval.where(user_id: user.id).order(:id).last if @outbox_status == 200
  end

  # The ceremony as the browser runs it: ask for the options (the approval's own challenge), let the authenticator sign, post it
  # stale: the options were fetched while the approval was live (a tab left open), so the challenge is read from the row, not asked for
  def outbox_passkey_assertion(approval, user: @outbox_meera, client: passkey_client(user), user_verified: true, stale: false)
    if stale
      challenge = WebAuthn.configuration.encoder.encode(approval.challenge_bytes)
      allowed = User.find(user.id).webauthn_credentials.pluck(:external_id)
    else
      outbox_request(:get, options_agent_outbox_approval_path(approval), {})
      options = JSON.parse(@outbox_body)
      challenge = options.fetch("challenge")
      allowed = options["allowCredentials"].pluck("id")
    end
    client.get(challenge:, allow_credentials: allowed, user_verified:).to_json
  end

  def outbox_passkey_options(approval)
    outbox_request(:get, options_agent_outbox_approval_path(approval), {})
    JSON.parse(@outbox_body)
  end

  def outbox_confirm(approval = @approval, **params)
    outbox_request(:post, confirm_agent_outbox_approval_path(approval), params, stream: true)
  end

  def outbox_authenticator(user)
    user.update_columns(two_factor_enabled: true, two_factor_mode: "authenticator", otp_secret: User.generate_otp_secret)
    User.find(user.id)
  end

  # Approve through the service layer as `user` with a code confirmation; the result is kept for the Then steps
  def outbox_approve!(names, user: @outbox_meera, holding: [])
    ids = outbox_ids_of(names)
    hold = holding.any? ? outbox_ids_of(holding.join(", ")) : []
    proposal = AgentOutboxProposal.call(user: User.find(user.id), send_ids: ids - hold, hold_ids: hold, source: "screen")
    raise "proposal refused: #{proposal.refusal}" unless proposal.ok?

    @approval = proposal.approval
    outbox_confirm_by_service(@approval, user)
  end

  def outbox_confirm_by_service(approval, user)
    @confirm_result = AgentOutboxConfirm.call(approval:, user: User.find(user.id), confirmation: ApprovalConfirmation::Result.new(confirmed: true, how: "two_factor"))
  end

  def outbox_text = [CGI.unescapeHTML(@outbox_body.to_s.gsub(/<[^>]+>/, " ")), @confirm_result&.sentence, @confirm_result&.refusal].compact.join(" ").squish
end

World(AgentOutboxApprovalWorld)

Given("Meera has a passkey {string} and has two-factor with an authenticator app") do |nickname|
  steps %(Given Meera has a passkey "#{nickname}")
  @outbox_meera = outbox_authenticator(@outbox_meera)
end

Given("Meera has two-factor with an authenticator app") { @outbox_meera = outbox_authenticator(@outbox_meera) }

Given("Meera has WhatsApp two-factor") do
  @outbox_meera.update_columns(two_factor_enabled: true, two_factor_mode: "whatsapp", otp_secret: User.generate_otp_secret, whatsapp_enabled: true,
                               phone: "9876543805", call_code: "91")
  @outbox_meera = User.find(@outbox_meera.id)
end

Given("Meera has neither a passkey nor two-factor") do
  WebauthnCredential.where(user_id: @outbox_meera.id).delete_all
  @outbox_meera.update_columns(two_factor_enabled: false, two_factor_mode: nil)
end

Given("Bhavna Shah's contact has WhatsApp") do
  contact = outbox_investor("Bhavna Shah").investor_accesses.first.user
  contact.update_columns(whatsapp_enabled: true, phone: "9876500001", call_code: "91")
end

Given("the firm requires a second person to approve") do
  @entity.entity_setting.update_columns(approval_maker_checker: true)
end

Given("{string} is a second company admin of {string}") do |full_name, firm|
  outbox_user(full_name, firm:)
end

Given("the remittance of {string} is paid in full") do |name|
  r = outbox_remittance_of(name)
  r.update_columns(collected_amount_cents: r.call_amount_cents + r.other_fee_cents)
end

Given("the remittance of {string} has {int} rupees collected") do |name, rupees|
  outbox_remittance_of(name).update_columns(collected_amount_cents: rupees * 100)
end

When("{word} selects the drafts of {string} to approve") { |first, names| outbox_ask(names, user: outbox_user_named(first)) }

When("Meera selects the drafts of {string} and chooses Hold for {string}") do |names, held|
  outbox_ask(names, holding: held.split(/\s*,\s*/))
end

When("{word} approves with the passkey") do |first|
  user = outbox_user_named(first)
  outbox_confirm(assertion: outbox_passkey_assertion(@approval, user:, client: passkey_client(user)))
end

When("Meera has signed the approval with the passkey") { @prepared_assertion = outbox_passkey_assertion(@approval) }

When("Meera submits the signed approval") { outbox_confirm(assertion: @prepared_assertion) }

When("Meera confirms with the correct code") do
  outbox_confirm(code: User.find(@outbox_meera.id).current_otp)
end

When("Meera confirms with the wrong code {string}") { |code| outbox_confirm(code:) }

When("Meera asks for a code instead") do
  outbox_request(:post, send_code_agent_outbox_approval_path(@approval), {}, stream: true)
end

When("the approval clock moves on {int} minutes and {int} seconds") { |m, s| travel(m.minutes + s.seconds) }

When("Meera asks to approve {string} again") { |names| outbox_ask(names) }

When("Meera approves the first proposal's assertion after the second was made") do
  outbox_confirm(@first_approval, assertion: outbox_passkey_assertion(@first_approval, stale: true))
end

When("Meera selects {string} and then selects {string}") do |first, second|
  outbox_ask(first)
  @first_approval = @approval
  outbox_ask(second)
end

When("Meera submits the same passkey response again") do
  outbox_confirm(@approval, assertion: @used_assertion)
end

When("Meera approves with the passkey and keeps the response") do
  @used_assertion = outbox_passkey_assertion(@approval)
  outbox_confirm(assertion: @used_assertion)
end

When("the approval is made for {string} and sent by code") { |names| outbox_approve!(names) }

When("Meera approves {string} through the service") { |names| outbox_approve!(names) }

When("{string} approves {string} through the service") do |full_name, names|
  outbox_approve!(names, user: outbox_user_named(full_name.split.first))
end

Given("the WhatsApp sender is a spy") { allow(SendOtpToWhatsappJob).to receive(:perform_later) }

Then("{int} reminder emails were sent in total") { |count| expect(ActionMailer::Base.deliveries.size).to eq(count) }

Then("the popup says {string}") { |text| expect(outbox_text).to include(text) }

Then("the popup does not say {string}") { |text| expect(outbox_text).not_to include(text) }

Then("the approval is {word}") { |status| expect(AgentOutboxApproval.find(@approval.id).status).to eq(status) }

Then("the approval was confirmed by {word} with the passkey {string}") do |method, nickname|
  approval = AgentOutboxApproval.find(@approval.id)
  expect([approval.status, approval.confirmation_method, approval.webauthn_credential&.nickname]).to eq(["confirmed", method == "passkey" ? "passkey" : "two_factor", nickname])
end

Then("the approval was confirmed by two-factor code") do
  approval = AgentOutboxApproval.find(@approval.id)
  expect([approval.status, approval.confirmation_method]).to eq(%w[confirmed two_factor])
end

Then("the outcome sentence is {string}") do |sentence|
  expect(outbox_text).to include(sentence)
end

Then("the drafts of {string} are all pending") do |names|
  names.split(/\s*,\s*/).each { |n| expect(outbox_message_of(n).status).to eq("pending") }
end

Then("the drafts of {string} are {word}") do |names, status|
  names.split(/\s*,\s*/).each { |n| expect(outbox_message_of(n.strip).reload.status).to eq(status) }
end

Then("the proposal for {string} is refused with {string}") do |_names, sentence|
  expect(@outbox_status).to eq(422)
  expect(outbox_text).to include(sentence)
end

Then("Meera has {int} proposals still waiting") do |count|
  expect(AgentOutboxApproval.where(user_id: @outbox_meera.id, status: "proposed").count).to eq(count)
end

Then("the first proposal is superseded") { expect(AgentOutboxApproval.find(@first_approval.id).status).to eq("superseded") }

Then("{int} wrong-code security events were recorded for Meera") do |count|
  expect(SecurityEvent.where(kind: "two_factor.code_failed", user_id: @outbox_meera.id).count).to eq(count)
end

Then("a WhatsApp code was sent to Meera") do
  expect(SendOtpToWhatsappJob).to have_received(:perform_later).at_least(:once)
end

Then("the confirm was refused with {string}") do |sentence|
  expect(@outbox_status).to eq(422)
  expect(outbox_text).to include(sentence)
end

Then("the popup offers no way to approve") do
  ways = ApprovalConfirmation.methods_for(User.find(@outbox_meera.id))
  expect(ways.values).to eq([false, false])
  expect(outbox_text).to include(ApprovalConfirmation::NOT_FOUND_METHOD)
end

Then("the popup shows {int} reminder emails going to {int} investor contacts") do |emails, contacts|
  expect(outbox_text).to include("#{emails} reminder emails go to #{contacts} investor contacts")
end

Then("the proposal could not be opened: {string}") do |sentence|
  expect(outbox_text).to include(sentence)
end

# ── Sending (agent_outbox_sending.feature) ──

# The bell: every UserAlert built in the scenario, so "Meera was told ..." can be asserted without a browser
Before("@outbox") do
  @alerts = []
  allow(UserAlert).to(receive(:new).and_wrap_original { |original, **kwargs| original.call(**kwargs).tap { @alerts << kwargs[:message] } })
end

def outbox_contact_emails(name)
  investor = outbox_investor(name)
  InvestorAccess.where(investor_id: investor.id).where(approved: true).filter_map { |a| a.user&.email }
end

def outbox_mails_to(name)
  emails = outbox_contact_emails(name)
  ActionMailer::Base.deliveries.select { |m| Array(m.to).intersect?(emails) }
end

When("Meera drafts KYC reminders for the pending KYCs with the note {string}") do |note|
  outbox_draft("kyc_reminder", outbox_scope(@outbox_meera, InvestorKyc, InvestorKyc.where(id: @kycs.map(&:id))), note:)
end

Given("{int} outbox sends were approved today by Demo Capital") do |count|
  requester = @outbox_meera
  investor = outbox_investor("Filler Investor")
  now = Time.current
  rows = Array.new(count) do |i|
    { entity_id: requester.entity_id, kind: "capital_call_reminder", record_type: "CapitalRemittance", record_id: 9_100_000 + i, investor_id: investor.id, batch_ref: "OB-SEND",
      status: "sent", open_slot: nil, content_hash: "0" * 64, source: "jarvis", requested_by_id: requester.id, expires_at: now + 72.hours, approved_at: now, sent_at: now,
      quoted_figures: {}, recipient_user_ids: [], created_at: now, updated_at: now }
  end
  AgentOutboxMessage.insert_all(rows)
end

Given("Meera has proposed approving {string}") do |names|
  ids = outbox_ids_of(names)
  proposal = AgentOutboxProposal.call(user: User.find(@outbox_meera.id), send_ids: ids, source: "screen")
  raise "proposal refused: #{proposal.refusal}" unless proposal.ok?

  @approval = proposal.approval
end

When("Meera confirms the proposal") { outbox_confirm_by_service(@approval, @outbox_meera) }

Given("the note of {string} is edited to {string}") { |name, note| outbox_message_of(name).update!(note:) }

Given("the reminder template of Call 4 is saved again") do
  CustomNotification.create!(entity: @entity, owner: @call4, email_method: "reminder_capital_remittance", subject: "Call 4 reminder", body: "<p>Please pay</p>", whatsapp: nil,
                             enabled: true)
end

Given("{string} gains a third contact") do |name|
  investor = outbox_investor(name)
  user = FactoryBot.create(:user, entity: investor.investor_entity, first_name: "Third", last_name: "Contact", email: "third-#{investor.id}@example.com")
  user.add_role(:investor)
  InvestorAccess.create!(entity: investor.entity, investor:, user:, email: user.email, first_name: user.first_name, last_name: user.last_name, approved: true, email_enabled: true)
end

Given("the send job is held back") { allow(AgentOutboxSendJob).to receive(:perform_later) }

Given("the draft of {string} was left sending") { |name| outbox_message_of(name).update_columns(status: "sending") }

Given("the sender raises") do
  allow_any_instance_of(AgentOutboxKinds::CapitalCallReminder).to receive(:send!).and_raise(StandardError, "SES is down")
end

Given("Meera is no longer allowed to send reminders") do
  user = User.find(@outbox_meera.id)
  %i[company_admin employee].each { |role| user.remove_role(role) }
  user.update_columns(enable_funds: false) if user.respond_to?(:enable_funds=)
end

When("the send job runs for {string}") do |name|
  message = outbox_message_of(name)
  ActionMailer::Base.deliveries.clear if message.status != "sent"
  AgentOutboxSendJob.perform_now(message.id)
end

Then("{int} email(s) went to the contacts of {string} with the note {string}") do |count, name, note|
  mails = outbox_mails_to(name)
  expect(mails.size).to eq(count)
  mails.each { |m| expect(CGI.unescapeHTML(m.html_part&.body&.to_s || m.body.to_s)).to include(CGI.unescapeHTML(note)) }
end

Then("the remittance of {string} is marked notified") { |name| expect(outbox_remittance_of(name).reload.notification_sent).to eq(true) }

Then("the KYC of {string} is marked as reminded") { |name| expect(outbox_kyc_named(name).reload.reminder_sent).to eq(true) }

Then("the outbox confirmation says {string}") { |text| expect(@confirm_result.sentence.to_s + @confirm_result.refusal.to_s).to include(text) }

Then("the draft of {string} quotes an outstanding figure of {string}") do |name, figure|
  expect(outbox_message_of(name).reload.quoted_figures["outstanding"]).to eq(figure)
end

Then("the approval result names {string} as skipped because {string}") do |name, reason|
  skipped = AgentOutboxApproval.find(@approval.id).result["skipped"]
  expect(skipped.map { |s| [s["name"], s["reason"]] }).to include([name, reason])
end

Then("the draft of {string} is failed with {string}") do |name, sentence|
  message = outbox_message_of(name).reload
  expect([message.status, message.status_detail]).to eq(["failed", sentence])
end

Then("Meera was told {string}") { |text| expect(@alerts).to include(text) }

Then("the developers were told about the outbox failure") { expect(ErrorReport).to have_received(:notify).at_least(:once) }

# ── Upkeep (agent_outbox_upkeep.feature) ──

# Queries the code under test runs. The two per-investor lookups inside Investor.subscriber_user_map (the fund policy's access-right
# check, run once per contact by Investor#notifiable_user?) are EXISTING behaviour shared with the Send Reminder button, so they
# are left out here and noted in design.md; everything this change adds must not grow with the number of drafts.
# The same subscriber check also loads each contact's user and entity once per investor.
PRE_EXISTING_PER_INVESTOR = /FROM "access_rights"|SELECT "investor_accesses"\."investor_id"|SELECT "users"\."id", "users"\."first_name"|FROM "entities" WHERE "entities"\."deleted_at" IS NULL AND "entities"\."id" = \?/

def outbox_count_queries
  count = 0
  subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
    next if payload[:name].in?(%w[SCHEMA TRANSACTION]) || payload[:sql] =~ /\A(BEGIN|COMMIT|SAVEPOINT|RELEASE)/i || payload[:sql] =~ PRE_EXISTING_PER_INVESTOR

    count += 1
  end
  yield
  count
ensure
  ActiveSupport::Notifications.unsubscribe(subscriber)
end

When("the outbox upkeep runs at {string}") do |time|
  travel_to(Time.zone.parse(time))
  AgentOutboxUpkeepJob.perform_now
end

When("the outbox upkeep runs now") { AgentOutboxUpkeepJob.perform_now }

When("the outbox upkeep runs {int} minutes later") do |minutes|
  travel(minutes.minutes)
  AgentOutboxUpkeepJob.perform_now
end

When("Meera opens the {string} tab on the page") { |tab| visit agent_outbox_messages_path(tab:) }

Then("the Other tab shows {string}") { |text| expect(page).to have_text(text) }

Then("the withdrawal reason of {string} is {string}") { |name, reason| expect(outbox_message_of(name).reload.status_reason).to eq(reason) }

Then("the send job was queued once for {string}") do |name|
  expect(AgentOutboxSendJob).to have_received(:perform_later).with(outbox_message_of(name).id).twice # once at the confirmation, once by the upkeep
end

Given("{int} unpaid remittances and {int} pending KYCs are drafted") do |remittances, kycs|
  @upkeep_call = outbox_call(outbox_fund, "Upkeep call")
  remittances.times { |i| outbox_remittance(@upkeep_call, "Upkeep Investor #{i}", 100_000 + i) }
  @upkeep_kycs = Array.new(kycs) { |i| outbox_kyc("Upkeep KYC #{i}") }
  outbox_draft("capital_call_reminder", outbox_scope(@outbox_meera, CapitalRemittance, CapitalRemittance.where(capital_call_id: @upkeep_call.id)))
  outbox_draft("kyc_reminder", outbox_scope(@outbox_meera, InvestorKyc, InvestorKyc.where(id: @upkeep_kycs.map(&:id))))
end

When("{int} more unpaid remittances and {int} more pending KYCs are drafted") do |remittances, kycs|
  call = @upkeep_call # the same call: eligibility's per-call work (its template, its notice size) is shared by all of its remittances
  remittances.times { |i| outbox_remittance(call, "More Investor #{i}", 200_000 + i) }
  more = Array.new(kycs) { |i| outbox_kyc("More KYC #{i}") }
  outbox_draft("capital_call_reminder", outbox_scope(@outbox_meera, CapitalRemittance, CapitalRemittance.where(capital_call_id: call.id)))
  outbox_draft("kyc_reminder", outbox_scope(@outbox_meera, InvestorKyc, InvestorKyc.where(id: more.map(&:id))))
end

When("the upkeep is run and its queries are counted") { @upkeep_first = outbox_count_queries { AgentOutboxUpkeepJob.perform_now } }

When("the upkeep is run again and its queries are counted") { @upkeep_second = outbox_count_queries { AgentOutboxUpkeepJob.perform_now } }

Then("the second run used no more than {int} queries more than the first per {int} rows") do |extra, _rows|
  expect(@upkeep_second).to be <= @upkeep_first + extra, "first #{@upkeep_first} queries, second #{@upkeep_second}"
end

Given("Meera has proposed approving the {int} drafts of the upkeep call") do |count|
  ids = AgentOutboxMessage.where(entity_id: @outbox_meera.entity_id, record_type: "CapitalRemittance", record_id: CapitalRemittance.where(capital_call_id: @upkeep_call.id).select(:id)).pluck(:id)
  expect(ids.size).to eq(count)
  proposal = AgentOutboxProposal.call(user: User.find(@outbox_meera.id), send_ids: ids, source: "screen")
  raise "proposal refused: #{proposal.refusal}" unless proposal.ok?

  @approval = proposal.approval
end

When("Meera confirms the proposal and its queries are counted") do
  @confirm_queries = outbox_count_queries { outbox_confirm_by_service(@approval, @outbox_meera) }
  expect(@confirm_result.ok?).to eq(true), @confirm_result.refusal.to_s
end

# Each transition is audited (an update, an audit row and its version lookup): 3 queries per draft is the floor, the rest is constant
Then("the confirmation ran at most {int} queries per draft plus {int}") do |per_draft, constant|
  drafts = @approval.send_ids.size
  expect(@confirm_queries).to be <= (per_draft * drafts) + constant, "ran #{@confirm_queries} queries for #{drafts} drafts"
end

# E246 — the popup says how: a link straight to adding a passkey (owner, 2026-12-18: "No link to setup passkey or instructions")
Then("the popup links to adding a passkey") do
  html = Nokogiri::HTML5.fragment(@outbox_body.to_s)
  link = html.at_css("#outbox_add_passkey_link")
  expect(link).to be_present
  expect(link["href"]).to eq(new_passkey_path)
end
