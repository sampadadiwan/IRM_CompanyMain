# frozen_string_literal: true

# Steps for the Jarvis voice spike features (openspec/changes/add-jarvis-voice-spike, lld.md > Test Plumbing).
#
# Everything runs in-process (@rack_test): the JSON endpoints are posted with the driver, the way the panel's fetch
# would. The Gemini token call is a WebMock stub: no test ever reaches Google. The admin screens are driven through
# the real Administrate form (Admin › Entities, with the entity setting nested in it).
module JarvisSteps
  KEY = "test-gemini-key-123"

  def jarvis_firm(name)
    @jarvis_firms ||= {}
    @jarvis_firms[name] ||= Entity.find_by(name:) || FactoryBot.create(:entity, name:, entity_type: "Investment Fund")
  end

  def jarvis_setting(name)
    firm = jarvis_firm(name)
    firm.entity_setting || firm.create_entity_setting!
  end

  # A GP user of the firm; the switches (CapHive's two permissions, the firm's MCP switch, allowed roles, Gemini key) on
  def jarvis_user(full_name, firm_name, roles: %w[company_admin employee])
    first, last = full_name.split(" ", 2)
    user = FactoryBot.create(:user, entity: jarvis_firm(firm_name), first_name: first, last_name: last)
    roles.each { |role| user.add_role(role) }
    @jarvis_users ||= {}
    @jarvis_users[first] = user
  end

  def jarvis_enable!(firm_name)
    firm = jarvis_firm(firm_name)
    firm.permissions.set(:enable_mcp)
    firm.permissions.set(:enable_jarvis)
    firm.save!(validate: false)
    setting = jarvis_setting(firm_name)
    setting.update!(mcp_enabled: true, mcp_allowed_roles_list: %w[employee company_admin], gemini_api_key: KEY, jarvis_changes_allowed: true)
  end

  def jarvis_user_named(first) = User.find(@jarvis_users.fetch(first).id)

  # The driver's answer to the last request
  def jarvis_response
    @jarvis_json = begin
      JSON.parse(page.driver.response.body)
    rescue JSON::ParserError
      {}
    end
    page.driver.response
  end

  def jarvis_request(verb, path, params = {})
    page.driver.header("Accept", "application/json")
    page.driver.submit(verb, path, params)
    @jarvis_status = jarvis_response.status
  end

  # page: the page parameters the panel sends (page_type, page_id, page_path, page_label)
  def jarvis_start!(page_path: nil, page: nil)
    jarvis_request(:post, "/jarvis_sessions", page || (page_path ? { page_path: } : {}))
  end

  def jarvis_session_of(user) = JarvisSession.where(user_id: user.id).order(:id).last

  def jarvis_stub_token(&block)
    @jarvis_token_requests = []
    requests = @jarvis_token_requests
    WebMock::API.stub_request(:post, JarvisTokenService::ENDPOINT).to_return do |req|
      requests << req
      block ? yield : { status: 200, body: { name: "auth_tokens/tok-#{requests.size}" }.to_json }
    end
  end

  # Signs a different user in on a clean browser session
  def jarvis_sign_in_as(user)
    Capybara.reset_sessions!
    log_in(user)
  end

  def jarvis_admin_form(firm_name)
    visit(edit_admin_entity_path(jarvis_firm(firm_name)))
  end

  # CapHive staff reach another firm's admin form only as mapped support (EntityPolicy#update? → support_for?): the
  # support role, an enabled mapping to the firm and the firm's enable_support permission
  def jarvis_map_support(user, firm_name)
    firm = jarvis_firm(firm_name)
    firm.permissions.set(:enable_support)
    firm.save!(validate: false)
    user.add_role(:support)
    FactoryBot.create(:support_client_mapping, user:, entity: firm, end_date: 1.year.from_now.to_date, enabled: true)
  end

  def jarvis_field_name(label) = "jarvis_#{label.tr(' ', '_')}"

  def jarvis_fill_admin(field, value)
    find("input[name='entity[entity_setting_attributes][#{field}]']").set(value.to_s)
  end

  def jarvis_submit_admin
    find("form[action*='/admin/entities/'] input[type='submit'], form[action*='/admin/entities/'] button[type='submit']", match: :first).click
    @jarvis_page_text = page.text
  end
end

World(JarvisSteps)

# Required here, not at load: webmock/cucumber switches WebMock on for the whole run and the browser features'
# own requests to localhost would then be refused (as @expo-push does)
Before("@jarvis") do
  require "webmock/cucumber"
  WebMock.enable!
  WebMock.disable_net_connect!(allow_localhost: true)
  jarvis_stub_token
  allow(ErrorReport).to receive(:notify)
