Given(/^there is a user "([^"]*)"$/) do |arg1|
  @user = FactoryBot.build(:user, entity: @entity)
  key_values(@user, arg1)
  @user.save!
  puts "\n####User####\n"
  puts @user.to_json
  puts "User Permissions: #{@user.permissions}"
end

Given('there is a user {string} for an entity {string}') do |arg1, arg2|
  @entity = FactoryBot.build(:entity, :with_exchange_rates)
  key_values(@entity, arg2)
  @entity.save!
  puts "\n####Entity####\n"
  puts @entity.to_json
  puts "Entity Permissions: #{@entity.permissions}"

  # Funds need exchange rates for their calculations
  if @entity.is_fund?
    ExchangeRate.create!([
        {from: "USD", to: "INR", rate: 81.72, entity: @entity, as_of: Date.today - 10.year},
        {from: "INR", to: "USD", rate: 0.012, entity: @entity, as_of: Date.today - 10.year}
    ])

    # Create default form types for funds
    form_types = %w[CapitalCommitment InvestorKyc IndividualKyc NonIndividualKyc]
  else
    # Create default form types for other entities
    form_types = %w[Offer Interest]
  end

  puts "\n####Creating Default Form Types####\n"
  form_types.each do |type|
    ft = FormType.where(name: type, entity: @entity, tag: "Default").first_or_create
    if ft.persisted?
      puts "Created FormType #{type}"
    else
      puts "Error creating FormType #{type}: #{ft.errors.full_messages}"
    end
  end


  puts @entity.exchange_rates.to_json

  @user = FactoryBot.build(:user, entity: @entity)
  key_values(@user, arg1)
  @user.save!
  puts "\n####User####\n"
  puts @user.to_json
  puts "User Permissions: #{@user.permissions}"

  @entity.reload
end

Given('there is a user {string} for an existing entity {string}') do |arg1, arg2|
  entity = FactoryBot.build(:entity)
  key_values(entity, arg2)
  entity = Entity.find_by(name: entity.name, category: entity.category)
  puts "\n####Entity####\n"
  puts entity.to_json


  @user = FactoryBot.build(:user, entity: entity)
  key_values(@user, arg1)

  if User.where(email: @user.email).exists?
    @user = User.find_by(email: @user.email)
    puts "User with email #{@user.email} already exists. Using existing user."
  else
    @user.save!
  end

  puts "\n####User####\n"
  puts @user.to_json
  puts "User Permissions: #{@user.permissions}"

  entity.reload
end


Given('there is another user {string} for another entity {string}') do |arg1, arg2|
  @another_entity = FactoryBot.build(:entity)
  key_values(@another_entity, arg2)
  @another_entity.save!
  puts "\n####Another Entity####\n"
  puts @another_entity.to_json
  puts "Another Entity Permissions: #{@another_entity.permissions}"

  @another_user = FactoryBot.build(:user, entity: @another_entity)
  key_values(@another_user, arg1)
  @another_user.save!
  puts "\n####Another User####\n"
  puts @another_user.to_json
  puts "Another User Permissions: #{@another_user.permissions}"

  @another_entity.reload
end

Given('the other entity is an investor with category {string}') do |category|
  FactoryBot.create(:investor, entity: @entity, investor_entity: @another_entity, investor_name: @another_entity.name, category:)
end

Then(/^the email has the profile in the body$/) do
  current_email.body.should include("Profile")
  current_email.body.should include("Known As")
  current_email.body.should include("Role")
end

Given(/^there is an unsaved user "([^"]*)"$/) do |arg1|
  @user = FactoryBot.build(:user)
  key_values(@user, arg1)
  puts "\n####Unsaved User####\n"
  puts @user.to_json
end

Given('there is an unsaved user {string} for an entity {string}') do |arg1, arg2|
  @entity = FactoryBot.create(:entity)
  key_values(@entity, arg2)

  @user = FactoryBot.build(:user, entity: @entity)
  key_values(@user, arg1)
  puts "\n####User####\n"
  puts @user.to_json
end

Then(/^I should see the "([^"]*)"$/) do |arg1|
  expect(page).to have_content(arg1)
end

# The "has started in the background" flash (WithFlashMessages#job_started_flash), or - once the
# job's own toast has arrived and stale-notice has removed that flash - the toast itself.
# The toast is broadcast as the job starts, which can be while the Generate request is still being
# processed, so also wait for the redirect off the generate form before a later step reads the DB.
Then("I should see that document generation has started") do
  expect(page).to have_content(/Document generation has started in the background|Documentation generation started/, wait: 20)
  expect(page).to have_no_current_path(/generate/, wait: 30)
end

Given(/^Im a logged in user "([^"]*)"$/) do |arg1|
  steps %(
    Given there is a user "#{arg1}"
    And I am at the login page
    When I fill and submit the login page
  )
end

Given(/^Im logged in$/) do
  steps %(
    And I am at the login page
    When I fill and submit the login page
  )
end

Given(/^the user is logged in$/) do
  steps %(
    And I am at the login page
    When I fill and submit the login page
  )
end

Given('the user has role {string}') do |roles|
  roles.split(",").each do |role|
    @user.add_role role.strip.to_sym
  end
end

Given('the user has curr role {string}') do |role|
  @user.curr_role = role
  @user.save
end

Then(/^he must see the message "([^"]*)"$/) do |arg1|
  expect(page).to have_content(arg1)
end

Then(/^I must see the message "([^"]*)"$/) do |arg1|
  expect(page).to have_content(arg1)
