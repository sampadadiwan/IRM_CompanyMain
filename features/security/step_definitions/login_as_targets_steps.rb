# Steps for features/security/login_as_targets.feature (LA1, LA3, PE3 —
# docs/security/privilege_login_as_signed_links_fixes.md).
#
# People and firms come from the two-factor cast (TwoFactorRequiredWorld: tfa_user, tfa_firm,
# tfa_session). Reused from two_factor_required_steps.rb: "may Login as users of", "is switched into",
# "is signed in on the website with their code", "posts Login as for", "the direct request is
# refused with", "the session of … is not acting as anyone", "I see no … button", "I am acting as".

# ── Admin console ─────────────────────────────────────────────────────────────

# The admin console page of a cast member (Admin › Users › <user>)
When("I open the admin page of user {string}") do |name|
  visit admin_user_path(tfa_user(name))
  # The show page's card has loaded once the user's email is on it
  expect(page).to have_content(tfa_user(name).email, wait: 10)
end

# LA1-H1 — the real "Click To Login" button and its confirmation popup
When("I use Click To Login on the admin page of user {string}") do |name|
  step %(I open the admin page of user "#{name}")
  # Opens the confirmation popup (admin/users/_login_as_modal)
  click_on("Click To Login")
  # The popup's own button posts to UsersController#login_as
  within("#loginAsModal") { click_on("Sign in as #{tfa_user(name).first_name}") }
end

# ── Profile form ──────────────────────────────────────────────────────────────

# PE3-H1 — the signed-in user (@user, set by the sign-in step) switches their own toggle off
When("I switch off Enable support on my profile") do
  # The sign-in has finished once the dashboard is up
  expect(page).to have_no_current_path(new_user_session_path, wait: 10)
  visit edit_user_path(@user)
  # The switch is on before we touch it (the cast is created with it on)
  expect(page).to have_field("user_enable_support", checked: true, visible: :all, wait: 10)
  # ios-toggle: the checkbox is CSS-invisible, so flip it through its label
  find("label.ios-toggle:has(#user_enable_support)").click
  click_on("Save")
  expect(page).to have_content("User was successfully updated.", wait: 10)
end

# PE3-X1 — someone else's edit form, opened by the signed-in browser
When("I open the edit form of user {string}") do |name|
  visit edit_user_path(tfa_user(name))
  # The form is up once its Save button is
  expect(page).to have_button("Save", wait: 10)
end

Then("I see no Enable support switch") do
  # PE3 — the row is drawn only for the user themselves (UserPolicy#change_enable_support?)
  expect(page).to have_no_css("#enable_support_toggle_row")
  expect(page).to have_no_field("user_enable_support", visible: :all)
end

# PE3-X1 — a hand-crafted edit request switching the target's toggle back on
When("{string} posts Enable support on for {string}") do |actor, target|
  session = tfa_session(actor)
  session.patch "/users/#{tfa_user(target).id}", params: { user: { first_name: tfa_user(target).first_name, enable_support: "1" } }
  @tfa_last_session = session
end

# ── State ─────────────────────────────────────────────────────────────────────

Given("{string} has switched off Enable support") do |name|
  # Raw column: the opt-out as a saved profile leaves it
  tfa_user(name).update_columns(enable_support: false)
end

Then("{string} has Enable support off") do |name|
  expect(tfa_user(name).reload.enable_support).to be(false)
end

# ── Sign-in-link door (LA3) ───────────────────────────────────────────────────

# The target's own emailed sign-in link, opened in the signed-in browser
When("I open the sign-in link of {string}") do |name|
  signed_id = tfa_user(name).signed_id(purpose: User::MAGIC_LINK_PURPOSE, expires_in: 10.minutes)
  visit "/users/no_password_login?signed_id=#{CGI.escape(signed_id)}"
end

# ── Security events ───────────────────────────────────────────────────────────

Then("a support sign-in to {string} by {string} is recorded via {string}") do |target, actor, via|
  # support.signed_in_as: the client is the account, the support / super user is Done by
  event = SecurityEvent.where(kind: "support.signed_in_as", user_id: tfa_user(target).id).last
  expect(event).to be_present
  expect(event.actor_id).to eq(tfa_user(actor).id)
  expect(event.details.to_h["via"]).to eq(via)
end

Then("no support sign-in to {string} is recorded") do |name|
  expect(SecurityEvent.where(kind: "support.signed_in_as", user_id: tfa_user(name).id)).to be_none
end

# LA3-X2 — the super user was not silently signed in as the client
Then("no client sign-in by {string} is recorded") do |name|
  expect(SecurityEvent.where(kind: "sign_in.succeeded", user_id: tfa_user(name).id)).to be_none
end
