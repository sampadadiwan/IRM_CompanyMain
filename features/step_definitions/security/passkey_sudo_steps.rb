# frozen_string_literal: true

# Steps for features/security/passkey_sudo_window.feature. Everything runs through ActionDispatch::Integration::Session (a real
# cookie session, so the challenge and the window live in the real encrypted session). Setup reuses the Outbox/passkey helpers
# (outbox_user, outbox_firm, passkey_given, passkey_client, outbox_support_session).
module PasskeySudoWorld
  # :turbo is what Turbo sends, so a page without a stream view falls back to html
  ACCEPT = { turbo: "text/vnd.turbo-stream.html, text/html, application/xhtml+xml", html: "text/html", json: "application/json" }.freeze

  def sudo_priya = User.find(@outbox_users.fetch("Priya").id)

  # Priya's browser: one signed-in session, kept for the whole scenario so the window sticks to it
  def sudo_session
    @sudo_session ||= ActionDispatch::Integration::Session.new(Rails.application).tap { |s| integration_sign_in(s, sudo_priya) }
  end

  # One request; the answer is kept for the Then steps. A "prompt" is anything that carries the passkey confirm UI or JSON refusal.
  def sudo_call(verb, path, params: {}, accept: :turbo, session: sudo_session, headers: {})
    session.process(verb, path, params:, headers: { "Accept" => ACCEPT.fetch(accept) }.merge(headers))
    @sudo_status = session.response.status
    @sudo_body = session.response.body
    @sudo_last_held = @sudo_body.include?("passkey_sudo_modal") || @sudo_body.include?("passkey_required")
    @sudo_prompts = (@sudo_prompts || 0) + 1 if @sudo_last_held
  end

  # The ceremony as the browser runs it: ask for a fresh challenge, let the authenticator sign it
  # allowed: a browser only signs for ids the options list; a thief's own authenticator is offered its own id instead
  def sudo_signed_assertion(client: passkey_client(sudo_priya), allowed: nil)
    sudo_call(:get, "/passkey_sudo/options", accept: :json)
    options = JSON.parse(@sudo_body)
    @sudo_assertion = client.get(challenge: options.fetch("challenge"), allow_credentials: allowed || options["allowCredentials"].pluck("id"), user_verified: true).to_json
  end

  def sudo_send_assertion(assertion = @sudo_assertion, session: sudo_session)
    # the prompt's JS sends the page token as a header (only checked when form tokens are switched on)
    sudo_call(:post, "/passkey_sudo", params: { assertion: }, accept: :json, session:, headers: @sudo_csrf ? { "X-CSRF-Token" => @sudo_csrf } : {})
  end

  def sudo_events(kind) = SecurityEvent.where(kind:, user_id: sudo_priya.id)

  # details is rich text, so notes are matched by their plain text (a test database holds a handful)
  def sudo_notes(text) = Note.all.select { |n| n.details.to_plain_text == text }

  def sudo_note(text) = sudo_notes(text).first || raise("no note #{text}")

  def sudo_approval(title) = Approval.find_by!(title:)
end

World(PasskeySudoWorld)
World(ActiveSupport::Testing::TimeHelpers)

After { travel_back }

# ── Setup ──

Given("Priya is an employee of Demo Capital who can delete notes and approve approvals") do
  user = outbox_user("Priya Nair", roles: %w[company_admin employee approver])
  user.entity.permissions.set(:enable_investors)
  user.entity.permissions.set(:enable_approvals)
  user.entity.save!(validate: false)
end

Given("Ravi is an employee of Demo Capital with a passkey {string}") do |nickname|
  ravi = outbox_user("Ravi Rao")
  passkey_given(User.find(ravi.id), nickname)
end

Given("Priya has a note {string} and another {string}") do |first, second|
  investor = outbox_investor("Sample Investor")
  [first, second].each { |text| Note.create!(owner: investor, entity_id: investor.entity_id, user: sudo_priya, details: text) }
end

Given("an approval {string} waits for Priya") do |title|
  FactoryBot.create(:approval, entity: sudo_priya.entity, title:, due_date: Time.zone.today + 7.days)
