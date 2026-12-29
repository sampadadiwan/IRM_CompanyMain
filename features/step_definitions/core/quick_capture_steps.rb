# Quick Capture: the breadcrumb "+" Quick menu and the Alt+T popup that adds a task to the page's
# record. Worked examples: openspec/changes/quick-capture-notes-tasks-events/design.md#worked-examples
#
# Every When drives the real screen in the browser (Playwright): keys are pressed on the page,
# the popup is filled and submitted like a user would. Thens may read the database to check what
# was saved.

# ---- Setup ---------------------------------------------------------------------------------------

def qc_popup
  find("#event_modal .modal.show", wait: 15)
end

def qc_press(keys)
  page.driver.with_playwright_page { |playwright_page| playwright_page.keyboard.press(keys) }
end

# The record a scenario names in plain words
def qc_record(name)
  case name
  when "the fund" then @fund
  when "the capital call" then @capital_call
  when "me" then @user
  when "the other firm's fund" then @group_a_other_fund
  when "the investor" then @qc_investor
  else raise "Unknown record #{name}"
  end
end

Given('the fund is called {string}') do |name|
  @fund.update!(name:)
end

Given('the fund has the capital call {string}') do |name|
  @capital_call = FactoryBot.create(:capital_call, fund: @fund, entity: @entity, name:)
end

Given('my firm has the employee {string}') do |first_name|
  @qc_people ||= {}
  @qc_people[first_name] = FactoryBot.create(:user, entity: @entity, first_name:,
                                                    email: "#{first_name.downcase}.#{SecureRandom.hex(3)}@quick.example")
  @qc_people[first_name].update!(curr_role: "employee")
end

Given('the fund has {int} open task(s) and {int} done task(s)') do |open, done|
  (open + done).times do |i|
    Task.create!(entity_id: @entity.id, for_entity_id: @entity.id, user: @user, owner: @fund,
                 details: "Seeded task #{i + 1}", completed: i >= open)
  end
end

Given('I have a task on the fund called {string}') do |details|
  @qc_task = Task.create!(entity_id: @entity.id, for_entity_id: @entity.id, user: @user, owner: @fund, details:)
end

# X1 — not a company admin; a plain access right on the fund (view only) and no general
# task-create permission, so TaskPolicy falls through to FundPolicy#update?, which is false
Given('I am signed in as an employee who can only view the fund') do
  @employee = FactoryBot.create(:user, entity: @entity, first_name: "Vera")
  @employee.update!(curr_role: "employee")
  AccessRight.create!(owner: @fund, entity_id: @fund.entity_id, user_id: @employee.id, notify: false)
  # Guard: the refusal must come from the fund being view-only, or X1 proves nothing
  expect(FundPolicy.new(@employee, @fund).show?).to be(true)
  expect(TaskPolicy.new(@employee, Task.new(entity_id: @entity.id, owner: @fund)).create?).to be(false)
  log_in(@employee)
  @user = @employee
end

# ---- Pages ---------------------------------------------------------------------------------------

When('I open the capital call\'s own page') do
  visit capital_call_path(@capital_call)
  expect(page).to have_css("#quick-capture-menu", wait: 15)
end

When('I open the fund edit page') do
  visit edit_fund_path(@fund)
  expect(page).to have_css("#quick-capture-menu", wait: 15)
end

When('I open the funds list') do
  visit funds_path
  expect(page).to have_css("#quick-capture-menu", wait: 15)
end

When('I open the page of my task on the fund') do
  visit task_path(@qc_task)
  expect(page).to have_css("#quick-capture-menu", wait: 15)
end

# ---- Keys ----------------------------------------------------------------------------------------

When('I press the key {string}') do |key|
  # Click an empty part of the page first, as a user would, so no input has the focus
  find("#page_breadcrumbs").click
  qc_press(key)
end

When('I type {string} in the Tags box of the full task form') do |text|
  # E1 — a real text box: the letters must land in it, not open the popup
  visit new_task_path
  @qc_text_box = find_field("task[tags]")
  @qc_text_box.click
  page.driver.with_playwright_page { |playwright_page| playwright_page.keyboard.type(text) }
end

