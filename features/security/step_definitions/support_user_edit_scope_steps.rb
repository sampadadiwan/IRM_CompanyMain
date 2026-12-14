# Steps for the PE1 / PE2 / LA2 scenarios of docs/security/privilege_login_as_signed_links_fixes.md:
#   features/security/support_user_edit_scope.feature   (PE1 — who support may open and edit)
#   features/auth/login/two_factor_method_reset.feature        (PE2 — who support may reset two-factor for)
#   features/security/admin_users_super_only.feature      (LA2 — the admin panel's write actions are super-only)
#
# People and firms come from the two-factor cast (TwoFactorRequiredWorld in two_factor_required_steps.rb:
# tfa_user, tfa_firm, tfa_session). Reused from there: "may Login as users of", "is switched into",
# "has set up the authenticator app", "the people … exist", "is signed in on the website with their code",
# "has a website session", "posts Login as for", "I open the user page of", "I see no … button",
# "the direct request is refused with", "has two-factor on with the … method".
# Reused from login_as_targets_steps.rb: "I open the admin page of user".

module SupportEditScopeWorld
  # tfa_session, guarded for a scenario that already signed the same person in through the browser: a
  # code used in this 30-second step is refused the second time (TOTP anti-replay, consumed_timestep),
  # and the Background freezes the clock, so move to the next step before the direct session signs in
  def ses_session(name)
    # tfa_session moves past a code the browser sign-in already used (one-time codes)
    tfa_session(name)
  end

  # Sends one hand-crafted request from `actor`'s signed-in session; "the direct request is refused
  # with" reads the answer from @tfa_last_session
  def ses_direct(actor, verb, path, params = {})
    session = ses_session(actor)
    session.public_send(verb, path, params:)
    @tfa_last_session = session
  end

  # The path of the page the browser is on, e.g. /users/12 or /admin/users/12
  def ses_current_path
    URI(page.current_url).path
  end
end
World(SupportEditScopeWorld)

# ── State ─────────────────────────────────────────────────────────────────────

# PE1-X1 — the doc's worked example: a user with no phone, so the edit form would accept a new one
Given("{string} has no phone number on file") do |name|
  # Raw columns: the fixture state, not a user edit (the phone-change check guards edits)
  tfa_user(name).update_columns(phone: nil, call_code: nil, whatsapp_enabled: false)
end

# LA2-X3 — a GP firm's LP stakeholder with one access grant still waiting for approval
Given("{string} has the LP {string} with a pending access for {string}") do |gp_firm, lp_firm, email|
  gp = tfa_firm(gp_firm)
  lp = tfa_firm(lp_firm)
  # The stakeholder record in the GP's firm, linked to the LP's own firm
  @ses_investor = FactoryBot.create(:investor, entity_id: gp.id, investor_entity_id: lp.id, investor_name: lp_firm,
                                               primary_email: lp.primary_email, category: "LP")
  # The grant a support user would approve from Admin › Investor Accesses
  @ses_pending_access = InvestorAccess.create!(entity_id: gp.id, investor: @ses_investor, email:, first_name: "Pending",
                                               last_name: "Contact", approved: false)
end

# ── Browser (the real screens) ───────────────────────────────────────────────

# PE1-X1 — the browser asks for a user page the policy refuses; it lands on the dashboard instead
When("I try to open the user page of {string}") do |name|
  # A dashboard request still in flight could overwrite the session cookie and drop the flash
  wait_for_page_to_settle
  visit user_path(tfa_user(name))
end

# PE1-H1 / LA2-H1 — the Edit link of the user page or the admin page the browser is on
When("I press the Edit link on this page") do
  # The record's own edit link: <page path>/edit (users/show and admin/users/show both draw one)
  find("a[href='#{ses_current_path}/edit']", match: :first).click
  # The edit form is up once its first-name field is
  expect(page).to have_field("user_first_name", wait: 10)
end

# PE1-H1 / LA2-H1 — the app's form submits "Save", the admin form "Update User"
When("I save the first name {string} on the edit form") do |first_name|
  fill_in("user_first_name", with: first_name)
  # The submit button of the form that holds the field, whatever its label
  find_field("user_first_name").ancestor("form").find("input[type=submit], button[type=submit]", match: :first).click
end

# PE1-X3 / LA2-X1 — UserPolicy#update? (users/show) or #admin_update? (admin/users/show) drew no Edit link
Then("the page offers no Edit link") do
  # The page has loaded (the open step waited for it); the record's edit link is simply absent
  expect(page).to have_no_css("a[href='#{ses_current_path}/edit']")
end