end

After("@jarvis") do
  WebMock.reset!
  WebMock.allow_net_connect!
  WebMock.disable!
end

# ── Setup ──

Given("{string} is a GP user at {string} with Jarvis on") do |full_name, firm|
  jarvis_enable!(firm)
  @user = jarvis_user(full_name, firm)
  @entity = @user.entity
  log_in(@user)
end

Given("Jarvis is off for {string}") do |firm|
  entity = jarvis_firm(firm)
  entity.permissions.unset(:enable_jarvis)
  entity.save!(validate: false)
end

Given("CapHive turns off {string} for {string}") do |switch, firm|
  case switch
  when "AI client integration"
    entity = jarvis_firm(firm)
    entity.permissions.unset(:enable_mcp)
    entity.save!(validate: false)
  when "the firm's AI client switch" then jarvis_setting(firm).update!(mcp_enabled: false)
  else raise "unknown switch #{switch}"
  end
end

Given("{string} has no Gemini key") do |firm|
  jarvis_setting(firm).update!(gemini_api_key: nil)
end

Given("Meera is signed in through Login as by CapHive support") do
  support_user = FactoryBot.create(:user, entity: FactoryBot.create(:entity, entity_type: "Investment Fund"))
  support_user.add_role(:support)
  @support_login_id = support_user.id
  Warden.on_next_request { |proxy| proxy.raw_session[:support_user_id] = support_user.id }
end

# CapHive's super role is written straight into users_roles: User#forbid_bad_role refuses add_role(:super) by design
Given("Ravi is a CapHive super admin") do
  caphive = FactoryBot.create(:entity, name: "CapHive", entity_type: "Company")
  ravi = FactoryBot.create(:user, entity: caphive, first_name: "Ravi", last_name: "Nair")
  role = Role.find_or_create_by!(name: "super")
  ActiveRecord::Base.connection.execute(ActiveRecord::Base.sanitize_sql_array(["INSERT INTO users_roles (user_id, role_id) VALUES (?, ?)", ravi.id, role.id]))
  jarvis_map_support(ravi, "Demo Capital")
  (@jarvis_users ||= {})["Ravi"] = ravi
end

Given("Sam is a CapHive support user") do
  caphive = Entity.find_by(name: "CapHive") || FactoryBot.create(:entity, name: "CapHive", entity_type: "Company")
  sam = FactoryBot.create(:user, entity: caphive, first_name: "Sam", last_name: "Rao")
  jarvis_map_support(sam, "Demo Capital")
  (@jarvis_users ||= {})["Sam"] = sam
end

Given("{string} has no Jarvis allowances set") do |firm|
  jarvis_setting(firm)
end

Given("Demo Capital has its Jarvis {word} {word} {word} set to {int}") do |a, b, c, value|
  jarvis_setting("Demo Capital").update!(jarvis_field_name("#{a} #{b} #{c}") => value)
end

Given("Demo Capital has its Jarvis {word} {word} set to {int}") do |a, b, value|
  jarvis_setting("Demo Capital").update!(jarvis_field_name("#{a} #{b}") => value)
end

Given("Meera has started Jarvis") do
  jarvis_start!
  expect(@jarvis_status).to eq(201), @jarvis_json.inspect
  @jarvis_first_token = @jarvis_json["token"]
  @jarvis_first_json = @jarvis_json
end

Given("Meera has started {int} Jarvis sessions today") do |count|
  now = Time.current
  rows = Array.new(count) do
    { entity_id: @user.entity_id, user_id: @user.id, status: "ended", expires_at: now, ended_at: now, live_model: "gemini-live-1",
      lookups_count: 0, lookup_limit: 150, minute_limit: 30, created_at: now, updated_at: now }
  end
  JarvisSession.insert_all!(rows)
end

Given("the session passed its 15 minutes") do
  jarvis_session_of(@user).update_columns(expires_at: 1.minute.ago)
end

Given("the Gemini token call answers {int}") do |status|
  jarvis_stub_token { { status:, body: { error: { message: "no" } }.to_json } }
end

Given("the Gemini token call times out") do
  WebMock::API.stub_request(:post, JarvisTokenService::ENDPOINT).to_timeout
end

Given("the Gemini token call answers without a token") do
  jarvis_stub_token { { status: 200, body: {}.to_json } }
end

