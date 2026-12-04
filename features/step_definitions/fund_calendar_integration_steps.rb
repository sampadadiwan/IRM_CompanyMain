# Steps for features/misc/fund_calendar_integrations.feature (and the fund-page calendar scenario in
# events.feature). Most drive the services directly: Event callbacks, EventReminderJob,
# FundDeadlines, WeeklyTaskDigest / TaskDigestMailer and the AI tools. Jobs run inline in Cucumber
# (features/support/active_job_inline_patch.rb), so a reminder is sent as soon as it is scheduled.

def calendar_person(name)
  name == "I" ? @user : @calendar_people.fetch(name)
end

def calendar_mails(person, subject)
  ActionMailer::Base.deliveries.select { |m| Array(m.to).include?(person.email) && m.subject == subject }
end

def next_week_midweek
  (Time.zone.today + 1.week).beginning_of_week + 2
end

# ── Setup ─────────────────────────────────────────────────────────────────────────────────

Given('there is a fund for my company') do
  @fund = FactoryBot.create(:fund, entity: @entity)
end

Given('there is another user {string} in my company') do |name|
  @calendar_people ||= {}
  @calendar_people[name] = FactoryBot.create(:user, entity: @entity, first_name: name,
                                                    email: "#{name.downcase}.#{SecureRandom.hex(3)}@calendar.example")
end

Given('the fund has the event {string} in {int} days') do |title, days|
  start = (Time.zone.now + days.days).change(hour: 11, min: 0)
  @event = Event.create!(title:, owner: @fund, user: @user, entity_id: @entity.id, start_time: start, end_time: start + 1.hour)
end

Given('the fund has the event {string} next week') do |title|
  start = next_week_midweek.in_time_zone.change(hour: 11)
  Event.create!(title:, owner: @fund, user: @user, entity_id: @entity.id, start_time: start, end_time: start + 1.hour)
end

Given('I have a task due next week') do
  task = Task.new(details: "Prepare the quarterly pack", entity_id: @entity.id, for_entity_id: @entity.id,
                  user: @user, assigned_to: @user, owner: @fund, due_date: next_week_midweek)
  task.send_notification_flag = false
  task.save!
end

Given('the fund has a capital call {string} due next week') do |name|
  @capital_call = FactoryBot.create(:capital_call, fund: @fund, entity: @entity, name:,
                                                   due_date: next_week_midweek, call_date: Time.zone.today)
end

Given('the fund has an approved one-off obligation {string} due next week') do |title|
  create_calendar_obligation(title, next_due_date: next_week_midweek, trigger_type: "one_time",
                                    frequency_rrule: nil, owner_user: @user, owner_team: nil)
end

# ── Invitations and reminders ─────────────────────────────────────────────────────────────

When('I add the fund event {string} in {int} days with {string} invited and a {int} minute reminder') do |title, days, name, minutes|
  ActionMailer::Base.deliveries.clear
  start = (Time.zone.now + days.days).change(hour: 11, min: 0)
  @event = Event.create!(title:, owner: @fund, user: @user, entity_id: @entity.id, start_time: start,
                         end_time: start + 1.hour, reminder_minutes: minutes, attendee_ids: [calendar_person(name).id])
end

When('I add the fund event {string} in {int} days with {string} invited and no reminder') do |title, days, name|
  ActionMailer::Base.deliveries.clear
  start = (Time.zone.now + days.days).change(hour: 11, min: 0)
  @event = Event.create!(title:, owner: @fund, user: @user, entity_id: @entity.id, start_time: start,
                         end_time: start + 1.hour, attendee_ids: [calendar_person(name).id])
end

When('{string} is added to the event {string}') do |name, title|
  event = Event.find_by!(title:)
  event.attendee_ids = event.attendee_ids + [calendar_person(name).id]
end

Then('{string} should get {int} email(s) {string}') do |name, count, subject|
  expect(calendar_mails(calendar_person(name), subject).size).to eq(count)
end

Then('{string} should get {int} email(s) {string} with an .ics attachment') do |name, count, subject|
  mails = calendar_mails(calendar_person(name), subject)
  expect(mails.size).to eq(count)
  mails.each { |mail| expect(mail.attachments.map(&:filename)).to include(a_string_ending_with(".ics")) }
end

Then('I should get {int} email(s) {string}') do |count, subject|
  expect(calendar_mails(@user, subject).size).to eq(count)
end

When('the reminder job runs again for {string}') do |title|
  event = Event.find_by!(title:)
  EventReminderJob.perform_now(event.id, event.start_time.to_i, event.reminder_minutes)
end

When('the event {string} is renamed to {string}') do |title, new_title|
  Event.find_by!(title:).update!(title: new_title)
