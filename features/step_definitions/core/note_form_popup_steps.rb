# New Note / Edit Note as a popup. features/core/note_form_popup.feature
# The popup steps themselves are shared: frame_popup_steps.rb

Given('there is a note on the notes list {string}') do |details|
  @note = Note.create!(details: details, entity: @user.entity, user: @user, owner: @user, on: Date.current)
end

When('I go to the notes list') do
  visit notes_path
end

When('I open New Note from the notes list') do
  click_on("New Note")
end

When('I edit the note {string} from its list row') do |details|
  note = Note.all.find { |n| n.details.body.to_plain_text.include?(details) }
  within("##{ActionView::RecordIdentifier.dom_id(note)}") { click_on("Edit") }
end

When('I fill the popup note details with {string} and save') do |details|
  within(FRAME_POPUP) do
    find("#note_details").set(details)
    click_on("Save")
  end
end

Then('the notes list should show {string}') do |details|
  within("#notes_table_body") { expect(page).to have_content(details, wait: 10) }
end

Then('the note row should show {string}') do |details|
  within("##{ActionView::RecordIdentifier.dom_id(@note)}") { expect(page).to have_content(details, wait: 10) }
end

Then('there should be {int} note(s)') do |count|
  # The save lands after the popup closes; poll the DB briefly before asserting
  wait_up_to(5) { Note.count == count }
  expect(Note.count).to eq(count)
end

Then('I should still be on the notes list') do
  expect(page).to have_current_path(notes_path, ignore_query: true)
end

When('I visit the standalone edit page for the note') do
  visit edit_note_path(@note)
end

When('I set the note details to {string} and save the page form') do |details|
  find("#note_details").set(details)
  click_on("Save")
end

Then("I should be on the note's page") do
  expect(page).to have_current_path(note_path(@note), wait: 10)
end

Then('the note should read {string}') do |details|
  wait_up_to(5) { @note.reload.details.body.to_plain_text.include?(details) }
  expect(@note.reload.details.body.to_plain_text).to include(details)
end

Then('the popup note date should be today') do
  # The hidden ISO input behind the locale-formatted date field (locale-date)
  within(FRAME_POPUP) do
    expect(find("input[name='note[on]']", visible: :all).value).to eq(Time.zone.today.iso8601)
  end
end

Then('the newest note should be dated today') do
  expect(Note.order(:id).last.on).to eq(Time.zone.today)
end