# LA2-H1 — UserDashboard::FORM_ATTRIBUTES_EDIT: no password or firm on the admin edit form; roles stay
Then("the admin edit form offers Roles but no Password or Entity field") do
  # The fields Administrate would draw for them (String, BelongsTo) are gone
  expect(page).to have_no_field("user_password")
  expect(page).to have_no_field("user_password_confirmation")
  expect(page).to have_no_css("#user_entity_id")
  # Roles (HasMany select) stays for super users — decided 2026-12-11
  expect(page).to have_css("#user_role_ids")
  # The fields left on the form are still there
  expect(page).to have_field("user_last_name")
  expect(page).to have_field("user_email")
end

# ── Direct requests (refusals) ───────────────────────────────────────────────

# PE1-X1 — the doc's worked example: a phone number (and WhatsApp) added to a user with none
When("{string} sends the phone number {string} with WhatsApp on for {string}") do |actor, phone, target|
  ses_direct(actor, :patch, "/users/#{tfa_user(target).id}",
             { user: { phone:, call_code: "91", whatsapp_enabled: "1" } })
end

# PE1-X2 / PE1-X3 — the smallest edit the app's user form allows
When("{string} sends a new first name {string} for {string}") do |actor, first_name, target|
  ses_direct(actor, :patch, "/users/#{tfa_user(target).id}", { user: { first_name: } })
end

# PE2-X1 / PE2-X2 — the Reset 2FA Method popup's request, hand-crafted
When("{string} posts a two-factor reset for {string}") do |actor, target|
  ses_direct(actor, :post, "/users/#{tfa_user(target).id}/reset_two_factor", { message: "Please set it up again" })
end

# LA2-X1 — the admin edit form opened by URL, not through the (absent) Edit link
When("{string} opens the admin edit form of {string} directly") do |actor, target|
  ses_direct(actor, :get, "/admin/users/#{tfa_user(target).id}/edit")
end

# LA2-X1 — the doc's worked example: a new password set from the admin panel
When("{string} sends a new password {string} for {string} in the admin panel") do |actor, password, target|
  ses_direct(actor, :patch, "/admin/users/#{tfa_user(target).id}",
             { user: { password:, password_confirmation: password } })
end

# LA2-X2 — a role added through the admin form's Roles field (role_ids)
When("{string} sends the role {string} for {string} in the admin panel") do |actor, role_name, target|
  # The global role row the admin form's Roles select lists
  role = Role.find_by(name: role_name, resource_type: nil) || Role.create!(name: role_name)
  user = tfa_user(target)
  # The roles the user already holds, plus the new one, as the multi-select would post them
  ses_direct(actor, :patch, "/admin/users/#{user.id}", { user: { role_ids: ["", *user.role_ids, role.id] } })
end

# LA2-X3 — a new, already-approved investor access posted to /admin/investor_accesses
When("{string} creates an approved access for {string} on the LP in the admin panel") do |actor, email|
  ses_direct(actor, :post, "/admin/investor_accesses",
             { investor_access: { entity_id: @ses_investor.entity_id, investor_id: @ses_investor.id, email:,
                                  approved: "1" } })
end

# LA2-X3 — the pending grant approved through the admin edit form
When("{string} approves the pending access in the admin panel") do |actor|
  ses_direct(actor, :patch, "/admin/investor_accesses/#{@ses_pending_access.id}", { investor_access: { approved: "1" } })
end

# ── Outcomes ──────────────────────────────────────────────────────────────────

# PE1-X2 — Login as really started: the session is the client's, with the support user recorded on it
Then("the session of {string} is acting as {string}") do |actor, target|
  session = tfa_session(actor)
  # UsersController#login_as keeps the real actor here (WithAuthentication: an acting session)
  expect(session.session[:support_user_id]).to eq(tfa_user(actor).id)
  # Warden's signed-in user is now the client ([[id], salt])
  expect(session.session["warden.user.user.key"]&.first).to eq([tfa_user(target).id])
end

Then("the first name of {string} is {string}") do |name, first_name|
  expect(User.find(tfa_user(name).id).first_name).to eq(first_name)
end

# PE1-X1 — nothing was written: still no number, and WhatsApp still off
Then("{string} still has no phone number and WhatsApp off") do |name|
  user = User.find(tfa_user(name).id)
  expect(user.phone).to be_blank
  expect(user.call_code).to be_blank
  expect(user.whatsapp_enabled).to be(false)
end

# LA2-X1 — the old password still works; the one support sent does not
Then("the password of {string} is still {string}") do |name, password|
  user = User.find(tfa_user(name).id)
  expect(user.valid_password?(password)).to be(true)
end

# LA2-X2 — read from the DB, not the roles cache of the memoised cast member
Then("{string} does not hold the {string} role") do |name, role_name|
  expect(User.find(tfa_user(name).id).has_role?(role_name.to_sym)).to be(false)
end

# LA2-X3
Then("no investor access for {string} exists") do |email|
  expect(InvestorAccess.where(email:)).to be_none
end

Then("the pending access is still not approved") do
  expect(@ses_pending_access.reload.approved).to be(false)
end