When('I press {string} in the popup') do |keys|
  # Like a user, wait for the popup to have the focus (it moves into the editor once shown)
  qc_popup
  expect(page).to have_css("#event_modal .modal.show trix-editor:focus, #event_modal .modal.show :focus", wait: 10)
  qc_press(keys.gsub("Ctrl", "Control"))
end

When('I press {string} twice quickly in the popup') do |keys|
  combo = keys.gsub("Ctrl", "Control")
  page.driver.with_playwright_page do |playwright_page|
    playwright_page.keyboard.press(combo)
    playwright_page.keyboard.press(combo)
  end
end

When('I press {string} then {string}') do |first_key, second_key|
  find("#page_breadcrumbs").click
  page.driver.with_playwright_page do |playwright_page|
    playwright_page.keyboard.press(first_key)
    playwright_page.keyboard.press(second_key)
  end
end

When('I open the keyboard shortcuts help and press the key {string}') do |key|
  # E2 — another popup is open (the "?" help): the key must leave it alone
  find("#page_breadcrumbs").click
  qc_press("?")
  expect(page).to have_css(".app-shortcuts.show", wait: 10)
  qc_press(key)
end

When('I click into the task details editor of the full form and press the key {string}') do |key|
  visit new_task_path
  # The details editor (the full form also has one for the response)
  find("trix-editor[input^='task_details']").click
  qc_press(key)
end

# ---- Quick menu ----------------------------------------------------------------------------------

When('I open the Quick menu') do
  find('button[aria-label="Quick add"]').click
  expect(page).to have_css(".quick-capture-menu.show")
end

When('I click {string} in the Quick menu') do |label|
  within(".quick-capture-menu.show") { find(".dropdown-item", text: label).click }
end

Then('the Quick menu should list {string}') do |labels|
  within(".quick-capture-menu.show") do
    labels.split(",").map(&:strip).each { |label| expect(page).to have_css(".dropdown-item", text: label, wait: 10) }
  end
end

Then('the Quick menu should not list {string}') do |labels|
  within(".quick-capture-menu.show") do
    # Let the lazy counts frame finish first, so an absent link is really absent
    expect(page).to have_no_css(".dropdown-item-text", text: "Loading", wait: 10)
    labels.split(",").map(&:strip).each { |label| expect(page).to have_no_css(".dropdown-item", text: label) }
  end
end

Then('I should not see the Quick menu') do
  expect(page).to have_css("#page_breadcrumbs")
  expect(page).to have_no_css("#quick-capture-menu")
end

# ---- Popup ---------------------------------------------------------------------------------------

Then('the quick capture popup should open with the chip {string}') do |label|
  within(qc_popup) do
    expect(page).to have_css(".modal-title", text: "Quick add")
    expect(find("[data-quick-capture-target='chipLabel']").text).to eq(label)
  end
end

Then('the quick capture popup should not open') do
  # Give a wrongly-fired key time to load the popup before asserting it did not
  sleep 1
  expect(page).to have_no_css("#event_modal .modal.show")
end

Then('the Tags box should contain {string}') do |text|
  expect(@qc_text_box.value).to eq(text)
end

When('I type the quick task {string}') do |text|
  # Real keystrokes, as a user types: Trix copies them into the form's hidden input as they land
  within(qc_popup) { find("trix-editor").click }
  page.driver.with_playwright_page { |playwright_page| playwright_page.keyboard.type(text) }
end

When('I click the due chip {string}') do |chip|
  within(qc_popup) { click_button chip }
end

When('I assign the quick task to {string}') do |first_name|
  within(qc_popup) { select @qc_people.fetch(first_name).full_name, from: "Assign to" }
end

# The Linked to button (the record's name) opens the menu that changes it
def qc_open_link_menu
  find("button.quick-capture-link").click unless page.has_css?("#quick_capture_chip .dropdown-menu.show", wait: 0)
  expect(page).to have_css("#quick_capture_chip .dropdown-menu.show")
end

When('I change the linked record to {string}') do |label|
  within(qc_popup) do
    qc_open_link_menu
    find(".dropdown-item", text: label).click
  end
end

Then('the change list should offer {string}') do |labels|
  within(qc_popup) do
    qc_open_link_menu
    labels.split(",").map(&:strip).each { |label| expect(page).to have_css(".dropdown-item", text: label) }
  end
