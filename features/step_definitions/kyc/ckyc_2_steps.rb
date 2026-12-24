# frozen_string_literal: true

# CKYC 2.0 via a CapHive-hosted Digio service (openspec/changes/archive/2026-12-24-ckyc-2-0-digio, business-rules.md).
# The hosted service is faked by CkycFake (features/support/ckyc_fake.rb, @ckyc-http). Names follow
# business-rules › Shared setup: Acme Capital / Beta Ventures, Ravi (CapHive super user).

module Ckyc2Steps
  ACME_SERVICE = "http://ckyc-acme.test:1431"

  def ckyc_staff_entity
    @ckyc_staff_entity ||= FactoryBot.create(:entity, entity_type: "Investment Fund", name: "CapHive Staff #{SecureRandom.hex(2)}")
  end

  def ckyc_fund(name)
    @ckyc_funds ||= {}
    @ckyc_funds[name] ||= Entity.find_by(name:) || FactoryBot.create(:entity, entity_type: "Investment Fund", name:)
  end

  # User#forbid_bad_role refuses add_role(:super); production grants it in the DB (as security_events_steps)
  def ckyc_super_user(first_name)
    user = FactoryBot.create(:user, first_name:, entity: ckyc_staff_entity)
    role = Role.find_or_create_by!(name: "super")
    ActiveRecord::Base.connection.execute(
      ActiveRecord::Base.sanitize_sql_array(["INSERT INTO users_roles (user_id, role_id) VALUES (?, ?)", user.id, role.id])
    )
    user.reload
  end

  def ckyc_connection_for(name)
    ckyc_fund(name).reload.ckyc_connection
  end

  def ckyc_create_connection(name, environment: "live", status: "connected", **attrs)
    entity = ckyc_fund(name)
    entity.entity_setting.update!(fi_code: "IN13819") if entity.entity_setting.fi_code.blank?
    CkycConnection.create!({ entity:, environment:, server_ip: test_server_ip(entity), re_id: "TBRC00369", branch_code: "MUM01", region_code: "WEST",
                             service_url: ACME_SERVICE, api_client_id: "acme-app", api_client_secret: "s3cret-value" }.merge(attrs))
                  .tap { |c| c.update_columns(status:) }
  end

  def ckyc_funds_last_name
    @ckyc_funds.keys.last
  end

  def ckyc_certificate(not_after, key: nil)
    key ||= OpenSSL::PKey::RSA.new(2048)
    cert = OpenSSL::X509::Certificate.new
    cert.version = 2
    cert.serial = rand(1_000_000)
    cert.subject = cert.issuer = OpenSSL::X509::Name.parse("/CN=ckyc-test")
    cert.public_key = key.public_key
    cert.not_before = 1.year.ago
    cert.not_after = not_after.to_time
    cert.sign(key, OpenSSL::Digest.new("SHA256"))
    cert.to_pem
  end
end
World(Ckyc2Steps)

# ── Setup ──

Given("a CapHive super user {string} is signed in") do |first_name|
  @user = ckyc_super_user(first_name)
  log_in(@user)
end

Given("a fund entity {string} with FI code {string}") do |name, fi_code|
  ckyc_fund(name).entity_setting.update!(fi_code:)
end

Given("a fund entity {string} without an FI code") do |name|
  ckyc_fund(name).entity_setting.update!(fi_code: nil)
end

Given("{string} has a {word} CKYC connection that is {string}") do |name, environment, status|
  @connection = ckyc_create_connection(name, environment:, status: status.parameterize(separator: "_"))
end

Given("the CKYC service answers searches") do
  ckyc_fake.add_person(pan: Ckyc::ConnectionTest::DEFAULT_TEST_PAN)
end

Given("the CKYC service refuses the mTLS handshake") do
  ckyc_fake.refuse(:search, ssl: true)
end

Given("the CKYC service does not answer") do
  ckyc_fake.refuse(:search, timeout: true)
end

Given("the app runs in the US region") do
  @ckyc_saved_region = ENV.fetch("AWS_REGION", nil)
  ENV["AWS_REGION"] = "us-east-1"
end

After("@ckyc-region") do
  ENV["AWS_REGION"] = @ckyc_saved_region
end

# E49: staging talks to Digio's UAT service
Given("the app allows UAT CKYC connections") do
  ENV["CKYC_ALLOW_UAT"] = "1"
end

After("@ckyc-uat") do
  ENV.delete("CKYC_ALLOW_UAT")
end

# E51: how the service answers a search for a PAN CKYC doesn't have
Given("the CKYC service answers searches with {string}") do |message|
  ckyc_fake.refuse(:search, message:)
end

Given("{string}'s CKYC {word} certificate expires in {int} days") do |name, cert, days|
  connection = ckyc_connection_for(name)
  key = connection.signing_key if cert == "signing" && connection.signing_private_key.present?
  connection.update!("#{cert}_cert_pem": ckyc_certificate((Time.zone.today + days).in_time_zone.change(hour: 12), key:))
