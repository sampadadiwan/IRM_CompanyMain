# frozen_string_literal: true

require "webauthn/fake_client"

# Steps for passkeys (features/auth/passkeys.feature) and the Outbox approval ceremony. The browser's authenticator is the webauthn
# gem's FakeClient: it builds the same attestation / assertion JSON a device would, and the app verifies it for real.
# In-process (@rack_test): requests go through the Capybara driver so the session (the challenge kept in it) is the real one.
module PasskeyWorld
  def passkey_origin = WebAuthn.configuration.allowed_origins.first

  # One authenticator per user, so "the same authenticator again" really is the same key
  def passkey_client(user = @outbox_meera)
    (@passkey_clients ||= {})[user.id] ||= WebAuthn::FakeClient.new(passkey_origin)
  end

  # The creation ceremony as the browser runs it: ask for options, let the authenticator answer, post the public half
  def passkey_register(user, nickname, client: passkey_client(user), user_verified: true, session: nil)
    options = passkey_creation_options(session)
    credential = client.create(challenge: options.fetch("challenge"), user_verified:)
    passkey_post(session, passkeys_path, { nickname:, credential: credential.to_json })
  end

  def passkey_creation_options(session)
    if session
      session.get new_passkey_path(format: :json)
      JSON.parse(session.response.body)
    else
      outbox_request(:get, new_passkey_path(format: :json))
      JSON.parse(@outbox_body)
    end
  end

  def passkey_post(session, path, params)
    if session
      session.post path, params: params
      session.follow_redirect! if session.response.redirect?
      @passkey_flash = session.flash.to_h.merge(session.request.flash.to_h)
      @passkey_page_text = session.response.body
    else
      outbox_request(:post, path, params)
      @passkey_page_text = page.text
    end
  end

  # An already-registered passkey, made through the real code (so the stored key is a real one)
  def passkey_given(user, nickname)
    session = ActionDispatch::Integration::Session.new(Rails.application)
    integration_sign_in(session, user)
    passkey_register(user, nickname, session:)
    user.webauthn_credentials.find_by!(nickname:)
  end

  def passkey_text = [@passkey_page_text, (@passkey_flash || {}).values.join(" ")].join(" ")

  def outbox_support_session(target)
    support = FactoryBot.create(:user, entity: FactoryBot.create(:entity, entity_type: "Investment Fund"))
    support.add_role :support
    FactoryBot.create(:support_client_mapping, user: support, entity: target.entity, enabled: true, enable_user_login: true)
    session = ActionDispatch::Integration::Session.new(Rails.application)
    integration_sign_in(session, support)
    session.post "/users/#{target.id}/login_as"
    raise "impersonation did not start" if session.session[:support_user_id].blank?

    session
  end
end

World(PasskeyWorld)

Given("{word} has a passkey {string}") do |first, nickname|
  @passkey = passkey_given(User.find(outbox_user_named(first).id), nickname)
end

Given("Meera used the passkey {string} to confirm an approval") do |nickname|
  User.find(@outbox_meera.id).webauthn_credentials.find_by!(nickname:).used!(1)
end

When("Meera adds a passkey named {string}") do |nickname|
  passkey_register(@outbox_meera, nickname)
end

When("Meera adds a passkey named {string} without user verification") do |nickname|
  passkey_register(@outbox_meera, nickname, user_verified: false)
end

# A browser honours excludeCredentials and would refuse; this is a client that does not, sending the SAME credential id again
When("Meera adds the same authenticator again as {string}") do |nickname|
  existing = User.find(@outbox_meera.id).webauthn_credentials.first
  allow(SecureRandom).to receive(:random_bytes).and_call_original
  id_bytes = WebAuthn.configuration.encoder.decode(existing.external_id)
  allow(SecureRandom).to receive(:random_bytes).with(16) { id_bytes.dup }
  passkey_register(@outbox_meera, nickname)
end

When("Meera removes the passkey {string}") do |nickname|
  ActionMailer::Base.deliveries.clear
  passkey = User.find(@outbox_meera.id).webauthn_credentials.find_by!(nickname:)
  outbox_request(:delete, passkey_path(passkey))
  @passkey_page_text = page.text
end

When("Meera opens her passkeys page") do
  visit passkeys_path
  @passkey_page_text = page.text
end

When("support is signed in as Meera and adds a passkey named {string}") do |nickname|
  session = outbox_support_session(User.find(@outbox_meera.id))
  passkey_post(session, passkeys_path, { nickname:, credential: "{}" })
end

Then("the passkeys page shows {string}") { |text| expect(passkey_text).to include(text) }

Then("the passkeys list shows the passkey as added today") do
  visit passkeys_path
  expect(page).to have_text("added #{I18n.l(Time.zone.today)}")
end

Then("an email {string} went to Meera") do |subject|
  mail = ActionMailer::Base.deliveries.find { |m| m.to.include?(@outbox_meera.email) && m.subject.include?(subject) }
  expect(mail).to be_present, "emails: #{ActionMailer::Base.deliveries.map(&:subject)}"
end

Then("Meera has a {string} security event") do |kind|
  expect(SecurityEvent.where(kind:, user_id: @outbox_meera.id)).to exist
end

Then("Meera has no passkeys") { expect(WebauthnCredential.where(user_id: @outbox_meera.id).count).to eq(0) }

Then("Meera has {int} passkey") { |count| expect(WebauthnCredential.where(user_id: @outbox_meera.id).count).to eq(count) }

Then("no passkeys exist") { expect(WebauthnCredential.count).to eq(0) }

Then("the outbox note of {string} is blank") { |name| expect(outbox_message_of(name).reload.note).to be_blank }

Then("a generated passkey handle fits the users.webauthn_id column") do
  limit = User.columns_hash["webauthn_id"].limit
  lengths = Array.new(20) { WebAuthn.generate_user_id.length }
  expect(lengths.max).to be <= limit
end

When("Meera opens the passkey options address in the browser") do
  visit new_passkey_path
end

Then("she is on the Passkeys page") do
  expect(page).to have_current_path(passkeys_path)
end
