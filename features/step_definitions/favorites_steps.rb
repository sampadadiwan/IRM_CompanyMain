# Steps for features/core/favorites.feature and features/security/favorites_access.feature
# (openspec/changes/archive/2026-11-28-entity-level-favorites/design.md#worked-examples). The older features/core/favorite.feature keeps
# its own steps in favorite.rb.

def fav_user(first_name)
  User.find_by!(first_name:)
end

def fav_favorite(title)
  Favorite.find_by!(title:)
end

def fav_report(name)
  Report.find_by!(name:)
end

# ── Setup ────────────────────────────────────────────────────────────────────

Given("the firm has a user {string} with role {string}") do |first_name, role|
  user = FactoryBot.create(:user, entity: @entity, first_name:)
  user.add_role(role.to_sym) unless role == "employee"
  user.update!(curr_role: "employee")
end

Given("another firm has an employee {string}") do |first_name|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund")
  FactoryBot.create(:user, entity: other, first_name:).update!(curr_role: "employee")
end

Given("the firm's investor has a user {string}") do |first_name|
  steps %(Given there is an existing investor "" with "1" users)
  User.where(entity_id: @investor_entity.id).last.update!(first_name:, curr_role: "investor")
end

Given("{string} has a favorite {string} for {string}") do |first_name, title, url|
  user = fav_user(first_name)
  Favorite.create!(user:, entity_id: user.entity_id, title:, url:)
end

Given("{string} has pinned a favorite {string} for {string}") do |first_name, title, url|
  user = fav_user(first_name)
  Favorite.create!(user:, entity_id: user.entity_id, title:, url:, level: "entity")
end

# A saved report of the firm, on the commitments list; its url gains report_id when saved (Report#add_report_id_to_url)
Given("there is a report {string} on commitments where committed is above {string}") do |name, amount|
  url = "/capital_commitments?filter=true&q[c][0][a][0][name]=committed_amount_cents&q[c][0][p]=gt&q[c][0][v][0][value]=#{amount}"
  Report.create!(name:, url:, entity: @entity, user: @user, curr_role: "employee")
end

Given("the report {string} is an AI draft") do |name|
  fav_report(name).update_columns(category: Favorite::AI_DRAFT_CATEGORY)
end

Given("{string} has a favorite {string} of the report {string}") do |first_name, title, report_name|
  user = fav_user(first_name)
  report = fav_report(report_name)
  Favorite.create!(user:, entity_id: user.entity_id, title:, url: report.url, report:)
end

Given("{string} has pinned a favorite {string} of the report {string}") do |first_name, title, report_name|
  user = fav_user(first_name)
  report = fav_report(report_name)
  Favorite.create!(user:, entity_id: user.entity_id, title:, url: report.url, report:, level: "entity")
end

When("I sign in as {string}") do |first_name|
  @user = fav_user(first_name)
  log_in(@user)
end

# ── The heart ────────────────────────────────────────────────────────────────

When("I open the report {string}") do |name|
  visit(fav_report(name).reload.url)
end

When("I open the report {string} with {string} added to its link") do |name, extra|
  visit("#{fav_report(name).reload.url}&#{extra}")
end

When("I open the commitments list filtered on notes containing {int} characters") do |length|
  @fav_long_url = "/capital_commitments?filter=true&q[c][0][a][0][name]=notes&q[c][0][p]=cont&q[c][0][v][0][value]=#{'x' * length}"
  visit(@fav_long_url)
end

When("I click the favorites heart") do
  find("#add-to-favorites-button", wait: 15).click
end

Then("the favorites heart says {string}") do |tooltip|
  # aria-label, not title: Bootstrap's tooltip moves title into data-bs-original-title
  expect(page).to have_css("#add-to-favorites-button[aria-label='#{tooltip}']", wait: 15)
end

Then("the page has exactly one favorites heart") do
  expect(page).to have_css("#add-to-favorites-button", count: 1, wait: 15)
end

When("I open the filtered KYC list") do
  visit(investor_kycs_path(filter: true))
  expect(page).to have_css("#page_breadcrumbs", wait: 15)
end