end

When('the event {string} is moved to {int} days from now at {int}:00') do |title, days, hour|
  event = Event.find_by!(title:)
  @stale_reminder = [event.id, event.start_time.to_i, event.reminder_minutes]
  expect(event.move_to(Time.zone.today + days, hour:)).to be(true)
end

When('the stale reminder for {string} from before the move runs') do |_title|
  EventReminderJob.perform_now(*@stale_reminder)
end

# ── Compliance deadlines (Horizon world: features/step_definitions/compliance/compliance_world.rb) ──

def compliance_deadlines_on(date, name, mine: false, fund_name: nil)
  user = cmp_user(name)
  fund_ids = fund_name ? [cmp_fund(fund_name).id] : nil
  travel_to(Time.zone.parse("#{date} 12:00")) do
    FundDeadlines.new(user, fund_ids:, mine:).between(Date.parse("2026-10-01"), Date.parse("2027-01-31"))
  end
end

Then('on {string} {string} sees the duty as a {string} fund deadline of {string} on {string}') do |date, name, state, fund_name, due|
  deadline = compliance_deadlines_on(date, name, fund_name:).find { |d| d.kind == :compliance_duty && d.record == @duty }
  expect(deadline).to be_present
  expect(deadline.date).to eq(Date.parse(due))
  expect(deadline.state).to eq(state.to_sym)
  expect(deadline.fund.name).to eq(fund_name)
end

Then('on {string} {string} does not see the duty as a fund deadline') do |date, name|
  expect(compliance_deadlines_on(date, name).map(&:record)).not_to include(@duty.reload)
end

Then('on {string} {string} sees every open register item of {string} as a fund deadline on its fix-by date') do |date, name, fund_name|
  items = ComplianceRegisterItem.open_items.where(fund_id: cmp_fund(fund_name).id).where.not(fix_by: nil).to_a
  expect(items).not_to be_empty
  deadlines = compliance_deadlines_on(date, name, fund_name:).select { |d| d.kind == :register_item }
  items.select { |i| i.fix_by.between?(Date.parse("2026-10-01"), Date.parse("2027-01-31")) }.each do |item|
    expect(deadlines.map { |d| [d.record.id, d.date] }).to include([item.id, item.fix_by])
  end
end

def register_item_named(check_name)
  ComplianceRegisterItem.open_items.find { |item| item.check_name == check_name } ||
    raise("No open register item #{check_name.inspect}")
end

Then('on {string} with only mine {string} sees the duty but not the {string} item') do |date, name, check_name|
  records = compliance_deadlines_on(date, name, mine: true).map(&:record)
  expect(records).to include(@duty)
  expect(records).not_to include(register_item_named(check_name))
end

Then('on {string} with only mine {string} sees the {string} item but not the duty') do |date, name, check_name|
  records = compliance_deadlines_on(date, name, mine: true).map(&:record)
  expect(records).to include(register_item_named(check_name))
  expect(records).not_to include(@duty)
end

Given('{string} is a Horizon user without compliance access') do |name|
  cmp_user!(horizon, name, viewer: false)
end

Then('on {string} {string} sees no compliance fund deadlines') do |date, name|
  kinds = compliance_deadlines_on(date, name).map(&:kind)
  expect(kinds & %i[compliance_duty register_item]).to be_empty
end

# ── Weekly digest ─────────────────────────────────────────────────────────────────────────

When('my weekly task digest is sent') do
  ActionMailer::Base.deliveries.clear
  TaskDigestMailer.with(user_id: @user.id, entity_id: @entity.id, as_of: Time.zone.today.iso8601).weekly_digest.deliver_now
  @digest_mail = ActionMailer::Base.deliveries.last
  expect(@digest_mail).to be_present
end

def digest_fund_section
  html = (@digest_mail.html_part || @digest_mail).body.to_s
  start = html.index("Fund calendar next week")
  expect(start).to be_present
  section = html[start..]
  section[0, section.index("Open task board") || section.size]
end

Then('the digest should have a {string} section listing {string} and {string}') do |_heading, first, second|
  section = digest_fund_section
  expect(section).to include(first)
  expect(section).to include(CGI.escapeHTML(second))
end

Then("the digest's {string} section should not list {string}") do |_heading, text|
  expect(digest_fund_section).not_to include(text)
end

# ── AI tools ──────────────────────────────────────────────────────────────────────────────

When('on {string} {string} calls list_fund_deadlines for {string} with query {string}') do |date, name, fund_name, json|
  travel_to(Time.zone.parse("#{date} 12:00")) do
    response = ListFundDeadlinesTool.call(server_context: { user: cmp_user(name) }, fund_ids: [cmp_fund(fund_name).id],
                                          query: JSON.parse(json))
    @tool_answer = JSON.parse(response.content.first[:text])
  end