end

Then('the change list should not offer {string}') do |label|
  within(qc_popup) do
    if page.has_css?("button.quick-capture-link", wait: 1)
      # Open the list unless an earlier step left it open (a second click would close it)
      qc_open_link_menu
      expect(page).to have_no_css(".dropdown-item", text: label)
    end
  end
end

When('I clear the linked record') do
  # Linked to menu → Just for me (there is no ✕ on the link: the header's only ✕ closes the popup)
  within(qc_popup) do
    qc_open_link_menu
    find(".dropdown-item", text: "Just for me").click
  end
end

When('I click {string} in the popup') do |label|
  within(qc_popup) { click_button label }
end

Then('the due date field should show {string}') do |which|
  date = case which
         when "today" then Date.current
         when "tomorrow" then Date.current + 1
         when "next Monday" then Date.current.next_occurring(:monday)
         end
  within(qc_popup) { expect(find("#quick_capture_task_fields input#task_due_date").value).to eq(I18n.l(date)) }
end

# X2 — what a tampered request would send: the hidden owner fields point at another firm's fund
When('I point the popup at the other firm\'s fund behind the screen') do
  within(qc_popup) do
    page.execute_script(<<~JS, @group_a_other_fund.id)
      document.querySelector("#quick_capture_task_form input[name='task[owner_type]']").value = "Fund"
      document.querySelector("#quick_capture_task_form input[name='task[owner_id]']").value = arguments[0]
    JS
  end
end

When('I open the quick capture popup address with owner {string} and id {string}') do |type, id|
  visit new_quick_capture_path(tab: "task", owner_type: type, owner_id: id)
end

When('I open the quick capture popup address for the capital call with the other firm\'s fund in its trail') do
  visit new_quick_capture_path(tab: "task", owner_type: "CapitalCall", owner_id: @capital_call.id,
                               trail: ["Fund:#{@fund.id}", "Fund:#{@group_a_other_fund.id}"])
end

Then('the popup should stay open showing {string}') do |message|
  within(qc_popup) { expect(page).to have_content(message, wait: 10) }
end

Then('the popup should close and the page should say {string}') do |message|
  expect(page).to have_no_css("#event_modal .modal.show", wait: 15)
  within("#user_alert") do
    expect(page).to have_content(message)
    expect(page).to have_link("View")
  end
end

Then('I should still be on that {word} page') do |which|
  path = which == "fund" ? fund_path(@fund) : capital_call_path(@capital_call) # "fund" or "capital_call"
  expect(page).to have_current_path(path, ignore_query: true)
end

When('I click View on the page alert') do
  within("#user_alert") { click_link "View" }
end

Then('I should see the task {string}') do |details|
  expect(page).to have_content(details, wait: 15)
end

# ---- Saved data ----------------------------------------------------------------------------------

def qc_last_task
  Task.order(:id).last
end

Then('a task {string} should be saved on {string}') do |details, owner_name|
  task = qc_last_task
  expect(task.details.to_plain_text.strip).to eq(details)
  expect(task.owner).to eq(qc_record(owner_name))
end

Then('it should be due {string} and assigned to {string}') do |which, first_name|
  task = qc_last_task
  expected = { "tomorrow" => Date.current + 1, "today" => Date.current }.fetch(which)
  expect(task.due_date).to eq(expected)
  expect(task.assigned_to).to eq(@qc_people.fetch(first_name))
end

Then('it should not be delayed') do
  expect(qc_last_task.delayed?).to be(false)
end

Then('{int} task(s) {string} should be saved') do |count, details|
  sleep 1 # a second, double submit would land after the first
  matching = Task.order(:id).select { |task| task.details.to_plain_text.strip == details }
  expect(matching.size).to eq(count)
end

Then('no task {string} should be saved') do |details|
  expect(Task.all.none? { |task| task.details.to_plain_text.strip == details }).to be(true)
end

Then('{string} should get the task assigned email') do |first_name|
  person = @qc_people.fetch(first_name)
  expect(Noticed::Notification.where(recipient: person, type: "TaskNotifier::Notification").count).to be >= 1
end

# ---- More options ----------------------------------------------------------------------------------