Given("{string} also works at {string} and has an open Jarvis session") do |full_name, firm|
  other = jarvis_user(full_name, firm)
  @other_session = JarvisSession.create!(entity: other.entity, user: other, expires_at: 15.minutes.from_now, live_model: "gemini-live-1",
                                         lookup_limit: 150, minute_limit: 30)
end

Given("{string} works at {string} and has an open Jarvis session") do |full_name, firm|
  jarvis_enable!(firm)
  other = jarvis_user(full_name, firm)
  @other_session = JarvisSession.create!(entity: other.entity, user: other, expires_at: 15.minutes.from_now, live_model: "gemini-live-1",
                                         lookup_limit: 150, minute_limit: 30)
end

# ── Actions ──

When("Meera starts Jarvis") do
  jarvis_start!
end

When("Meera reconnects Jarvis") do
  jarvis_request(:post, "/jarvis_sessions/#{jarvis_session_of(@user).id}/reconnect")
end

When("Meera ends Jarvis") do
  jarvis_request(:delete, "/jarvis_sessions/#{jarvis_session_of(@user).id}")
end

When("Meera reconnects Arjun's session") { jarvis_request(:post, "/jarvis_sessions/#{@other_session.id}/reconnect") }
When("Meera reconnects Omar's session") { jarvis_request(:post, "/jarvis_sessions/#{@other_session.id}/reconnect") }
When("Meera ends Arjun's session") { jarvis_request(:delete, "/jarvis_sessions/#{@other_session.id}") }

When("CapHive sets Demo Capital's Jarvis {word} {word} {word} to {int}") do |a, b, c, value|
  jarvis_setting("Demo Capital").update!(jarvis_field_name("#{a} #{b} #{c}") => value)
end

When("CapHive sets Demo Capital's Jarvis {word} {word} to {int}") do |a, b, value|
  jarvis_setting("Demo Capital").update!(jarvis_field_name("#{a} #{b}") => value)
end

When("Ravi ticks Jarvis for {string} in the admin entity form") do |firm|
  jarvis_sign_in_as(jarvis_user_named("Ravi"))
  jarvis_admin_form(firm)
  check("Enable Jarvis")
  jarvis_submit_admin
end

# "Sam saves Jarvis sessions per day 500 ..." — the label is not quoted in the feature text
When(/^(Ravi|Sam) saves Jarvis (lookups per session|lookups per minute|sessions per day|retention days) (\d+) for "([^"]+)" in the admin entity form$/) do |who, label, value, firm|
  jarvis_sign_in_as(jarvis_user_named(who))
  @jarvis_before = jarvis_setting(firm).reload.public_send(jarvis_field_name(label))
  jarvis_admin_form(firm)
  jarvis_fill_admin(jarvis_field_name(label), value)
  jarvis_submit_admin
end

When("Sam saves the admin entity form for {string} without touching Jarvis") do |firm|
  jarvis_sign_in_as(jarvis_user_named("Sam"))
  jarvis_admin_form(firm)
  jarvis_submit_admin
end

When("Meera opens her firm's Entity Settings") do
  visit(edit_entity_path(@user.entity))
end

When("Meera submits her firm's settings with Jarvis lookups per session {int} added") do |value|
  setting = jarvis_setting("Demo Capital")
  page.driver.submit(:patch, entity_path(@user.entity), entity: { entity_setting_attributes: { id: setting.id, jarvis_lookups_per_session: value } })
end

# ── Checks ──

Then("Jarvis is offered to Meera") do
  expect(JarvisSessionPolicy.new(jarvis_user_named("Meera"), JarvisSession).new?).to be(true)
end

Then("Jarvis is not offered to Meera") do
  user = jarvis_user_named("Meera")
  # "Login as" lives in the browser session, which the policy never sees here: carry it on the user as a request would
  user.support_user_id = @support_login_id
  expect(JarvisSessionPolicy.new(user, JarvisSession).new?).to be(false)
end

Then("Jarvis answers {int}") do |status|
  expect(@jarvis_status).to eq(status), "#{@jarvis_status}: #{@jarvis_json.inspect}"
end

Then("Jarvis answers {int} {string}") do |status, message|
  expect(@jarvis_status).to eq(status), "#{@jarvis_status}: #{@jarvis_json.inspect}"
  expect(@jarvis_json["error"].to_s).to include(message)
end

Then("no Jarvis session exists") do
  expect(JarvisSession.count).to eq(0)
end

Then("Meera has {int} open Jarvis session expiring in 15 minutes") do |count|
  open = JarvisSession.where(user_id: @user.id, status: "open")
  expect(open.count).to eq(count)
  expect(open.last.expires_at).to be_within(30.seconds).of(15.minutes.from_now)
