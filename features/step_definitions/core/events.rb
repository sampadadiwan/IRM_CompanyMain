# Events: the calendar adds / edits / deletes in a popup (event_modal turbo frame) and redraws
# itself by turbo_stream, so these steps wait on the popup and the calendar rather than pages.

def event_popup
  find(".event-modal.show", wait: 10)
end

def deal_for_events
  @deal || Deal.last
end

Given('I create an event for deal') do
  # The breadcrumb "+" Quick menu → "Add event" opens Quick Capture's Event tab for this deal;
  # its "More options" opens the full new-event popup (quick-capture-notes-tasks-events D6, B12)
  find('button[aria-label="Quick add"]').click
  find('a[aria-label="Add event"]').click
  within(event_popup) { click_button "More options" }
  # The full form (description, attendees) replaces the Quick Capture popup in the same frame
  expect(page).to have_css("#event_form", wait: 15)
  event_popup
end

Given("I add an event for today's date") do
  within(event_popup) do
    fill_in "Title", with: "Sample Event"
    fill_in "Description", with: "This is a sample event."
    click_button "Save"
  end
end

Given("I click on the Sample Event and validate the event creation") do
  expect(page).to have_content("Event was successfully created.")
  expect(page).to have_no_css(".event-modal.show")
  expect(Event.count).to(eq(1))
  event = Event.last
  expect(event.title).to eq("Sample Event")
  expect(event.owner).to eq(deal_for_events)

  visit(events_path(owner_type: "Deal", owner_id: event.owner_id, date: event.start_time.to_date.iso8601))
  find(".event-chip", text: "Sample Event").click
  within(event_popup) do
    expect(page).to have_content("Sample Event")
    expect(page).to have_content("This is a sample event.")
    expect(page).to have_content(I18n.l(event.start_time.to_date, format: :long))
  end
end

When('I open the calendar for the deal') do
  visit(events_path(owner_type: "Deal", owner_id: deal_for_events.id))
  expect(page).to have_css("turbo-frame#events_calendar")
end

When('I click add on today in the month calendar') do
  within(".event-month__day.is-today") do
    find("a.event-add", visible: :all).click
  end
  event_popup
end

When('I save the event {string} ending before it starts') do |title|
  within(event_popup) do
    fill_in "Title", with: title
    find("#event_start_clock").set("10:00")
    find("#event_end_clock").set("09:00")
    click_button "Save"
  end
end

Then('I should see the event error {string}') do |message|
  within(event_popup) { expect(page).to have_content(message) }
  expect(Event.count).to eq(0)
end

When('I save the event {string} from {word} to {word} with a follow-up task') do |title, from, to|
  within(event_popup) do
    fill_in "Title", with: title
    find("#event_start_clock").set(from)
    find("#event_end_clock").set(to)
    find("label[for='event_create_follow_up_task']").click
    click_button "Save"
  end
  expect(page).to have_no_css(".event-modal.show")
end

When('I save the all-day event {string}') do |title|
  within(event_popup) do
    fill_in "Title", with: title
    find("label[for='event_all_day']").click
    click_button "Save"
  end
  expect(page).to have_no_css(".event-modal.show")
end

Then('the calendar should show the event {string}') do |title|
  within("turbo-frame#events_calendar") { expect(page).to have_css(".event-chip", text: title) }
end

Then('the calendar should not show the event {string}') do |title|
  within("turbo-frame#events_calendar") { expect(page).to have_no_css(".event-chip", text: title) }
end

Then('the event {string} should have {int} follow-up task due today') do |title, count|
  event = Event.find_by!(title:)
  expect(event.tasks.count).to eq(count)
  expect(event.tasks.first.due_date).to eq(Time.zone.today)
end

When('I open the event {string} on the calendar') do |title|
  find(".event-chip", text: title).click
  event_popup
end

Then('the event popup should show {string} and the deal') do |title|
  within(event_popup) do
    expect(page).to have_content(title)
    expect(page).to have_content(deal_for_events.name)
  end