Then('the full task form should open with {string}, due {string}, assigned to {string}, for the fund') do |details, which, first_name|
  expect(page).to have_current_path(new_task_path, ignore_query: true, wait: 15)
  expect(find("trix-editor[input^='task_details']").text).to include(details)
  expected = { "tomorrow" => Date.current + 1 }.fetch(which)
  expect(find("input#task_due_date").value).to eq(I18n.l(expected))
  expect(page).to have_select("task[assigned_to_id]", selected: @qc_people.fetch(first_name).full_name)
  expect(page).to have_css("input[name='task[owner_type]'][value='Fund']", visible: :all)
  expect(page).to have_css("input[name='task[owner_id]'][value='#{@fund.id}']", visible: :all)
end

# ---- Query budgets -------------------------------------------------------------------------------

def qc_count_queries(&)
  count = 0
  counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
  ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &)
  count
end

Then('pressing {string} on the capital call page runs at most {int} database queries') do |key, budget|
  # H14 — everything the popup request does, from the key press until the popup is on screen
  count = qc_count_queries do
    find("#page_breadcrumbs").click
    qc_press(key)
    qc_popup
  end
  expect(count).to be <= budget, "Quick Capture popup: #{count} queries, budget #{budget}"
end

Then('opening Quick view runs at most {int} database queries') do |budget|
  # H15 — the sidebar's request, from the click until its three sections are on screen
  find('button[aria-label="Quick add"]').click
  count = qc_count_queries do
    within(".quick-capture-menu.show") { find(".dropdown-item", text: "Quick view").click }
    expect(page).to have_css(".quick-view.show #quick_view_tasks", wait: 15)
  end
  expect(count).to be <= budget, "Quick view: #{count} queries, budget #{budget}"
end

# ---- Investors and navigation ---------------------------------------------------------------------

When('I open the funds list as an investor') do
  visit funds_path
  expect(page).to have_css("#page_breadcrumbs", wait: 15)
end

Then('I should be on the tasks page') do
  expect(page).to have_current_path(tasks_path, ignore_query: true, wait: 15)
end

Then('I should see the access denied message') do
  expect(page).to have_content("Access Denied", wait: 15)
end

# ---- Notes (phase 2) -------------------------------------------------------------------------------

Given('my firm has the investor {string} with a note {string}') do |name, details|
  investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name:)
  @qc_investor = FactoryBot.create(:investor, entity: @entity, investor_entity:, investor_name: name)
  Note.create!(entity_id: @entity.id, user: @user, owner: @qc_investor, details:, on: Time.zone.today)
end

# X5 — same firm, but a fund this employee has no access to
Given('my firm also has the fund {string} that I cannot open') do |name|
  @qc_closed_fund = FactoryBot.create(:fund, entity: @entity, name:)
end

Given('I am signed in as an employee with access to the fund only') do
  @employee = FactoryBot.create(:user, entity: @entity, first_name: "Vera")
  @employee.update!(curr_role: "employee")
  AccessRight.create!(owner: @fund, entity_id: @fund.entity_id, user_id: @employee.id, notify: false)
  # Guard: the closed fund must be one this employee cannot open, or X5 proves nothing
  expect(FundPolicy.new(@employee, @qc_closed_fund).show?).to be(false)
  log_in(@employee)
  @user = @employee
end

Then('the {string} tab should be open') do |tab|
  within(qc_popup) do
    expect(page).to have_css("[role=tab].active", text: tab)
    expect(page).to have_css("form.quick-capture-form:not(.d-none)#quick_capture_#{tab.downcase}_form")
  end
end

When('I switch to the {string} tab') do |tab|
  within(qc_popup) { find("[role=tab]", text: tab).click }
end

When('I type the quick note {string}') do |text|
  step %(I type the quick task "#{text}")
end

Then('the open tab\'s text box should read {string}') do |text|
  within(qc_popup) { expect(find("form.quick-capture-form:not(.d-none) trix-editor").text).to eq(text) }
end

Then('a note {string} dated today should be saved on {string}') do |details, owner_name|
  note = Note.order(:id).last
  expect(note.details.to_plain_text.strip).to eq(details)
  expect(note.owner).to eq(qc_record(owner_name))
  expect(note.on).to eq(Time.zone.today)