end

Then("Meera has {int} open Jarvis session and {int} ended") do |open, ended|
  expect(JarvisSession.where(user_id: @user.id, status: "open").count).to eq(open)
  expect(JarvisSession.where(user_id: @user.id, status: "ended").count).to eq(ended)
end

Then("Meera has no open Jarvis session") do
  expect(JarvisSession.where(user_id: @user.id, status: "open")).to be_none
end

Then("the answer carries a token, the model and the system instruction") do
  expect(@jarvis_json["token"]).to eq("auth_tokens/tok-1")
  expect(@jarvis_json["id"]).to eq(jarvis_session_of(@user).id)
  expect(@jarvis_json["model"]).to eq(JarvisTokenService.live_model)
  expect(@jarvis_json["system_instruction"]).to include("Meera", "Demo Capital")
  expect(@jarvis_json["tools"].pluck("name")).to include("show_table")
  expect(@jarvis_json["limits"]).to eq("lookups_per_session" => 150, "lookups_per_minute" => 30)
end

Then("the token request asked for one use and a one-minute start window with the AUDIO model locked") do
  request = @jarvis_token_requests.last
  body = JSON.parse(request.body)
  setup = body.fetch("bidiGenerateContentSetup")
  expect(body["uses"]).to eq(1)
  expect(Time.zone.parse(body["newSessionExpireTime"])).to be_within(10.seconds).of(1.minute.from_now)
  expect(Time.zone.parse(body["expireTime"])).to be_within(10.seconds).of(30.minutes.from_now)
  expect(setup["model"]).to eq("models/#{JarvisTokenService.live_model}")
  expect(setup.dig("generationConfig", "responseModalities")).to eq(["AUDIO"])
  expect(setup).to have_key("sessionResumption")
  # hold-to-talk: without this locked in the token, Gemini never answered a spoken question
  expect(setup.dig("realtimeInputConfig", "automaticActivityDetection", "disabled")).to be(true)
end

Then("the Gemini key was sent only as a header") do
  request = @jarvis_token_requests.last
  expect(request.headers["X-Goog-Api-Key"]).to eq(JarvisSteps::KEY)
  expect(request.body).not_to include(JarvisSteps::KEY)
  expect(request.uri.to_s).not_to include(JarvisSteps::KEY)
end

Then("the answer carries a new token and no new session exists") do
  expect(@jarvis_json["token"]).to eq("auth_tokens/tok-2")
  expect(@jarvis_json["token"]).not_to eq(@jarvis_first_token)
  expect(JarvisSession.where(user_id: @user.id).count).to eq(1)
end

Then("the developers were told about the failure") do
  expect(ErrorReport).to have_received(:notify).with(instance_of(JarvisTokenService::Error), anything)
end

Then("Meera's open session still has a lookup limit of {int}") do |limit|
  expect(JarvisSession.where(user_id: @user.id, status: "open").last.lookup_limit).to eq(limit)
end

Then("Meera's open session has a lookup limit of {int} and a minute limit of {int}") do |lookups, minute|
  session = JarvisSession.where(user_id: @user.id, status: "open").last
  expect([session.lookup_limit, session.minute_limit]).to eq([lookups, minute])
end

Then("Arjun's session is still open") do
  expect(@other_session.reload).to be_open
end

Then("Jarvis is on for {string}") do |firm|
  expect(jarvis_firm(firm).reload.permissions.enable_jarvis?).to be(true)
end

Then("a {string} security event is recorded for {string}") do |kind, firm|
  event = SecurityEvent.where(kind:, entity_id: jarvis_firm(firm).id).order(:id).last
  expect(event).to be_present
  expect(event.actor&.first_name).to eq("Ravi")
  # The firm's admins are alerted (bell and email)
  expect(SecurityEventAlert.recipients(event).map(&:id)).to include(@user.id)
end

Then("the Jarvis allowance for {string} is {int} sessions a day, {int} lookups a session, {int} a minute, {int} days") do |firm, sessions, lookups, minute, days|
  allowance = JarvisLimits.for(jarvis_firm(firm).reload)
  expect(allowance.to_a).to eq([sessions, lookups, minute, days])
end

Then("Demo Capital's Jarvis {word} {word} {word} is {int}") do |a, b, c, value|
  expect(jarvis_setting("Demo Capital").reload.public_send(jarvis_field_name("#{a} #{b} #{c}"))).to eq(value)
end

Then("Demo Capital's Jarvis {word} {word} is {int}") do |a, b, value|
  expect(jarvis_setting("Demo Capital").reload.public_send(jarvis_field_name("#{a} #{b}"))).to eq(value)
