# The Users tab shows each user three ways (stakeholder / portfolio company page): a card (Cards, the default),
# a full-width row (Rows) and a grid row (Grid); the firm-wide list has only the grid row. Two are hidden, so
# Capybara's default (visible only) finds the one on screen.
def investor_access_view_ids(investor_access)
  ["investor_access_#{investor_access.id}", "card_investor_access_#{investor_access.id}",
   "wide_investor_access_#{investor_access.id}"]
end

# The element showing this user in the view that is on screen
def investor_access_on_screen(investor_access)
  find(investor_access_view_ids(investor_access).map { |id| "##{id}" }.join(", "))
end

# Every view of this user on the page, hidden ones included (to check a turbo stream redrew them all)
def investor_access_in_every_view(investor_access)
  investor_access_view_ids(investor_access).filter_map { |id| first("##{id}", visible: :all, minimum: 0) }
end

Given('I fill the investor access form with {string}') do |args|
  @temp_ia = InvestorAccess.new
  key_values(@temp_ia, args)
  fill_in 'investor_access_email', with: @temp_ia.email if @temp_ia.email.present?
  fill_in 'investor_access_first_name', with: @temp_ia.first_name if @temp_ia.first_name.present?
  fill_in 'investor_access_last_name', with: @temp_ia.last_name if @temp_ia.last_name.present?
  fill_in 'investor_access_phone', with: @temp_ia.phone if @temp_ia.phone.present?
  if @temp_ia.approved
    check 'investor_access_approved'
  else
    uncheck 'investor_access_approved'
  end
  if @temp_ia.email_enabled
    check 'investor_access_email_enabled'
  else
    uncheck 'investor_access_email_enabled'
  end
  fill_in 'investor_access_cc', with: @temp_ia.cc if @temp_ia.cc.present?
end

And('investor access stakeholders are {string}') do |visibility|
  @stakeholder_column_visible = visibility == 'visible'
  puts "Checking investor access stakeholders are #{@stakeholder_column_visible ? 'visible' : 'not visible'}"
end

Then('I should see the new investor access in the investor access list') do
  @investor_access = InvestorAccess.last
  puts "Checking presence of investor access #{@investor_access.email} in list"
  within(investor_access_on_screen(@investor_access)) do
    if @stakeholder_column_visible
      puts "Checking stakeholder column is visible"
      expect(page).to have_content(@investor_access.investor_name)
    else
      puts "Checking stakeholder column is not visible"
      expect(page).not_to have_content(@investor_access.investor_name)
    end
    expect(page).to have_content(@investor_access.email)
    expect(page).to have_content(@investor_access.first_name)
    expect(page).to have_content(@investor_access.last_name)
    expect(page).to have_content(@investor_access.phone) if @investor_access.phone.present?
    expect(page).to have_content(@investor_access.cc) if @investor_access.cc.present?
    if @investor_access.approved
      expect(page).to have_content('UnApprove')
    else
      expect(page).to have_content('Approve')
    end
  end
end

Given('I {string} the investor access for {string}') do |action, email|
  @investor_access = InvestorAccess.find_by(email: email)
  expect(@investor_access).to be_present
  puts "Performing #{action} on investor access #{@investor_access.email}"
  if action == 'approve'
    within(investor_access_on_screen(@investor_access)) do
      click_on 'Approve'
    end
    # The flash waits for the Turbo request to finish; a fixed sleep lost the race under pcuc load
    expect(page).to have_content('Approved '+@investor_access.email)
    expect(@investor_access.reload.approved).to be true
  elsif action == 'unapprove'
    within(investor_access_on_screen(@investor_access)) do
      click_on 'UnApprove'
    end
    expect(page).to have_content('Un-approved '+@investor_access.email)
    expect(@investor_access.reload.approved).to be false
  elsif action == 'delete'
    within(investor_access_on_screen(@investor_access)) do
      click_on("Actions")
      click_on 'Delete'
    end
    click_on 'Proceed'
    expect(page).to have_content('Destroyed '+@investor_access.email)
    expect(InvestorAccess.find_by(email: email)).to be_nil
  else
    raise "Unknown action #{action}"
  end