end

Then('no note {string} should be saved') do |details|
  expect(Note.all.none? { |note| note.details.to_plain_text.strip == details }).to be(true)
end

When('I point the note at the fund I cannot open behind the screen') do
  within(qc_popup) do
    page.execute_script(<<~JS, @qc_closed_fund.id)
      document.querySelector("#quick_capture_note_form input[name='note[owner_type]']").value = "Fund"
      document.querySelector("#quick_capture_note_form input[name='note[owner_id]']").value = arguments[0]
    JS
  end
end

When('I open the notes list of the investor') do
  visit notes_path(owner_type: "Investor", owner_id: @qc_investor.id)
end

Then('I should see the note {string}') do |details|
  expect(page).to have_content(details, wait: 15)
end

Then('the popup should not name {string}') do |name|
  within(qc_popup) { expect(page).to have_no_content(name) }
end

Then('the full note form should open linked to {string} with {string}') do |label, details|
  expect(page).to have_current_path(new_note_path, ignore_query: true, wait: 15)
  expect(find_field("note_linked_record", disabled: true).value).to eq(label)
  expect(find("trix-editor[input^='note_details']").text).to include(details)
end

When('I save the full note form') do
  notes_before = Note.count
  click_button "Save"
  # The save is a form post: wait for its note, or the next step reads the database before it exists
  page.document.synchronize(15) do
    raise Capybara::ExpectationNotMet, "the note is not saved yet" unless Note.count > notes_before
  end
end

# ---- Events, palette and help (phase 3) ------------------------------------------------------------

def qc_event_day(days)
  Time.zone.today + days
end

When('I fill the quick event {string} in {int} days at {string}') do |title, days, clock|
  within(qc_popup) do
    fill_in "event[title]", with: title
    # The locale date box accepts an ISO date as typed (locale_date_controller)
    fill_in "event_start_date", with: qc_event_day(days).iso8601
    fill_in "event_start_clock", with: clock
    find("#event_start_clock").send_keys(:tab) # change → event-form keeps the length
  end
  @qc_event_days = days
end

When('I click the length {string}') do |label|
  within(qc_popup) { click_button label }
end

When('I set the quick event to end at {string}') do |clock|
  within(qc_popup) { fill_in "event_end_clock", with: clock }
end

Then('the popup should show the event ending at {string}') do |clock|
  within(qc_popup) { expect(find("#event_end_clock").value).to eq(clock) }
end

Then('an event {string} from {string} to {string} should be saved on {string}') do |title, from, to, owner_name|
  event = Event.order(:id).last
  expect(event.title).to eq(title)
  expect(event.owner).to eq(qc_record(owner_name))
  day = qc_event_day(@qc_event_days)
  expect(event.start_time).to eq(Time.zone.parse("#{day.iso8601} #{from}"))
  expect(event.end_time).to eq(Time.zone.parse("#{day.iso8601} #{to}"))
  expect(event.source).to eq("quick_capture")
end

Then('no event {string} should be saved') do |title|
  expect(Event.where(title:)).to be_empty
end

When('I type a {int} character task') do |length|
  @qc_long_text = ("Follow up on the LPAC minutes and the side letter " * 5).first(length)
  step %(I type the quick task "#{@qc_long_text}")
end

Then('the event title should hold its first {int} characters') do |length|
  within(qc_popup) { expect(find_field("event[title]").value).to eq(@qc_long_text.first(length)) }
end

When('I point the event at the other firm\'s fund behind the screen') do
  within(qc_popup) do
    page.execute_script(<<~JS, @group_a_other_fund.id)
      document.querySelector("#quick_capture_event_form input[name='event[owner_type]']").value = "Fund"
      document.querySelector("#quick_capture_event_form input[name='event[owner_id]']").value = arguments[0]
    JS
  end
end

When('I search the palette for {string} and press Enter') do |text|
  find("#page_breadcrumbs").click
  qc_press("Control+k")
  expect(page).to have_css(".app-palette.show", wait: 10)
  # Like a user: type once the search box has the cursor (the palette focuses it when shown)
  expect(page).to have_css(".app-palette input:focus", wait: 10)
  page.driver.with_playwright_page do |playwright_page|
    playwright_page.keyboard.type(text)
    playwright_page.keyboard.press("Enter")
  end