end

# ── Admin › CKYC connections ──

When("I add a CKYC connection for {string} with:") do |name, table|
  visit new_admin_ckyc_connection_path
  select ckyc_fund(name).name, from: "ckyc_connection[entity_id]"
  table.rows_hash.each do |field, value|
    if field == "environment"
      select CkycConnection::ENVIRONMENT_LABELS.fetch(value, value), from: "ckyc_connection[environment]"
    else
      fill_in "ckyc_connection[#{field}]", with: value
    end
  end
  click_on "Create CKYC connection"
end

When("I open the CKYC connection for {string}") do |name|
  visit admin_ckyc_connection_path(ckyc_connection_for(name))
end

When("I edit the CKYC connection for {string} setting {string} to {string}") do |name, field, value|
  visit edit_admin_ckyc_connection_path(ckyc_connection_for(name))
  fill_in "ckyc_connection[#{field}]", with: value
  click_on "Update CKYC connection"
end

When("I switch the CKYC connection for {string} to {string}") do |name, environment|
  visit edit_admin_ckyc_connection_path(ckyc_connection_for(name))
  select CkycConnection::ENVIRONMENT_LABELS.fetch(environment), from: "ckyc_connection[environment]"
  click_on "Update CKYC connection"
end

When("I click {string} on the connection") do |label|
  click_on label
end

Then("the CKYC connection for {string} has status {string}") do |name, status|
  expect(ckyc_connection_for(name).status).to eq(status.parameterize(separator: "_"))
end

Then("no page or JSON for the connection contains the API secret") do
  name = ckyc_funds_last_name
  connection = ckyc_connection_for(name)
  [admin_ckyc_connection_path(connection), edit_admin_ckyc_connection_path(connection), admin_ckyc_connections_path].each do |path|
    visit path
    expect(page.html).not_to include("s3cret-value"), "#{path} shows the secret for #{name}"
  end
  # No JSON representation is offered at all: the browser gets no page with the secret, and the server's
  # "no such format" error (raised at the next step in the browser) is expected and cleared here
  visit "#{admin_ckyc_connection_path(connection)}.json"
  expect(page.html).not_to include("s3cret-value")
  error = page.server.error
  expect(error).to be_nil.or(be_a(ActionView::MissingTemplate)).or(be_a(ActionController::UnknownFormat))
  page.server.reset_error!
end

Then("the connection form has no field for a consumer secret or private key") do
  visit edit_admin_ckyc_connection_path(ckyc_connection_for(ckyc_funds_last_name))
  expect(page).to have_no_field(/consumer|private/i)
  expect(page.html).not_to match(/consumer_secret|private_key/i)
end

Then("the connection test time is recorded") do
  expect(ckyc_connection_for(ckyc_funds_last_name).last_tested_at).to be_within(1.minute).of(Time.current)
end

# ── Enable CKYC ──

# No screen sets an entity's feature permissions (CapHive switches them on outside the app), so the step sets
# the flag on the entity; the rule under test is the entity's own validation
When("Enable CKYC is switched on for {string}") do |name|
  entity = ckyc_fund(name).reload
  entity.permissions.set(:enable_ckyc)
  @enable_saved = entity.save
  @enable_errors = entity.errors.full_messages
end

Then("Enable CKYC is saved for {string}") do |name|
  expect(@enable_errors).to be_empty
  expect(ckyc_fund(name).reload.permissions.enable_ckyc?).to be(true)
end

Then("Enable CKYC is refused with {string}") do |message|
  expect(@enable_saved).to be(false)
  expect(@enable_errors.join(" ")).to include(message)
end

Then("a {string} security event is recorded for {string} with change {string}") do |kind, name, change|
  event = SecurityEvent.where(kind:, entity_id: ckyc_fund(name).id).order(:id).last
  expect(event).to be_present
  expect(event.details["change"]).to eq(change)
end

# ── Certificate expiry ──

When("the nightly CKYC certificate check runs") do
  CkycCertificateExpiryJob.perform_now
end

Then("CapHive operations get {int} CKYC certificate email(s) naming {string} and {string}") do |count, name, cert|
  mails = ActionMailer::Base.deliveries.select { |m| m.subject.to_s.start_with?("CKYC #{cert} certificate for #{name}") }
  expect(mails.size).to eq(count)
end

Then("the connection page shows {string} for the {word} certificate") do |text, cert|
  visit admin_ckyc_connection_path(ckyc_connection_for(ckyc_funds_last_name))
  within("#cert_#{cert}") { expect(page).to have_content(text) }
end

# ── Refusals ──

When("I try to save a CKYC connection for {string} with service {string}") do |name, url|
  entity = ckyc_fund(name)
  @connection_attempt = CkycConnection.new(entity:, environment: "uat", service_url: url, api_client_id: "acme-app", api_client_secret: "x")
  @connection_attempt.save
end

Then("the connection is refused with {string}") do |message|
  expect(@connection_attempt.errors.full_messages.join(" ")).to include(message)
end