end

Then("Demo Capital's Jarvis {word} {word} {word} is blank") do |a, b, c|
  expect(jarvis_setting("Demo Capital").reload.public_send(jarvis_field_name("#{a} #{b} #{c}"))).to be_nil
end

Then("Demo Capital's Jarvis {word} {word} is blank") do |a, b|
  expect(jarvis_setting("Demo Capital").reload.public_send(jarvis_field_name("#{a} #{b}"))).to be_nil
end

Then(/^Demo Capital's Jarvis (lookups per minute|retention days|sessions per day) is unchanged$/) do |label|
  expect(jarvis_setting("Demo Capital").reload.public_send(jarvis_field_name(label))).to eq(@jarvis_before)
end

Then("the audit trail of Demo Capital's settings shows Ravi changing {word} from {int} to {int}") do |attribute, from, to|
  audit = jarvis_setting("Demo Capital").audits.order(:id).detect { |a| a.audited_changes[attribute] == [from, to] }
  expect(audit).to be_present, "no audit row with #{attribute} #{from} -> #{to}"
  expect(audit.user&.first_name).to eq("Ravi")
end

Then("the save is refused with {string}") do |message|
  expect(@jarvis_page_text).to include(message)
end

Then("the change is refused with {string}") do |message|
  expect(@jarvis_page_text).to include(message)
end

Then("the admin entity form is saved") do
  expect(@jarvis_page_text).not_to include("Only super admins")
  expect(page).to have_no_css(".flashes .alert-danger, .flash-error, #error_explanation", wait: 0)
end

Then("no Jarvis allowance field is shown") do
  # The page itself now carries Meera's own Jarvis launcher (any page, § 9): the allowance fields are what must be absent
  expect(page).to have_no_css("form[action*='/entities/']", text: "Jarvis")
  expect(page).to have_no_css("[name*='jarvis']", visible: :all)
end

# E24
Given("Meera has reconnected Jarvis {int} times") do |count|
  count.times do
    jarvis_request(:post, "/jarvis_sessions/#{jarvis_session_of(@user).id}/reconnect")
    expect(@jarvis_status).to eq(200)
  end
end

Then("the Gemini token endpoint was called {int} times in all") do |count|
  expect(@jarvis_token_requests.size).to eq(count)
end

# ═══ Phase 2: lookups, result cache and answer table ═══

LATE_AMOUNTS = [11_000_000, 8_500_000, 6_200_000, 5_500_000, 4_000_000, 3_800_000, 3_000_000].freeze
LATE_NAMES = ["Anil Kulkarni", "Bhavna Shah", "Chetan Rao", "Deepa Menon", "Esha Kapoor", "Farhan Sheikh", "Gita Nair"].freeze

module JarvisLookupSteps
  def jarvis_fund(name, firm = "Demo Capital")
    Fund.find_by(name:, entity_id: jarvis_firm(firm).id) || FactoryBot.create(:fund, entity: jarvis_firm(firm), name:)
  end

  # One investor's remittance of a call, with the amount due set the way the call would have set it
  def jarvis_remittance(fund, call, investor_name, amount, status: "Pending")
    firm = fund.entity
    investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{investor_name} Family")
    investor = FactoryBot.create(:investor, entity: firm, investor_entity:, investor_name:)
    commitment = FactoryBot.create(:capital_commitment, fund:, entity: firm, investor:, folio_id: "F-#{investor_name.parameterize}-#{call.id}")
    remittance = FactoryBot.build(:capital_remittance, capital_call: call, fund:, entity: firm, investor:, capital_commitment: commitment,
                                                       status:, folio_id: commitment.folio_id)
    remittance.save!(validate: false)
    remittance.update_columns(call_amount_cents: amount * 100, collected_amount_cents: 0)
    remittance
  end

  def jarvis_call(fund, name)
    call = FactoryBot.build(:capital_call, fund:, entity: fund.entity, name:)
    call.save!(validate: false)
    call
  end

  # {fund2}, {call4}, {call5}, {fund3} in a scenario's JSON are the ids this scenario created
  def jarvis_fill(json)
    ids = { "fund2" => @fund2&.id, "call4" => @call4&.id, "call5" => @call5&.id, "fund3" => @fund3&.id,
            # the page-limit feature: Fund 1 and the other fund of its seed
            "fund_1" => @fund_one&.id, "fund_one" => @fund_other&.id,
            "today" => Time.zone.today, "last_month" => Time.zone.today - 30, "next_month" => Time.zone.today + 30 }
    ids.reduce(json) { |text, (key, id)| text.gsub("{#{key}}", id.to_s) }
  end

  def jarvis_json_post(path, body)
    page.driver.browser.process(:post, path, body.to_json, "CONTENT_TYPE" => "application/json", "HTTP_ACCEPT" => "application/json")
    @jarvis_status = jarvis_response.status
  end

  def jarvis_tool_call(session, call_ref, name, args, turn: 1, extra: {})
    jarvis_json_post("/jarvis_sessions/#{session.id}/tool_calls", { call_ref:, name:, turn_seq: turn, args: }.merge(extra))
  end

  def jarvis_for_model = @jarvis_json["for_model"]

  # SELECT statements run while the block runs, schema and transaction bookkeeping left out
  def jarvis_count_queries
    count = 0
    subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
      count += 1 if payload[:sql].to_s.match?(/\A\s*SELECT/i) && payload[:name] != "SCHEMA"
    end
    yield
    count
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
  end
end

World(JarvisLookupSteps)

After("@jarvis") { travel_back }

Given("Demo Capital has the fund {string} with the capital call {string} and {int} investors late") do |fund_name, call_name, count|
  @fund2 = jarvis_fund(fund_name)
  @call4 = jarvis_call(@fund2, call_name)
  count.times { |i| jarvis_remittance(@fund2, @call4, LATE_NAMES.fetch(i), LATE_AMOUNTS.fetch(i)) }
end

Given("Demo Capital's capital call {string} has {int} investors late") do |call_name, count|
  @call5 = jarvis_call(@fund2, call_name)
  count.times { |i| jarvis_remittance(@fund2, @call5, "Investor #{format('%02d', i)}", 100_000 + i) }
end

Given("{string} has the fund {string}") do |firm, fund_name|
  jarvis_enable!(firm)
  @fund3 = jarvis_fund(fund_name, firm)
end

When("Meera forwards tool call {string} as {string} for turn {int} with:") do |name, call_ref, turn, json|
  jarvis_tool_call(jarvis_session_of(@user), call_ref, name, JSON.parse(jarvis_fill(json)), turn:)
end

Then("{string} in the answer table opens their remittance") do |name|
  remittance = CapitalRemittance.where(capital_call_id: @call4.id).detect { |r| r.investor_name == name }
  link = Nokogiri::HTML(@jarvis_json["screen_html"].to_s).css("[data-jarvis-table] tbody a").find { |a| a.text.strip == name }
  expect(link&.[]("href")).to eq("/capital_remittances/#{remittance.id}")
end

When("Meera forwards tool call {string} as {string} for turn {int} with extra fields:") do |name, call_ref, turn, table|
  extra = table.rows_hash
  jarvis_tool_call(jarvis_session_of(@user), call_ref, name, {}, turn:, extra:)
end

When("Meera forwards a lookup to Arjun's session") do
  jarvis_tool_call(@other_session, "x1", "list_funds", {})
end

When("Omar forwards a lookup to Meera's session") do
  meera_session = jarvis_session_of(@user)
  jarvis_sign_in_as(jarvis_user_named("Omar"))
  jarvis_tool_call(meera_session, "x1", "list_funds", {})
end

When("Meera forwards a lookup to her session") do
  jarvis_tool_call(jarvis_session_of(@user), "x1", "list_funds", {})
end

When("Meera forwards the same tool call {string} again") do |call_ref|
  jarvis_tool_call(jarvis_session_of(@user), call_ref, "list_capital_remittances", JSON.parse(jarvis_fill('{"query": {"capital_call_id_eq": {call4}}, "limit": 100}')))
end

Given("Meera's session has made {int} lookups") do |count|
  jarvis_session_of(@user).update_columns(lookups_count: count)
end

Given("Meera made {int} lookups in the last minute") do |count|
  now = Time.current.to_f
  count.times { |i| JarvisLimits.redis.zadd("jarvis:lookups:#{@user.id}", now - i, "seed-#{i}") }
end

When("{int} seconds pass") do |seconds|
  travel_to(Time.current + seconds)
end

Given("Meera's session started with a lookup limit of {int}") do |limit|
  jarvis_session_of(@user).update_columns(lookup_limit: limit)
end

When("Meera starts a new Jarvis session") { jarvis_start! }

Given("the list tool will raise") do
  allow_any_instance_of(FundAssistantDataManager).to receive(:list_capital_remittances).and_raise(StandardError, "boom")
end

Then("the answer holds {int} rows for the model") do |count|
  expect(jarvis_for_model["data"].size).to eq(count)
end

Then("the lookup {string} is recorded as {string} with {int} rows") do |call_ref, outcome, rows|
  lookup = JarvisLookup.find_by!(call_ref:)
  expect([lookup.outcome, lookup.row_count.to_i]).to eq([outcome, rows])
  expect(lookup.entity_id).to eq(@user.entity_id)
  expect(lookup.user_id).to eq(@user.id)
end

Then("the lookup {string} is recorded as {string}") do |call_ref, outcome|
  expect(JarvisLookup.find_by!(call_ref:).outcome).to eq(outcome)
end

Then("the lookup {string} recorded the figure {int}") do |call_ref, figure|
  expect(JarvisLookup.find_by!(call_ref:).figures).to include(figure.to_f)
end

Then("the lookup {string} is kept for the table") do |call_ref|
  entry = JarvisResultCache.read(jarvis_session_of(@user), call_ref)
  expect(entry["rows"].size).to be <= 50
  expect(JarvisLimits.redis.ttl(JarvisResultCache.key(jarvis_session_of(@user), call_ref))).to be_between(1, 15.minutes.to_i)
end

Then("no lookup was kept for the table") do
  expect(JarvisLimits.redis.keys("jarvis:result:*")).to be_empty
end

Then("the tool answered once for {string} and the session counts {int} lookup(s)") do |call_ref, count|
  expect(JarvisLookup.where(call_ref:).count).to eq(1)
  expect(jarvis_session_of(@user).lookups_count).to eq(count)
end

Then("the lookup of {int} more rows costs no more queries") do |extra|
  session = jarvis_session_of(@user)
  args = JSON.parse(jarvis_fill('{"query": {"capital_call_id_eq": {call4}}, "limit": 100}'))
  few = jarvis_count_queries { jarvis_tool_call(session, "q1", "list_capital_remittances", args) }
  extra.times { |i| jarvis_remittance(@fund2, @call4, "Extra #{i}", 1_000 + i) }
  many = jarvis_count_queries { jarvis_tool_call(session, "q2", "list_capital_remittances", args) }
  expect(many).to eq(few)
end

Then("the answer for the model says {string}") do |text|
  expect(jarvis_for_model.to_s).to include(text)
end

Then("the answer has no screen") do
  expect(@jarvis_json).not_to have_key("screen_html")
end

Then("the screen shows the header {string}") do |text|
  expect(@jarvis_json["screen_html"]).to include(text)
end

Then("the screen shows {string}") do |text|
  expect(CGI.unescapeHTML(@jarvis_json["screen_html"])).to include(text)
end

Then("the screen does not show {string}") do |text|
  expect(CGI.unescapeHTML(@jarvis_json["screen_html"])).not_to include(text)
end

Then("the screen has {int} table rows") do |count|
  expect(Nokogiri::HTML5.fragment(@jarvis_json["screen_html"]).css("tbody tr").size).to eq(count)
end

Then("the screen has no heading {string}") do |label|
  expect(Nokogiri::HTML5.fragment(@jarvis_json["screen_html"]).css("th").map(&:text)).not_to include(label)
end

Given("the lookup {string} has expired from the cache") do |call_ref|
  JarvisLimits.redis.del(JarvisResultCache.key(jarvis_session_of(@user), call_ref))
end

Then("no lookup rows exist") { expect(JarvisLookup.count).to eq(0) }

Then("the instruction does not mention {string}") do |text|
  expect(@jarvis_json["system_instruction"]).not_to include(text)
end

Then("the lookups of Meera's session belong to Meera and Demo Capital") do
  expect(JarvisLookup.distinct.pluck(:user_id, :entity_id)).to eq([[@user.id, @user.entity_id]])
end

Then("the screen shows the due amounts total of {string}") do |amount|
  text = CGI.unescapeHTML(@jarvis_json["screen_html"])
  total = Nokogiri::HTML5.fragment(@jarvis_json["screen_html"]).css("tfoot td").map(&:text).last
  expect(BigDecimal(total.gsub(/[^\d.]/, ""))).to eq(BigDecimal(amount)), text
end

When("Meera starts Jarvis with the page {string}") do |path|
  jarvis_start!(page_path: path)
end

# ═══ Phase 3: turn records and retention ═══

Given("Meera's turn {int} had the lookups {string} and {string} totalling {float} crore") do |turn, first, second, crore|
  session = jarvis_session_of(@user)
  [first, second].each do |ref|
    JarvisLookup.create!(jarvis_session: session, entity_id: session.entity_id, user_id: session.user_id, turn_seq: turn, call_ref: ref,
                         tool_name: "list_capital_remittances", outcome: "ok", row_count: 7, figures: [7.0, crore * 10_000_000])
  end
end

When("the browser reports turn {int} heard {string} and spoken {string} taking {int} ms to the first word") do |turn, heard, spoken, ms|
  jarvis_json_post("/jarvis_sessions/#{jarvis_session_of(@user).id}/turns",
                   { turn_seq: turn, heard_text: heard, spoken_text: spoken, first_word_ms: ms, total_ms: ms + 3000 })
end

When("the browser reports turn {int} heard {string} and spoken {string} claiming the lookups {string}") do |turn, heard, spoken, refs|
  jarvis_json_post("/jarvis_sessions/#{jarvis_session_of(@user).id}/turns",
                   { turn_seq: turn, heard_text: heard, spoken_text: spoken, lookups: refs.split(", "), entity_id: 999_999 })
end

Then("Meera's turn {int} is stored with the figure check {string}, first word {word} ms and {int} lookups") do |turn, check, first_word, count|
  record = JarvisTurn.find_by!(jarvis_session_id: jarvis_session_of(@user).id, turn_seq: turn)
  expect(record.figure_check).to eq(check)
  expect(record.first_word_ms).to eq(first_word == "nil" ? nil : first_word.to_i)
  expect(record.lookups.count).to eq(count)
  expect(record.entity_id).to eq(@user.entity_id)
end

Then("the stored turn says heard {string}") do |heard|
  expect(JarvisTurn.last.heard_text).to eq(heard)
end

Then("no lookup {string} exists") { |ref| expect(JarvisLookup.where(call_ref: ref)).to be_none }

Then("Meera has {int} turn record") { |count| expect(JarvisTurn.where(user_id: @user.id).count).to eq(count) }

def jarvis_old_turn(session, days, seq)
  turn = JarvisTurn.create!(jarvis_session: session, entity_id: session.entity_id, user_id: session.user_id, turn_seq: seq)
  turn.update_columns(created_at: days.days.ago)
  lookup = JarvisLookup.create!(jarvis_session: session, entity_id: session.entity_id, user_id: session.user_id, turn_seq: seq,
                                call_ref: "old-#{seq}", tool_name: "list_funds", outcome: "ok")
  lookup.update_columns(created_at: days.days.ago)
end

Given("Meera has a turn and a lookup 91 days old and a turn and a lookup 89 days old") do
  jarvis_old_turn(jarvis_session_of(@user), 91, 91)
  jarvis_old_turn(jarvis_session_of(@user), 89, 89)
end

Given("Demo Capital and Other Capital each have a turn 45 days old") do
  jarvis_old_turn(jarvis_session_of(@user), 45, 45)
  jarvis_old_turn(@other_session, 45, 45)
end

When("the Jarvis retention job runs") { JarvisRetentionJob.perform_now }

Then("Meera's old records of 91 days are gone and those of 89 days are kept") do
  expect(JarvisTurn.where(turn_seq: 91)).to be_none
  expect(JarvisLookup.where(call_ref: "old-91")).to be_none
  expect(JarvisTurn.where(turn_seq: 89).count).to eq(1)
  expect(JarvisLookup.where(call_ref: "old-89").count).to eq(1)
end

Then("Demo Capital's 45-day-old turn is gone and Other Capital's is kept") do
  expect(JarvisTurn.where(entity_id: jarvis_firm("Demo Capital").id, turn_seq: 45)).to be_none
  expect(JarvisTurn.where(entity_id: jarvis_firm("Other Capital").id, turn_seq: 45).count).to eq(1)
end

# CFO review B4 / B7 — screen actions are recorded without costing a slot; argument problems name the fix
Then("the lookup {string} is recorded as {string} with the reason {string}") do |call_ref, outcome, reason|
  lookup = JarvisLookup.find_by!(call_ref:)
  expect([lookup.outcome, lookup.reason]).to eq([outcome, reason])
end

Then("the lookup {string} is recorded as the screen action {string}") do |call_ref, tool|
  lookup = JarvisLookup.find_by!(call_ref:)
  expect(lookup.tool_name).to eq(tool)
  expect(lookup).to be_screen_action
end

Then("the answer for the model does not say {string}") do |text|
  expect(jarvis_for_model.to_s).not_to include(text)
end

Then("the answer for the model has no spoken total of {string}") do |column|
  expect(jarvis_for_model.dig("summary", "totals").to_h).not_to have_key(column)
end