end

Then('the keyboard shortcuts help should list {string}') do |entries|
  within(".app-shortcuts.show") do
    entries.split(",").map(&:strip).each { |entry| expect(page).to have_content(entry) }
  end
end

When('I open the keyboard shortcuts help') do
  find("#page_breadcrumbs").click
  qc_press("?")
  expect(page).to have_css(".app-shortcuts.show", wait: 10)
end

Then('the Quick menu should show the keys {string}') do |keys|
  within(".quick-capture-menu.show") do
    keys.split(",").map(&:strip).each { |key| expect(page).to have_css(".badge", text: key, exact_text: true) }
  end
end

# ---- Quick view sidebar --------------------------------------------------------------------------

def qc_quick_view
  find(".quick-view.show", wait: 15)
end

# "Tasks" → #quick_view_tasks, "Upcoming events" → #quick_view_events
def qc_section(name)
  "#quick_view_#{name.downcase.split.last}"
end

When('I open Quick view') do
  find('button[aria-label="Quick add"]').click
  within(".quick-capture-menu.show") { find(".dropdown-item", text: "Quick view").click }
  qc_quick_view
end

Given('the fund has open tasks due in {string} days and {int} done task(s)') do |days, done|
  days.split(",").map(&:strip).each do |offset|
    Task.create!(entity_id: @entity.id, for_entity_id: @entity.id, user: @user, owner: @fund,
                 details: "Task due +#{offset}", due_date: Time.zone.today + offset.to_i, send_notification_flag: false)
  end
  done.times do |i|
    Task.create!(entity_id: @entity.id, for_entity_id: @entity.id, user: @user, owner: @fund,
                 details: "Done task #{i + 1}", due_date: Time.zone.today, completed: true, send_notification_flag: false)
  end
end

Given('the fund has events in {string} days') do |days|
  days.split(",").map(&:strip).each do |offset|
    start = (Time.zone.today + offset.to_i).in_time_zone.change(hour: 10)
    Event.create!(entity_id: @entity.id, user: @user, owner: @fund, title: "Event #{offset}",
                  start_time: start, end_time: start + 1.hour)
  end
end

Given('the fund has a note {string} tagged {string}') do |details, tags|
  Note.create!(entity_id: @entity.id, user: @user, owner: @fund, details:, tags:, on: Time.zone.today)
end

Then('the Quick view {string} section should list, in order, {string}') do |section, items|
  within(qc_quick_view) do
    within(qc_section(section)) do
      expect(page).to have_css("ul > li a", minimum: 1, wait: 15)
      expect(all("ul > li a").map(&:text)).to eq(items.split(",").map(&:strip))
    end
  end
end

Then('the Quick view {string} section should say {string}') do |section, text|
  within(qc_quick_view) { within(qc_section(section)) { expect(page).to have_content(text, wait: 15) } }
end

When('I click {string} in the Quick view {string} section') do |label, section|
  within(qc_quick_view) { within(qc_section(section)) { click_link_or_button label } }
end

When("I open the Quick view address for the other firm's fund") do
  visit quick_view_quick_capture_path(owner_type: "Fund", owner_id: @group_a_other_fund.id)
end

Then("Quick view should say it can't show the record") do
  within(qc_quick_view) do
    expect(page).to have_css("#quick_view_not_found")
    expect(page).to have_no_content(@group_a_other_fund.name)
  end
end

When('I pick the tag {string} from the note tags dropdown') do |tag|
  within(qc_popup) do
    find("#quick_capture_note_form .input-group .dropdown-toggle").click
    find("#quick_capture_note_tag_list .dropdown-item", text: tag).click
  end
end

Then('the note tags box should read {string}') do |text|
  within(qc_popup) { expect(find_field("note[tags]").value).to eq(text) }
end

Then('a note {string} tagged {string} should be saved on {string}') do |details, tags, owner_name|
  note = Note.order(:id).last
  expect(note.details.to_plain_text.strip).to eq(details)
  expect(note.tags).to eq(tags)
  expect(note.owner).to eq(qc_record(owner_name))
end