end

Given('I click on {string} for the investor access for {string}') do |text, email|
  @investor_access = InvestorAccess.find_by(email: email)
  expect(@investor_access).to be_present
  puts "Clicking on #{text} for investor access #{@investor_access.email}"
  within(investor_access_on_screen(@investor_access)) do
    click_on("Actions") if ["Edit", "Delete"].include?(text)
    click_on text
  end
end

Then('I should see the updated investor access in the investor access list') do
  @investor_access.reload
  puts "Checking updated presence of investor access #{@investor_access.email} in list"
  within(investor_access_on_screen(@investor_access)) do
    if @stakeholder_column_visible
      puts "Checking stakeholder column is visible"
      expect(page).to have_content(@investor_access.investor_name)
    else
      puts "Checking stakeholder column is not visible"
      expect(page).not_to have_content(@investor_access.investor_name)
    end
    expect(page).to have_content(@investor_access.email)
    expect(page).to have_content(@investor_access.first_name)
    expect(page).to have_content(@investor_access.last_name)
    expect(page).to have_content(@investor_access.phone) if @investor_access.phone.present?
    expect(page).to have_content(@investor_access.cc) if @investor_access.cc.present?
    if @investor_access.approved
      expect(page).to have_content('UnApprove')
    else
      expect(page).to have_content('Approve')
    end
  end
end

Then('the investor access should be removed from the investor access list') do
  puts "Checking removal of investor access #{@investor_access.email} from list"
  @investor_access.reload
  expect(@investor_access.deleted?).to be true
  investor_access_view_ids(@investor_access).each { |id| expect(page).not_to have_selector("##{id}", visible: :all) }
  expect(page).not_to have_content(@investor_access.first_name)
  expect(page).not_to have_content(@investor_access.last_name)
end

Given('I go to all investor accesses page') do
  visit("/investor_accesses")
end



Given('another user has investor access {string} in the investor') do |arg|
  @investor_access = InvestorAccess.new(entity: @entity, investor: @investor,
                                        first_name: @another_user.first_name, last_name: @another_user.last_name,
                                        email: @another_user.email, granter: @user)
  key_values(@investor_access, arg)

  @investor_access.save!
  puts "\n####Investor Access####\n"
  puts @investor_access.to_json
end


# Reuses @advisor_user set up by the "there is an existing investor advisor user" step
# (features/step_definitions/core/investor_advisor.rb) to submit the investor access form with
# that user's own email, exercising the UI-only block on granting access to investor_advisor users.
Given("I fill the investor access form with the existing investor advisor user's details") do
  fill_in 'investor_access_email', with: @advisor_user.email
  fill_in 'investor_access_first_name', with: @advisor_user.first_name
  fill_in 'investor_access_last_name', with: @advisor_user.last_name
end

Then('no investor access should exist for the investor advisor user') do
  expect(InvestorAccess.find_by(email: @advisor_user.email)).to be_nil
end

Given('investor access {string} in the portfolio company') do |arg|
  Investor.portfolio_companies.each do |pc|
    puts "Portfolio Company: #{pc.investor_name}, creating investor access for its employees"

    pc.investor_entity.employees.each do |emp|
      @investor_access = InvestorAccess.new(entity: pc.entity, investor: pc,
                                            first_name: emp.first_name, last_name: emp.last_name,
                                            email: emp.email, granter: @user)
      key_values(@investor_access, arg)

      @investor_access.save!
      puts "\n####Investor Access####\n"
      puts @investor_access.to_json
    end
  end
end
# The standalone edit (opened from the show page) must redirect back to show —
# the turbo-stream response, meant for the inline list flow, would otherwise
# leave the browser stuck on /edit with the save applied but invisible.
Then('I should be back on the contact page for {string}') do |email|
  ia = InvestorAccess.find_by(email: email)
  expect(ia).to be_present
  # have_current_path waits for the Turbo redirect to complete
  expect(page).to have_current_path(investor_access_path(ia), ignore_query: true)
  expect(page).to have_content(ia.email)