end

When('I edit the event title to {string}') do |title|
  within(event_popup) { click_link "Edit" }
  within(event_popup) do
    expect(page).to have_field("Title")
    fill_in "Title", with: title
    click_button "Save"
  end
  expect(page).to have_no_css(".event-modal.show")
end

Then('the event {string} follow-up task should read {string}') do |title, details|
  expect(Event.find_by!(title:).tasks.first.details.to_plain_text.strip).to eq(details)
end

When('I delete the event from its popup') do
  within(event_popup) do
    click_button "Delete"
    expect(page).to have_content("Immediate Actions")
    find("form.d-inline button.btn-danger").click
  end
end

Then('there should be no events or event tasks') do
  expect(Event.count).to eq(0)
  expect(Task.where(owner_type: "Event").count).to eq(0)
end

When('I switch the calendar to the week view') do
  within("turbo-frame#events_calendar") { click_link "Week" }
  expect(page).to have_css(".event-grid")
end

Then('the all-day strip should show the event {string}') do |title|
  within(".event-grid__allday") { expect(page).to have_css(".event-chip", text: title) }
end

# ── Fund deadlines, remind-me icon, calendar subscription ───────────────────

# The feed is an .ics download - a browser visit would save a file - so it is fetched in-process
def fetch_calendar_feed(path)
  session = ActionDispatch::Integration::Session.new(Rails.application)
  session.host! Capybara.current_session.server&.host || "localhost"
  session.get(path)
  session.response
end

When("I open the fund calendar for the capital call's due date") do
  fund = @capital_call.fund
  visit(events_path(owner_type: "Fund", owner_id: fund.id, date: @capital_call.due_date.iso8601))
  expect(page).to have_css("turbo-frame#events_calendar")
end

Then('the calendar should show the capital call due date as a fund deadline') do
  within(".event-month__day[data-date='#{@capital_call.due_date.iso8601}']") do
    expect(page).to have_css(".event-chip--deadline", text: @capital_call.name)
  end
end

# The on/off switch became the Deadlines menu (one tick box per kind): untick Capital calls
When('I switch off fund deadlines') do
  within("turbo-frame#events_calendar") do
    find("#deadline_sources_menu").click
    find("label[for='deadline_source_calls']").click
    # Ticking submits the filter form and redraws the calendar (closing the menu); wait for the
    # redrawn box to come back unticked
    expect(page).to have_unchecked_field("deadline_source_calls", visible: :all)
  end
end

Then('the calendar should not show the capital call deadline') do
  within("turbo-frame#events_calendar") { expect(page).to have_no_css(".event-chip--deadline") }
end

When('I open the capital call and click the remind-me icon') do
  visit(capital_call_path(@capital_call))
  # The due date (and its remind-me icon) is inside the "Call: …" ToggleCard, which ships collapsed
  # (capital_calls/_show.html.erb, state: "closed") - expand it the way a user would
  find(".toggle-card-title", text: "Call: #{@capital_call.name}").click
  expect(page).to have_css(".show_calls.show")
  find("a.event-remind-link").click
  event_popup
end

Then('the event popup should be prefilled for the capital call') do
  within(event_popup) do
    expect(page).to have_field("Title", with: "Capital call due: #{@capital_call.name}")
    expect(find("#event_all_day", visible: :all)).to be_checked
    expect(page).to have_select("Email reminder", selected: "1 day before")
  end
end

When('I save the prefilled reminder') do
  within(event_popup) { click_button "Save" }
  expect(page).to have_no_css(".event-modal.show")
end

Then('the reminder event should be recorded as created from {string}') do |source|
  event = Event.find_by!(title: "Capital call due: #{@capital_call.name}")
  expect(event.source).to eq(source)
  expect(event.owner).to eq(@capital_call.fund)
  expect(event.all_day).to be(true)
  expect(event.start_time.to_date).to eq(@capital_call.due_date)
end