When('I press Escape on the page') do
  # The focus is on the page, not in the sidebar (it has no focus trap)
  find("#page_breadcrumbs").click
  qc_press("Escape")
end

Then('Quick view should be closed') do
  expect(page).to have_no_css(".quick-view.show", wait: 10)
end

Then('Quick view should be open') do
  qc_quick_view
end

Then('the Quick view fund deadlines should list {string}') do |text|
  within(qc_quick_view) do
    expect(page).to have_css("#quick_view_deadlines", wait: 15)
    expect(find("#quick_view_events")).to have_link(text)
  end
end

# ---- Subclass records (E20) ----------------------------------------------------------------------

Given('the investor has an individual KYC {string}') do |full_name|
  # An IndividualKyc - stored in investor_kycs, and as "InvestorKyc" in any owner_type pointing at it
  kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @qc_investor, full_name:, kyc_type: "Individual")
  # The factory always builds the base class; make the row an IndividualKyc, as KYC onboarding does
  kyc.update_column(:type, "IndividualKyc")
  @qc_kyc = InvestorKyc.find(kyc.id)
  expect(@qc_kyc).to be_a(IndividualKyc)
end

# Named "individual" so it does not clash with kra_lookup_steps.rb's "I open the KYC's page" (a different KYC)
When("I open the individual KYC's page") do
  visit investor_kyc_path(@qc_kyc)
  expect(page).to have_css("#quick-capture-menu", wait: 20)
end

Then('the task {string} should be stored on the KYC under its base type') do |details|
  task = Task.order(:id).last
  expect(task.details.to_plain_text.strip).to eq(details)
  expect([task.owner_type, task.owner_id]).to eq(["InvestorKyc", @qc_kyc.id])
end

# ---- Valuations, approvals, the company (E22, H24, H25, X10) -----------------------------------

Given('approvals are switched on for my firm and me') do
  @entity.permissions.set(:enable_approvals)
  @entity.save!
  @user.permissions.set(:enable_approvals)
  @user.save!
end

def qc_named_record(name)
  { "approval" => @approval, "valuation" => @valuation_record, "company" => @entity,
    "other firm's company" => @group_a_other_fund&.entity }.fetch(name)
end

When('I open the quick capture popup address for the {word}') do |name|
  record = qc_named_record(name)
  visit new_quick_capture_path(tab: "task", owner_type: record.class.polymorphic_name, owner_id: record.id)
end

When("I open the quick capture popup address for the other firm's company") do
  record = qc_named_record("other firm's company")
  visit new_quick_capture_path(tab: "task", owner_type: "Entity", owner_id: record.id)
end

Then('the quick capture popup should be linked to the {word}') do |name|
  record = qc_named_record(name)
  label = record.respond_to?(:name) && record.name.present? ? record.name.to_s : record.to_s
  within(qc_popup) { expect(find("[data-quick-capture-target='chipLabel']").text).to eq(label) }
end

Then('the task {string} should be saved on the {word}') do |details, name|
  # The save is a background request: wait for it rather than read the table straight away
  task = nil
  Timeout.timeout(10) do
    sleep 0.2 until (task = Task.order(:id).last) && task.details.to_plain_text.strip == details
  end
  expect(task.details.to_plain_text.strip).to eq(details)
  expect(task.owner).to eq(qc_named_record(name))
end

When("I open my company's page") do
  visit entity_path(@entity)
  expect(page).to have_css("#quick-capture-menu", wait: 15)
end

Then('the popup should close and the page should say the task was added to my company') do
  step %(the popup should close and the page should say "Task added to #{@entity.name}")
end

# ---- The lists on screen refresh after a Quick add (H26–H28) ---------------------------------------

# A mark on <body>: a full reload or a Turbo visit replaces <body> and drops it, a frame redraw
# (custom/refresh_open_lists.js) keeps it
def qc_mark_page
  page.execute_script("document.body.dataset.qcSamePage = '1'")
end

def qc_expect_same_page
  expect(page.evaluate_script("document.body.dataset.qcSamePage")).to eq("1")
end

When('I open the tasks list') do
  visit tasks_path
  expect(page).to have_css("#quick-capture-menu", wait: 15)
  qc_mark_page
end