Then("the favorites heart is in the Filter header") do
  expect(page).to have_css(".card-header #add-to-favorites-button", wait: 15)
  expect(page).to have_no_css("#page_breadcrumbs #add-to-favorites-button")
end

Then("there is/are {int} favorite(s) titled {string}") do |count, title|
  expect(Favorite.where(title:).count).to eq(count)
end

Then("the favorite {string} follows the report {string}") do |title, report_name|
  expect(fav_favorite(title).report).to eq(fav_report(report_name))
end

Then("the favorite {string} keeps its own link") do |title|
  expect(fav_favorite(title).report).to be_nil
end

Then("the favorite {string} saved the whole long link") do |title|
  expect(fav_favorite(title).url).to eq(URI::DEFAULT_PARSER.escape(@fav_long_url)).or eq(@fav_long_url)
end

When("the report {string} changes to committed above {string}") do |name, amount|
  report = fav_report(name)
  report.update!(url: report.url.sub(/q%5Bc%5D%5B0%5D%5Bv%5D%5B0%5D%5Bvalue%5D=\d+|q\[c\]\[0\]\[v\]\[0\]\[value\]=\d+/,
                                     "q[c][0][v][0][value]=#{amount}"))
end

When("the report {string} is deleted") do |name|
  fav_report(name).destroy!
end

When("I open the favorite {string}") do |title|
  @fav_link_before = fav_favorite(title).url
  visit(open_favorite_path(fav_favorite(title)))
end

Then("I am on the report {string} as it is now") do |name|
  report = fav_report(name).reload
  expect(page).to have_current_path(report.url, url: false, wait: 15)
end

Then("I am on the link the favorite {string} saved") do |title|
  expect(page).to have_current_path(fav_favorite(title).url, url: false, wait: 15)
end

Then("the link opened shows committed above {string}") do |amount|
  expect(CGI.unescape(URI.parse(page.current_url).query)).to include("q[c][0][v][0][value]=#{amount}")
end

# ── Menu, list and edit ──────────────────────────────────────────────────────

When("I open the favorites menu") do
  visit(root_path) # a fresh page: the menu on an already-open page predates the change
  click_on("Favorites")
end

Then("my favorites menu lists {string} under {string}") do |title, group|
  within(".dropdown-menu-nav") do
    within("[data-favorites-group='#{group}']", wait: 10) { expect(page).to have_css("h6", text: title) }
  end
end

When("I edit the favorite {string}") do |title|
  visit(favorites_path)
  within("tr##{ActionView::RecordIdentifier.dom_id(fav_favorite(title))}") { click_on("Edit") }
  expect(page).to have_field("Title", wait: 15)
end

When("I set the favorite title to {string} and save") do |title|
  fill_in("Title", with: title)
  click_on("Save")
end

When("I pin it for everyone and save") do
  check("favorite[level]")
  click_on("Save")
end

Then("the edit form has no pin option") do
  expect(page).to have_field("Title")
  expect(page).to have_no_content("Pin for everyone")
end

When("I delete the favorite {string} from View All") do |title|
  visit(favorites_path)
  within("tr##{ActionView::RecordIdentifier.dom_id(fav_favorite(title))}") { click_on("Delete") }
  click_on("Proceed")
end

Then("the favorite {string} is {string}") do |title, shown_to|
  expect(fav_favorite(title).level).to eq(shown_to == "Everyone" ? "entity" : "user")
end

Then("View All shows {string} as {string}") do |title, shown_to|
  visit(favorites_path)
  within("tr##{ActionView::RecordIdentifier.dom_id(fav_favorite(title))}") { expect(page).to have_content(shown_to) }
end

Then("{string}'s favorites do not include {string}") do |first_name, title|
  visible = FavoritePolicy::Scope.new(fav_user(first_name).reload, Favorite).resolve.pluck(:title)
  expect(visible).not_to include(title)
end

When("{string} moves to another firm") do |first_name|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund")
  fav_user(first_name).update_columns(entity_id: other.id)
end

When("the report {string} is saved for another role") do |name|
  fav_report(name).update_columns(curr_role: "investor")
end