When('I open the calendar subscription popup') do
  visit(events_path)
  click_link "Subscribe"
  within(event_popup) { @feed_url = find("#calendar_feed_url").text.strip }
  expect(@feed_url).to end_with(".ics")
end

Then('my calendar feed should list the reminder and the capital call deadline') do
  response = fetch_calendar_feed(URI(@feed_url).path)
  expect(response.status).to eq(200)
  expect(response.media_type).to eq("text/calendar")
  body = response.body.gsub("\r\n ", "") # unfold RFC 5545 continuation lines
  expect(body).to include("SUMMARY:Capital call due: #{@capital_call.name}")
  # Deadline UIDs carry the date (one per occurrence - a recurring obligation has several)
  expect(body).to include("UID:capital_call-#{@capital_call.id}-#{@capital_call.due_date.strftime('%Y%m%d')}@")
end

When('I reset my calendar link') do
  within(event_popup) do
    click_button "Reset link"
    expect(page).to have_content("Immediate Actions")
    click_button "Make a new link"
  end
  within(event_popup) { expect(page).to have_content("New link created") }
end

Then('my old calendar feed link should no longer work') do
  expect(fetch_calendar_feed(URI(@feed_url).path).status).to eq(404)
end

# ── Side letter obligations as fund deadlines ───────────────────────────────

def create_calendar_obligation(title, attrs)
  # The :side_letter factory builds its document without a user (documents require one), so make the
  # document here the way side_letter_obligation_steps.rb does, and hand it to the side letter
  @side_letter ||= begin
    document = FactoryBot.create(:document, entity: @entity, owner: @commitment, name: "Side Letter",
                                            folder: @commitment.document_folder, user: @user)
    FactoryBot.create(:side_letter, capital_commitment: @commitment, entity: @entity, document:)
  end
  FactoryBot.create(:side_letter_obligation, { side_letter: @side_letter, entity: @entity, title:,
                                               review_status: "approved", status: "active" }.merge(attrs))
end

Given('the fund has an approved quarterly obligation {string} due in {int} days') do |title, days|
  create_calendar_obligation(title, next_due_date: Time.zone.today + days, frequency_rrule: "FREQ=QUARTERLY;INTERVAL=1")
end

Given('the fund has an approved one-off obligation {string} overdue by {int} days owned by me') do |title, days|
  create_calendar_obligation(title, next_due_date: Time.zone.today - days, trigger_type: "one_time",
                                    frequency_rrule: nil, owner_user: @user, owner_team: nil)
end

When("I open the fund's calendar on the month of the obligation {string}") do |title|
  obligation = SideLetterObligation.find_by!(title:)
  visit(events_path(owner_type: "Fund", owner_id: @fund.id, date: obligation.next_due_date.iso8601))
  expect(page).to have_css("turbo-frame#events_calendar")
end

Then('the calendar should show the obligation {string} as a deadline') do |title|
  obligation = SideLetterObligation.find_by!(title:)
  within(".event-month__day[data-date='#{obligation.next_due_date.iso8601}']") do
    expect(page).to have_css(".event-chip--deadline[data-deadline-kind='obligation']", text: title)
  end
end

Then('the calendar should show the obligation {string} as an overdue deadline') do |title|
  obligation = SideLetterObligation.find_by!(title:)
  within(".event-month__day[data-date='#{obligation.next_due_date.iso8601}']") do
    expect(page).to have_css(".event-chip--deadline.event-chip--overdue", text: title)
  end
end

Then('the calendar should not show the obligation {string}') do |title|
  within("turbo-frame#events_calendar") { expect(page).to have_no_css(".event-chip--deadline", text: title) }
end

When('I switch on {string} on the calendar') do |label|
  within("turbo-frame#events_calendar") { find("label", text: label).click }
  expect(page).to have_css("turbo-frame#events_calendar")
end

When('I untick {string} under Deadlines') do |label|
  within("turbo-frame#events_calendar") do
    find("#deadline_sources_menu").click
    find("label", text: label).click
  end
end