end

Then('the contact {string} should have cc {string}') do |email, cc|
  expect(InvestorAccess.find_by(email: email).cc).to include(cc)
end

# Close only exists in the inline (turbo-frame) flow, where it clears the form
# frame. On the standalone /edit page it would blank the form with no navigation.
Then('the standalone edit form should have no {string} button') do |label|
  expect(page).to have_button('Save') # form is on screen
  # A link or button, not page text: the keyboard-shortcuts help in the layout reads "Esc Close a popup"
  expect(page).to have_no_selector(:link_or_button, label)
end

# ── Portal-user creation from an access row ──────────────────────────────────

# "944902587" is nine digits where +91 needs ten: exactly what
# User#phone_must_be_dialable refuses at the user form.
When('an investor access is created for {string} with phone {string}') do |email, phone|
  @phone_access = InvestorAccess.create!(investor: @investor,
                                         entity_id: @investor.entity_id,
                                         first_name: "New",
                                         last_name: "LP",
                                         email:,
                                         phone:,
                                         approved: true)
end

Then('that investor access should have a portal user') do
  expect(@phone_access.reload.user).to be_present
end

Then('that portal user should have the phone number {string}') do |phone|
  expect(@phone_access.reload.user.phone).to eq(phone)
end

# ── Users tab: Cards / Rows / Grid ─────────────────────────────────────────────────────────────────────────

When('I switch the users tab to the {string} view') do |view|
  # The Cards / Rows / Grid buttons in the Users tab header (investor_users_view_controller.js)
  find("#investor_users_#{view}_view").click
end

Then('the users tab shows the {string} view') do |view|
  # The chosen pane is on screen, the other two hidden, and its button pressed
  panes = { "cards" => "#investor_users_cards", "rows" => "#investor_users_rows" }
  panes.each do |name, selector|
    if name == view
      expect(page).to have_selector(selector, visible: true)
    else
      expect(page).to have_selector(selector, visible: :hidden)
    end
  end
  grid_visible = view == "grid"
  expect(page).to have_selector("#investor_accesses_table_body", visible: grid_visible ? true : :hidden)
  expect(page).to have_selector("#investor_users_#{view}_view.active")
end

# Runs the block over every view of this user until it passes or Capybara's wait time runs out.
# Why retry: the approve / unapprove click returns before its turbo stream has swapped the three elements,
# so a single read can hit an element that was just replaced (StaleReferenceError, seen in full runs) or one
# not yet redrawn. Each attempt re-finds the elements, so a stale one is simply looked up again.
def within_every_users_view(investor_access, &)
  retry_on = page.driver.invalid_element_errors + [RSpec::Expectations::ExpectationNotMetError]
  page.document.synchronize(Capybara.default_max_wait_time, errors: retry_on) do
    # Step 1: look the three views up afresh (card, full-width row, grid row)
    views = investor_access_in_every_view(investor_access)
    expect(views.size).to eq(3)
    # Step 2: check each one, hidden views included
    views.each(&)
  end
end

Then('every users view shows {string} for the investor access for {string}') do |text, email|
  # Each view (card, full-width row, grid row) was redrawn from its own partial by the turbo stream, so the
  # hidden ones show the change too
  investor_access = InvestorAccess.find_by!(email: email)
  within_every_users_view(investor_access) do |element|
    expect(element.text(:all)).to include(text), "#{element[:id]} does not show #{text}: #{element.text(:all)}"
  end
end

Then('no users view shows {string} for the investor access for {string}') do |text, email|
  # The opposite check: e.g. after UnApprove no view may still offer UnApprove (a stale, unredrawn copy)
  investor_access = InvestorAccess.find_by!(email: email)
  within_every_users_view(investor_access) do |element|
    expect(element.text(:all)).not_to include(text), "#{element[:id]} still shows #{text}"
  end
end