end

Given("Demo Capital has the passkey confirmation switch {word}") do |state|
  entity = Entity.find_by!(name: "Demo Capital")
  state == "on" ? entity.permissions.set(:enable_passkey_sudo) : entity.permissions.unset(:enable_passkey_sudo)
  entity.save!(validate: false)
end

# Signed in first (the session exists), then two-factor is switched on, as the Outbox steps do
Given("Priya has two-factor with an authenticator app") do
  sudo_session
  sudo_priya.update_columns(two_factor_enabled: true, two_factor_mode: "authenticator", otp_secret: User.generate_otp_secret)
end

Given("Priya has a favorite {string}") do |title|
  Favorite.create!(user: sudo_priya, entity_id: sudo_priya.entity_id, title:, url: "/notes")
end

Given("support is signed in as Priya") { @support_session = outbox_support_session(sudo_priya) }

# ── Actions ──

When("Priya deletes the note {string}") { |text| sudo_call(:delete, "/notes/#{sudo_note(text).id}") }

When("Priya deletes the note {string} asking for JSON") { |text| sudo_call(:delete, "/notes/#{sudo_note(text).id}", accept: :json) }

When("Priya approves the approval {string}") { |title| sudo_call(:patch, "/approvals/#{sudo_approval(title).id}/approve", accept: :html) }

When("support deletes the note {string}") { |text| sudo_call(:delete, "/notes/#{sudo_note(text).id}", session: @support_session) }

When("support asks for a passkey challenge") { sudo_call(:get, "/passkey_sudo/options", accept: :json, session: @support_session) }

When("support sends a passkey confirmation") { sudo_send_assertion("{}", session: @support_session) }

# The page's own CSRF token travels with the click (needed once form tokens are checked), as a real page's JS or form does
When("Priya deletes the note {string} from a page without Turbo") do |text|
  token = nil
  ["/approvals", "/notes", "/"].each do |page_path| # the first page Priya can open that carries a token
    sudo_call(:get, page_path, accept: :html)
    token = Nokogiri::HTML(@sudo_body).at_css("meta[name=csrf-token]")&.[]("content")
    break if token.present?
  end
  raise "no page with a CSRF token" if token.blank?

  @sudo_csrf = token

  sudo_call(:delete, "/notes/#{sudo_note(text).id}", accept: :html, headers: { "X-CSRF-Token" => token })
end

# A real token (minted the way the app does): authenticated by token alone, so the passkey gate must stand aside
When("an API client with a real token deletes the note {string}") do |text|
  _record, access = ApiToken.mint!(user: sudo_priya, name: "Script")
  client = ActionDispatch::Integration::Session.new(Rails.application) # no cookie
  sudo_call(:delete, "/notes/#{sudo_note(text).id}", accept: :json, session: client, headers: { "Authorization" => "Bearer #{access}" })
end

# A made-up token is refused outright by authentication: nothing deleted, no prompt involved
When("an API client with a made-up token deletes the note {string}") do |text|
  client = ActionDispatch::Integration::Session.new(Rails.application)
  sudo_call(:delete, "/notes/#{sudo_note(text).id}", accept: :json, session: client, headers: { "Authorization" => "Bearer not-a-real-token" })
end

# The browser's side of the prompt: read the hidden replay form from the held page and submit it as the page would
# (a POST carrying _method for DELETE/PATCH, the held fields and the form's own CSRF token).
When("Priya confirms and the page re-sends the held request") do
  form = Nokogiri::HTML(@sudo_body).at_css("form#passkey_sudo_replay")
  raise "no replay form in the prompt" unless form

  fields = form.css("input[name]").to_h { |input| [input["name"], input["value"]] }
  sudo_signed_assertion
  sudo_send_assertion
  expect(@sudo_status).to eq(200)
  sudo_call(:post, form["action"], params: fields, accept: :html)
end

# The test environment switches CSRF checking off; the replay form's token must be right in the real app, so turn it on here
Given("form tokens are checked as in production") do
  sudo_session # signed in first: the sign-in form post would itself need a token
  @csrf_was = ActionController::Base.allow_forgery_protection
  ActionController::Base.allow_forgery_protection = true
