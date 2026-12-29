# frozen_string_literal: true

# Steps for features/security/agent_outbox_isolation.feature: direct requests as a given person, the way a crafted request would
# arrive. Nothing here sends; every refusal is read from the response, and every "nothing changed" from the database.
module AgentOutboxSecurityWorld
  ACTIONS = {
    "hold" => %i[patch hold_agent_outbox_message_path], "release" => %i[patch release_agent_outbox_message_path],
    "discard" => %i[patch discard_agent_outbox_message_path], "show" => %i[get agent_outbox_message_path],
    "edit" => %i[get edit_agent_outbox_message_path], "preview" => %i[get preview_agent_outbox_message_path]
  }.freeze

  def outbox_person(full_name) = outbox_user_named(full_name.split.first)

  def outbox_direct(full_name, action, message)
    outbox_sign_in(outbox_person(full_name))
    verb, helper = ACTIONS.fetch(action)
    outbox_request(verb, public_send(helper, message), {})
  end
end

World(AgentOutboxSecurityWorld)

When("{string} requests {word} on the draft of {string}") do |full_name, action, name|
  outbox_direct(full_name, action, outbox_message_of(name))
end

When("{string} requests {word} on the draft of Olivia's firm") do |full_name, action|
  outbox_direct(full_name, action, @other_draft)
end

When("{string} updates the draft of {string} sending a status, a hash and an entity") do |full_name, name|
  outbox_sign_in(outbox_person(full_name))
  other = FactoryBot.create(:entity, entity_type: "Investment Fund")
  @mass_before = outbox_message_of(name).attributes.slice("status", "content_hash", "entity_id")
  message = outbox_message_of(name)
  outbox_request(:patch, agent_outbox_message_path(message), { agent_outbox_message: { note: "Quick note", status: "sent", content_hash: "f" * 64, entity_id: other.id,
                                                                                       lock_version: message.lock_version } })
end

When("{string} opens the Outbox page directly") do |full_name|
  outbox_sign_in(outbox_person(full_name))
  outbox_request(:get, agent_outbox_messages_path, {})
end

When("support signs in as Meera and requests {word} on the draft of {string}") do |action, name|
  session = outbox_support_session(User.find(@outbox_meera.id))
  message = outbox_message_of(name)
  verb, helper = AgentOutboxSecurityWorld::ACTIONS.fetch(action)
  session.public_send(verb, public_send(helper, message), headers: { "Accept" => "text/vnd.turbo-stream.html" })
  session.follow_redirect! if session.response.redirect?
  @outbox_status = session.response.status
  @outbox_body = session.response.body + session.flash.to_h.values.join(" ")
end

When("support signs in as Meera and lists the Outbox") do
  session = outbox_support_session(User.find(@outbox_meera.id))
  session.get agent_outbox_messages_path
  @outbox_status = session.response.status
  @outbox_body = session.response.body
end

When("support signs in as Meera and asks to approve {string}") do |names|
  session = outbox_support_session(User.find(@outbox_meera.id))
  session.post agent_outbox_approvals_path, params: { ids: outbox_ids_of(names) }, headers: { "Accept" => "text/vnd.turbo-stream.html" }
  @outbox_status = session.response.status
  @outbox_body = session.response.body
end

When("{string} asks directly to approve {string}") do |full_name, names|
  outbox_sign_in(outbox_person(full_name))
  outbox_request(:post, agent_outbox_approvals_path, { ids: outbox_ids_of(names) }, stream: true)
end

When("{string} confirms Meera's approval") do |full_name|
  outbox_sign_in(outbox_person(full_name))
  outbox_request(:post, confirm_agent_outbox_approval_path(@approval), { assertion: "{}" }, stream: true)
end

When("{string} fetches the options of Meera's approval") do |full_name|
  outbox_sign_in(outbox_person(full_name))
  outbox_request(:get, options_agent_outbox_approval_path(@approval), {})
end

When("Meera signs approval A, a newer proposal B is made, and the assertion for A is submitted to B") do
  first = @approval
  stale = outbox_passkey_assertion(first, stale: true)
  second = AgentOutboxProposal.call(user: User.find(@outbox_meera.id), send_ids: outbox_ids_of("Anil Kulkarni"), source: "screen").approval
  outbox_confirm(second, assertion: stale)
end

