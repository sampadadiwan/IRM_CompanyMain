# Events: the calendar adds / edits / deletes in a popup (event_modal turbo frame) and redraws
# itself by turbo_stream, so these steps wait on the popup and the calendar rather than pages.

def event_popup
  find(".event-modal.show", wait: 10)
end

def deal_for_events
  @deal || Deal.last
end

Given('I create an event for deal') do
  # Breadcrumb calendar menu → "Add an event" opens the new-event popup for this deal
  find('button[aria-label="Events"]').click
  find('a[aria-label="Add an event"]').click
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