end

After { ActionController::Base.allow_forgery_protection = @csrf_was unless @csrf_was.nil? }

# Walks every routed DELETE and approve/delete/reject/purge-named action of the app's own controllers, calls each as a firm admin with
# no window open, and collects the ones that did not come back with the passkey prompt: a new action must be gated or exempted.
When("Priya calls every routed delete, reject, purge and approve action") do
  prefix = /\A(destroy|delete|approve|unapprove|reject|purge)/
  @sudo_ungated = []
  Rails.application.routes.routes.each do |route|
    verb = route.verb.to_s
    controller = route.defaults[:controller].to_s
    action = route.defaults[:action].to_s
    next if verb.blank? || verb == "GET" || controller.blank? || !(verb == "DELETE" || action.match?(prefix))
    next if WithPasskeySudo::PASSKEY_SUDO_EXEMPT.include?(controller) || controller.end_with?("sessions") || controller == "users/registrations" || controller.start_with?("devise", "rails/", "active_storage", "action_mailbox", "administrate", "admin/")

    klass = "#{controller.camelize}Controller".safe_constantize
    next unless klass && klass < ApplicationController && klass.action_methods.include?(action) # a route to a missing action is a 404, not a gap

    path = route.path.spec.to_s.sub("(.:format)", "").gsub(/:\w+/, "1")
    sudo_call(verb.downcase.to_sym, path, accept: :html)
    session_location = sudo_session.response.headers["Location"]
    @sudo_ungated << "#{verb} #{path} (#{controller}##{action}) -> #{@sudo_status} #{session_location}" unless @sudo_status == 403 && @sudo_body.include?("passkey_sudo_modal")
  end
end

Then("every one of them was held for a passkey") { expect(@sudo_ungated).to be_empty, "not held:\n#{@sudo_ungated.join("\n")}" }

Then("the note {string} is gone and the answer is a success") do |text|
  expect(@sudo_status).to be_between(200, 399)
  expect(sudo_notes(text)).to be_empty
end

Then("the answer is a refusal to sign in") { expect(@sudo_status).to eq(401) }

When("Priya confirms with her passkey") do
  sudo_signed_assertion
  sudo_send_assertion
end

When("Priya asks for a challenge and signs it") { sudo_signed_assertion }

When("Priya asks for a challenge and Ravi's authenticator signs it") do
  ravi = User.find(@outbox_users.fetch("Ravi").id)
  sudo_signed_assertion(client: passkey_client(ravi), allowed: ravi.webauthn_credentials.pluck(:external_id))
end

When("Priya sends the signed answer") { sudo_send_assertion }

# The same bytes a thief could have recorded: the server already used up that challenge
When("Priya sends the same signed answer again") { sudo_send_assertion }

When("Priya posts an assertion signed by an unregistered authenticator") { sudo_send_assertion("{\"id\":\"unknown\",\"type\":\"public-key\"}") }

When("Priya ends the confirmation now") { sudo_call(:delete, "/passkey_sudo", accept: :html) }

# Moves the clock forward for the whole scenario (travel_back runs After)
When("{int} minutes go by on the clock") { |minutes| travel minutes.minutes }

When("Priya removes the favorite {string}") { |title| sudo_call(:delete, "/favorites/#{Favorite.find_by!(title:).id}", accept: :html) }

When("Priya opens the notes list") { sudo_call(:get, "/notes", accept: :html) }

# the app signs out with PUT (Devise sign_out_via), not DELETE
When("Priya signs out") { sudo_call(:put, "/users/sign_out", accept: :html) }

When("Priya runs the bulk action {string} on documents") do |action|
  sudo_call(:post, "/documents/bulk_actions", params: { bulk_action: action, q: {} })
end

# ── Outcomes ──

Then("the passkey check refuses the request") { expect(@sudo_status).to eq(403), "status #{@sudo_status}: #{@sudo_body.to_s.first(300)}" }

Then("the confirmation is accepted") { expect([@sudo_status, JSON.parse(@sudo_body)["ok"]]).to eq([200, true]) }