When("Meera submits an assertion made for another site address") do
  other_origin = WebAuthn::FakeClient.new("https://evil.example.com", authenticator: passkey_client(@outbox_meera).instance_variable_get(:@authenticator))
  options = outbox_passkey_options(@approval)
  outbox_confirm(assertion: other_origin.get(challenge: options.fetch("challenge"), rp_id: URI.parse(passkey_origin).host, allow_credentials: options["allowCredentials"].pluck("id"),
                                             user_verified: true).to_json)
end

When("Meera removes the passkey from her account and submits its assertion") do
  assertion = outbox_passkey_assertion(@approval)
  WebauthnCredential.where(user_id: @outbox_meera.id).delete_all
  outbox_confirm(assertion:)
end

When("Meera submits an assertion whose counter went backwards") do
  WebauthnCredential.where(user_id: @outbox_meera.id).update_all(sign_count: 1_000)
  outbox_confirm(assertion: outbox_passkey_assertion(@approval))
end

When("Arjun's company admin update of Demo Capital sends an outbox send allowance of {int}") do |allowance|
  outbox_sign_in(outbox_user_named("Arjun"))
  outbox_request(:patch, entity_path(@entity), { entity: { entity_setting_attributes: { id: @entity.entity_setting.id, outbox_sends_per_day: allowance, outbox_drafts_per_day: allowance } } })
end

When("Arjun deletes Meera's passkey") do
  outbox_sign_in(outbox_user_named("Arjun"))
  outbox_request(:delete, passkey_path(@passkey))
end

When("the mailer is asked to render a reminder naming a draft of Olivia's firm") do
  mailer = ApplicationMailer.new
  mailer.instance_variable_set(:@_params, { entity_id: @entity.id, agent_outbox_message_id: @other_draft.id })
  @mail_note = mailer.agent_note
end

Then("the page lists no drafts") do
  expect(page.html).not_to include("outbox_select_")
  expect(page.text).not_to include("Arora Holdings")
end

Then("the outbox page text says {string}") do |text|
  # a request made through an integration session leaves the Capybara page blank
  page_text = page.text rescue "" # rubocop:disable Style/RescueModifier
  expect(CGI.unescapeHTML(@outbox_body.to_s) + page_text).to include(text), "status #{@outbox_status}: #{CGI.unescapeHTML(@outbox_body.to_s.gsub(/<[^>]+>/, ' ')).squish[0, 300]}"
end

Then("the draft of {string} only has the note {string}") do |name, note|
  message = outbox_message_of(name).reload
  expect(message.note).to eq(note)
  # status and firm are untouched; the fingerprint is made again for the new note, never taken from the request
  expect(message.attributes.slice("status", "entity_id")).to eq(@mass_before.slice("status", "entity_id"))
  expect(message.content_hash).not_to eq("f" * 64)
end

Then("the draft of {string} is unchanged and still pending") { |name| expect(outbox_message_of(name).reload.status).to eq("pending") }

Then("the firm's send allowance is unchanged") { expect(@entity.entity_setting.reload.outbox_sends_per_day).to be_nil }

Then("no note is rendered") { expect(@mail_note).to be_nil }

Then("the passkey still exists") { expect(WebauthnCredential.exists?(@passkey.id)).to eq(true) }

Then("the outbox menu entry is hidden") do
  visit root_path
  expect(page).not_to have_link("Outbox", href: agent_outbox_messages_path)
end

Then("the outbox menu entry is shown") do
  visit root_path
  expect(page.html).to include(agent_outbox_messages_path)
end

Then("the outbox response status is {int}") { |status| expect(@outbox_status).to eq(status) }

# Security row 10: drives the full middleware stack (Rack::Attack runs before routing). 127.0.0.1 is safelisted, so a forwarded IP is sent.
class OutboxFloodClient
  include Rack::Test::Methods

  def app = Rails.application
end

When("{int} confirmations are posted to the Outbox from IP {string}") do |count, ip|
  client = OutboxFloodClient.new
  @outbox_flood = Array.new(count) { client.post("/agent_outbox_approvals/1/confirm", {}, "HTTP_X_FORWARDED_FOR" => ip, "HTTP_ACCEPT" => "text/html").status }
end

Then("the last of those confirmations was throttled") do
  expect(@outbox_flood.last).to eq(429), "expected 429 on the last, got #{@outbox_flood.inspect}"
  expect(@outbox_flood.first).not_to eq(429)
end
