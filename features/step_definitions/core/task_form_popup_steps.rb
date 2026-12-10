# New / Edit Task as a popup. features/core/task_form_popup.feature
# The popup steps themselves are shared: frame_popup_steps.rb

When('I open New Task from the tasks list') do
  click_on("New Task", match: :first)
end

When('I edit the task {string} from its list row') do |details|
  task = Task.all.find { |t| t.details.to_plain_text.include?(details) }
  within("##{ActionView::RecordIdentifier.dom_id(task)}") { click_on("Edit") }
end

When('I fill the popup task details with {string} and save') do |details|
  within(FRAME_POPUP) do
    # Prefix match: a persisted task's editor is ..._trix_input_task_<id>, so the
    # shared TASK_FORM_EDITOR (new tasks only) misses it in the Edit popup
    find("trix-editor[input^='task_details_trix_input_task']").set(details)
    click_on("Save")
  end
end

Then('the task list row {string} should be shown') do |details|
  within("#tasks_body") { expect(page).to have_content(details, wait: 10) }
end

Then('I should still be on the tasks list') do
  expect(page).to have_current_path(tasks_path, ignore_query: true)
end

Then('there should be {int} task(s)') do |count|
  expect(Task.count).to eq(count)
end

When('I visit the standalone New Task page') do
  visit new_task_path
end