end

When('on {string} the Fund Assistant of {string} lists deadlines with query {string}') do |date, name, json|
  travel_to(Time.zone.parse("#{date} 12:00")) do
    tool = FundAssistantTools::ListFundDeadlines.new(FundAssistantDataManager.new(user: cmp_user(name)))
    @tool_answer = JSON.parse(tool.execute(query: JSON.parse(json)))
  end
end

When('I call list_fund_events for my fund with query {string}') do |json|
  response = ListFundEventsTool.call(server_context: { user: @user }, fund_ids: [@fund.id], query: JSON.parse(json))
  @tool_answer = JSON.parse(response.content.first[:text])
end

Then('the tool answer should list a {string} deadline on {string} in state {string} linking to the duties list') do |kind, date, state|
  expect(@tool_answer).to be_a(Array)
  row = @tool_answer.find { |r| r["kind"] == kind && r["date"] == date }
  expect(row).to be_present
  expect(row["state"]).to eq(state)
  expect(row["view_link"]).to start_with("/compliance/duties")
end

Then('the tool answer should be an error mentioning {string}') do |fragment|
  expect(@tool_answer).to be_a(Hash)
  expect(@tool_answer["error"].to_s).to include(fragment)
end

Then('the tool answer should list the event {string} with its fund and a link') do |title|
  expect(@tool_answer).to be_a(Array)
  row = @tool_answer.find { |r| r["title"] == title }
  expect(row).to be_present
  expect(row["fund"]).to eq(@fund.name)
  expect(row["view_link"]).to eq("/events/#{Event.find_by!(title:).id}")
end

# ── Fund page: breadcrumb badge and Manage → Calendar (browser; events.feature) ───────────

# "I visit the fund page" is defined in financial_statement_steps.rb (visits fund_path(@fund) and
# waits for the tab bar) - reused, not redefined.

Then('the fund page calendar button should show {int} upcoming item(s)') do |count|
  expect(page).to have_css(".events-badge", text: count.to_s)
end

When('I open the fund page calendar menu') do
  # The fund's coming-up events and deadlines moved from the + menu into Quick view
  # (quick-capture-notes-tasks-events B24): open it from the + (Quick add) menu
  find('button[aria-label="Quick add"]').click
  within(".quick-capture-menu.show") { find(".dropdown-item", text: "Quick view").click }
  expect(page).to have_css(".quick-view.show #quick_view_events", wait: 15)
end

Then('the menu should list {string} with its date on the next line') do |title|
  event = Event.find_by!(title:)
  within(".quick-view.show #quick_view_events") do
    item = find("li", text: title)
    expect(item).to have_link(title)
    # The calendar tile shows the day; the line under the title shows the time
    expect(item).to have_content(event.start_time.day.to_s)
  end
end

When('I open {string} from the fund page calendar menu') do |title|
  within(".quick-view.show #quick_view_events") { click_link title }
  event_popup
end

Then('the event popup should show {string} and the fund') do |title|
  within(event_popup) do
    expect(page).to have_content(title)
    expect(page).to have_content(@fund.name)
  end
end

When('I close the event popup') do
  within(event_popup) { find(".btn-close").click }
  expect(page).to have_no_css(".event-modal.show")
  # Opened from Quick view: close the sidebar too, as a user would before going on (Esc closes it)
  if page.has_css?(".quick-view.show", wait: 0)
    page.driver.with_playwright_page { |playwright_page| playwright_page.keyboard.press("Escape") }
    expect(page).to have_no_css(".quick-view.show")
  end
end

When('I open Manage → Calendar on the fund page') do
  click_link "Manage"
  find("#fund_calendar_tab").click
end

Then('the fund calendar should load inside the fund page showing {string}') do |title|
  within("#calendar-tab") do
    expect(page).to have_css(".events-calendar--embedded")
    expect(page).to have_no_css(".events-toolbar__heading:not(.d-none)")
    # An event "in 3 days" falls in next month at the end of a month - follow it there
    event_month = Event.find_by!(title:).start_time.to_date.beginning_of_month
    find(".events-nav__period a[aria-label='Next month']").click if event_month > Time.zone.today.beginning_of_month
    expect(page).to have_css(".event-chip", text: title)
  end
end

When('I go to the next month inside the fund calendar') do
  within("#calendar-tab") do
    before = find(".events-nav__title").text
    find(".events-nav__period a[aria-label='Next month']").click
    expect(page).to have_no_css(".events-nav__title", exact_text: before)
  end
end

Then('the page should still be the fund page') do
  expect(page).to have_current_path(fund_path(@fund), ignore_query: true)
end