end

When(/^I click "([^"]*)"$/) do |arg1|
  click_on(arg1)
end

When('I click {string} within {string}') do |button_text, container|
  within(container) do
    click_on button_text
  end
  # No sleep(1): every step that follows this one (fill_in, "I should see", a click within a
  # modal) waits for its own element
end

# ── Waiting on an action instead of a fixed sleep ─────────────────────────────────────────────

# Polls the block until it is truthy or `max_seconds` pass, then returns its last result - it
# never raises. For replacing a fixed sleep(N) whose step could not fail on its own: returns as
# soon as the action has landed, and on any other outcome waits no longer than the old sleep did.
# The block must not call waiting Capybara matchers (has_*? without wait: false) or it waits again.
def wait_up_to(max_seconds, interval: 0.1)
  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + max_seconds
  loop do
    result = yield
    return result if result || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

    sleep interval
  end
end

# Tags the current page's <body> so page_replaced? can tell when a redirect has landed: Turbo Drive
# swaps in a new <body>, so the tag disappears exactly when the response has rendered. Needed where
# the page already shows the text the response would bring (e.g. a second bulk action's flash).
def mark_page_before_submit
  # Wait for the page to have a <body> first: straight after a visit the browser can still be on
  # the blank document, where the tag would have nowhere to go
  expect(page).to have_css("body")
  page.execute_script("document.body.dataset.awaitingResponse = '1'")
end

def page_replaced?
  page.evaluate_script("document.body.dataset.awaitingResponse !== '1'")
rescue StandardError
  # Mid-navigation the old document's context can vanish under the call - not replaced yet
  false
end

Then(/^the user receives an email with "([^"]*)" as the subject$/) do |subject|
  open_email(@user.email)
  expect(current_email.subject).to eq subject
end

Then(/^the user receives an email with "([^"]*)" in the subject$/) do |subject|
  open_email(@user.email)
  expect(current_email.subject).to include subject
end
Then('the email body should contain {string}') do |body_content|
  expect(current_email.body).to include(body_content)
end

Then('the investor receives an email with {string} in the subject') do |subject|
  user = InvestorAccess.includes(:user).first.user
  open_email(user.email)
  expect(current_email.subject).to include subject
end

Then(/^the user receives no email$/) do
  open_email(@user.email)
  expect(current_email).to eq nil
end

Then(/^I should see the all the home page menus "([^"]*)"$/) do |arg1|
  arg1.split(";").each do |menu|
    click_on(menu)
    # No sleep(0.5): find waits for the menu page's back button
    page.find(".back-button").click
  end
end

Then(/^I should not see the home page menus "([^"]*)"$/) do |arg1|
  arg1.split(";").each do |menu|
    puts "checking menu #{menu}"
    expect(page).to_not have_content(menu)
  end
end

When(/^I click "([^"]*)" in the side panel$/) do |arg1|
  page.find(".bar-button-menutoggle").click
  # No sleeps: click_on waits for the panel's link to be visible and stable, and every caller's
  # next step waits for what it checks
  click_on(arg1)
end

When('I click the tab {string}') do |args|
  # Change this to the last .nav
  # Wait once for any tab bar, then choose without waiting: Capybara 3's all() waits for at least
  # one match by default, so all(".nav-tabs") on a nav-pills page (the fund page, most show
  # pages) used to spend the full 15 s before falling back to the pills.
  expect(page).to have_css(".nav-tabs, .nav-pills")
  tab = all(".nav-tabs", wait: false).last || all(".nav-pills", wait: false).last
  within(tab) do
    # click_tab: the screen may sit inside one of the bar's dropdown tabs (e.g. the fund page's
    # Portfolio under Performance); a plain tab is just clicked
    click_tab(args)
  end
end

Then('when I click the {string} button') do |arg1|
  click_on(arg1)
end

Then('sleep {string}') do |arg|
  sleep(arg.to_i)
end

Given('the email queue is cleared') do
  puts "######### clearing all emails #########"
  clear_emails
end

Given('I trigger the bulk action for {string}') do |bulk_action|
  click_on("Bulk Actions")
  # Within the Bulk Actions menu: rows have same-named buttons (a KYC row's "Unverify"), and a page-wide
  # click_on could take one of those - the single-record popup - before the menu had opened
  menu = find(:button, "Bulk Actions").find(:xpath, "ancestor::div[contains(concat(' ', @class, ' '), ' dropdown ')][1]")
  within(menu.find(".dropdown-menu")) { click_on(bulk_action) }
  # No sleep(2): click_on waits for the confirm popup's Proceed button
  mark_page_before_submit
  click_on("Proceed")
  # Was sleep(5). WithBulkActions#bulk_actions runs the job (inline in tests) and redirects back with
  # "Bulk action has started..."; wait for that redirect to replace the page - the flash alone can be
  # left over from an earlier bulk action. Capped at the old 5 s and never fails, like the sleep.
  wait_up_to(5) { page_replaced? && page.has_content?("Bulk action has started", wait: false) }
end


Given('I filter the {string} by {string}') do |controller, args|
  key, value = args.split("=")
  url="#{controller}?q[c][0][a][0][name]=#{key}&q[c][0][p]=eq&q[c][0][v][0][value]=#{value}"
  visit(url)
end

When('I fill in {string} with {string}') do |field, value|
  fill_in field, with: value
end

Then('I should see {string}') do |text|
  expect(page).to have_content(text)
end

Then('I should not see {string}') do |text|
  expect(page).not_to have_content(text)
end