When('I open the notes list') do
  visit notes_path
  expect(page).to have_css("#quick-capture-menu", wait: 15)
  qc_mark_page
end

When("I open the fund's Calendar tab") do
  visit fund_path(@fund)
  click_link "Manage"
  find("#fund_calendar_tab").click
  # The lazy tab has loaded its calendar
  within("#calendar-tab") { expect(page).to have_css(".events-calendar--embedded", wait: 15) }
  qc_mark_page
end

# The /tasks page's stat card (the counters controller counts up to the value)
Then('the {string} task card should show {int}') do |title, count|
  within("turbo-frame#tasks_stats [data-task-stat-title='#{title}']") do
    expect(page).to have_css("[data-counters-target='output']", exact_text: count.to_s, wait: 15)
  end
end

Then('the tasks list should show {string} without the page reloading') do |details|
  within("turbo-frame#tasks_frame") { expect(page).to have_content(details, wait: 15) }
  qc_expect_same_page
end

Then('the notes list should show {string} without the page reloading') do |details|
  within("turbo-frame#notes_frame") { expect(page).to have_content(details, wait: 15) }
  qc_expect_same_page
end

Then("the fund's calendar should show {string} without the page reloading") do |title|
  within("#calendar-tab turbo-frame#events_calendar") { expect(page).to have_css(".event-chip", text: title, wait: 15) }
  qc_expect_same_page
end

# H29 — the investor page opened on its Tasks tab, as a ?tab= link does
When('I open the Tasks tab of the investor') do
  visit investor_path(@qc_investor, tab: "tasks-tab")
  # The lazy tab has loaded its list
  within("#tasks-tab") { expect(page).to have_content("New Task", wait: 15) }
  qc_mark_page
end

Then("the investor's Tasks tab should show {string} without the page reloading") do |details|
  within("#tasks-tab turbo-frame#task_list") { expect(page).to have_content(details, wait: 15) }
  qc_expect_same_page
end

# ---- A contact's page: notes and tasks recorded with the contact (H30, H31, E23) --------------------

Given('the investor has the contact {string}') do |full_name|
  first_name, last_name = full_name.split(" ", 2)
  @qc_contact = InvestorAccess.create!(investor: @qc_investor, entity: @entity, first_name:, last_name:,
                                       email: "#{first_name.downcase}.#{SecureRandom.hex(3)}@example.com",
                                       approved: false)
end

When('I open the contact page of {string}') do |_full_name|
  visit investor_access_path(@qc_contact)
  # The Notes tab is open by default; bring it on screen so its lazy list loads (show_contact_tabs,
  # lp_crm_steps.rb), then wait for it
  show_contact_tabs
  within("#notes-tab") { expect(page).to have_content("New Note", wait: 15) }
  qc_mark_page
end

When("I open the contact's Tasks tab") do
  within("#investor_access_tabs") { click_on "Tasks" }
  within("#tasks-tab") { expect(page).to have_content("New Task", wait: 15) }
end

Then('the popup should say it is with {string}') do |full_name|
  within(qc_popup) { expect(page).to have_css("[data-quick-capture-target='touchPointLabel']", text: "with #{full_name}") }
end

Then('the popup should not say it is with {string}') do |full_name|
  within(qc_popup) { expect(page).to have_no_content("with #{full_name}") }
end

Then("the contact's Notes tab should show {string} without the page reloading") do |details|
  within("#notes-tab turbo-frame#notes_frame") { expect(page).to have_content(details, wait: 15) }
  qc_expect_same_page
end

Then("the contact's Tasks tab should show {string} without the page reloading") do |details|
  within("#tasks-tab turbo-frame#task_list") { expect(page).to have_content(details, wait: 15) }
  qc_expect_same_page
end

Then('the {word} {string} should be recorded on the investor with the contact {string}') do |kind, details, _full_name|
  item = (kind == "note" ? Note : Task).order(:id).last
  expect(item.details.to_plain_text.strip).to eq(details)
  expect(item.owner).to eq(@qc_investor)
  expect(item.touch_point).to eq(@qc_contact)
end

Then('the note {string} should be recorded with no contact') do |details|
  note = Note.order(:id).last
  expect(note.details.to_plain_text.strip).to eq(details)
  expect(note.touch_point_id).to be_nil
end