Then("the confirmation is refused") { expect(@sudo_status).to eq(422), "status #{@sudo_status}: #{@sudo_body.to_s.first(300)}" }

# For scenarios that also make a held request earlier: only the latest answer is looked at
Then("the last request was not held for a passkey") { expect(@sudo_last_held).to be(false) }

Then("no passkey prompt was shown") { expect(@sudo_prompts.to_i).to eq(0) }

Then("the prompt says {string}") { |text| expect(CGI.unescapeHTML(@sudo_body)).to include(text) }

Then("the prompt has no confirm button") { expect(@sudo_body).not_to include("Confirm with passkey") }

# The hidden replay form carries the original verb and path, so the browser can re-send the very same request
Then("the prompt re-sends the delete of the note {string}") do |text|
  expect(@sudo_body).to include(%(action="/notes/#{sudo_note(text).id}"))
  expect(@sudo_body).to match(/name="_method"[^>]*value="delete"|value="delete"[^>]*name="_method"/)
end

Then("the answer is the error {string}") { |code| expect(JSON.parse(@sudo_body)["error"]).to eq(code) }

Then("the note {string} is gone") { |text| expect(sudo_notes(text)).to be_empty }

Then("the note {string} is still there") { |text| expect(sudo_notes(text)).not_to be_empty }

Then("the approval {string} is approved") { |title| expect(sudo_approval(title)).to be_approved }

Then("the favorite {string} is gone") { |title| expect(Favorite.where(title:)).not_to exist }

Then("Priya has a {string} security event") { |kind| expect(sudo_events(kind)).to exist }

Then("Priya has no {string} security event") { |kind| expect(sudo_events(kind)).not_to exist }

Then("the passkey {string} shows as used just now") do |nickname|
  expect(sudo_priya.webauthn_credentials.find_by!(nickname:).last_used_at).to be_within(1.minute).of(Time.current)
end

# The window lives under these session keys; none means no window was ever opened
Then("Priya's session holds no passkey confirmation") do
  keys = sudo_session.request.session.to_h.keys & [PasskeySudo::UNTIL_KEY, PasskeySudo::USER_KEY, PasskeySudo::CREDENTIAL_KEY]
  expect(keys).to be_empty
end

# ── Approvals made through an update (document Approve button, investor access Approved box) ──

Given("a document {string} waits for approval") do |name|
  firm = sudo_priya.entity
  maker = outbox_user("Dev Maker") # someone else prepared it: the app does not let a person approve their own document
  FactoryBot.create(:document, entity: firm, user: maker, name:, folder: firm.folders.first || Folder.first, approved: false).update_columns(from_template_id: 1) # a generated document: only those wait for approval
end

Given("a stakeholder user {string} is waiting for access") do |email|
  investor = outbox_investor("Sample Investor")
  FactoryBot.create(:investor_access, entity: investor.entity, investor:, email:, approved: false)
end

# What the document page's Approve button posts: the same update, carrying document[approved]
When("Priya clicks Approve on the document {string}") do |name|
  document = Document.find_by!(name:)
  sudo_call(:patch, "/documents/#{document.id}", params: { document: { approved: true, approved_by_id: sudo_priya.id } })
end

# A save that leaves the approved flag as it is (an ordinary edit)
When("Priya saves the document {string} with its name unchanged") do |name|
  document = Document.find_by!(name:)
  sudo_call(:patch, "/documents/#{document.id}", params: { document: { name: document.name, approved: document.approved } }, accept: :html)
end

When("Priya ticks Approved on the stakeholder user {string}") do |email|
  access = InvestorAccess.find_by!(email:)
  sudo_call(:patch, "/investor_accesses/#{access.id}", params: { investor_access: { approved: "1" } })
end

Then("the document {string} is approved") { |name| expect(Document.find_by!(name:)).to be_approved }

Then("the document {string} is not approved") { |name| expect(Document.find_by!(name:)).not_to be_approved }

Then("the stakeholder user {string} is not approved") { |email| expect(InvestorAccess.find_by!(email:)).not_to be_approved }