# ── Requests that bypass the UI (features/security/favorites_access.feature, @rack_test) ──

# Signs `first_name` in and sends the request; a record outside their policy scope raises RecordNotFound (refused)
def fav_request(first_name, verb, path, params = {})
  @user = fav_user(first_name)
  log_in(@user)
  @fav_not_found = false
  verb == :get ? visit(path) : page.driver.submit(verb, path, params)
rescue ActiveRecord::RecordNotFound
  @fav_not_found = true
end

When("{string} sends a delete request for the favorite {string}") do |first_name, title|
  fav_request(first_name, :delete, favorite_path(fav_favorite(title)))
end

When("{string} sends an update pinning the favorite {string}") do |first_name, title|
  fav_request(first_name, :patch, favorite_path(fav_favorite(title)), { favorite: { title:, level: "entity" } })
end

When("{string} opens the link of the favorite {string}") do |first_name, title|
  fav_request(first_name, :get, open_favorite_path(fav_favorite(title)))
end

When("{string} opens the edit page of the favorite {string}") do |first_name, title|
  fav_request(first_name, :get, edit_favorite_path(fav_favorite(title)))
end

When("{string} sends a request saving a favorite {string} for {string}") do |first_name, title, url|
  fav_request(first_name, :post, favorites_path, { favorite: { title:, url: } })
end

# Refused = not found through the policy scope, or Pundit's "Access Denied" redirect home
Then("the favorites request is refused") do
  refused = @fav_not_found || (page.current_path == root_path && page.has_content?("Access Denied"))
  expect(refused).to be(true), "expected a refusal, got #{page.current_path}"
end

Then("I see {string} on the favorites list") do |message|
  expect(page).to have_current_path(favorites_path, wait: 15)
  expect(page).to have_content(message)
end

Then("the favorite {string} still exists and is pinned") do |title|
  expect(fav_favorite(title).level).to eq("entity")
end

Then("no favorite {string} is saved") do |title|
  expect(Favorite.where(title:)).to be_none
end

# E13 a favorite of the report page from before the release: the page's link, no report (as the migration left it)
Given("{string} saved the report {string} page as the favorite {string}") do |first_name, report_name, title|
  user = fav_user(first_name)
  Favorite.create!(user:, entity_id: user.entity_id, title:, url: fav_report(report_name).reload.url)
end

When("{string} favorites the report {string} again") do |first_name, report_name|
  user = fav_user(first_name)
  report = fav_report(report_name)
  @fav_attempt = Favorite.new(user:, entity_id: user.entity_id, title: report.name, url: report.url, report:)
end

Then("the favorite is refused as {string}") do |_message|
  expect(@fav_attempt.save).to be(false)
  expect(@fav_attempt.errors.of_kind?(:target_digest, :taken)).to be(true)
end

Given("the firm has {int} pinned favorites") do |count|
  1.upto(count) do |n|
    Favorite.create!(user: @user, entity_id: @entity.id, title: "Pinned #{n}", url: "/funds?pin=#{n}", level: "entity")
  end
end

# E15 the favorites' after_commit cache refresh must not touch a user being hard-deleted
Given("another firm {string} has an employee {string} with a personal favorite and a pinned favorite") do |firm, first_name|
  entity = FactoryBot.create(:entity, entity_type: "Investment Fund", name: firm)
  user = FactoryBot.create(:user, entity:, first_name:)
  user.update!(curr_role: "employee")
  admin = FactoryBot.create(:user, entity:, first_name: "#{first_name}Admin")
  Favorite.create!(user:, entity:, title: "#{first_name}'s funds", url: "/funds")
  Favorite.create!(user: admin, entity:, title: "#{firm} pinned", url: "/funds?pinned=1", level: "entity")
end

When("the user {string} is deleted") do |first_name|
  user = fav_user(first_name)
  @fav_deleted_user_id = user.id
  user.favorites.load
  user.really_destroy!
end

Then("the user {string} and their favorites are gone") do |_first_name|
  expect(User.with_deleted.exists?(id: @fav_deleted_user_id)).to be(false)
  expect(Favorite.where(user_id: @fav_deleted_user_id)).to be_empty
end
