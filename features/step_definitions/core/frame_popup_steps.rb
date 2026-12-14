# Forms opened as a popup from a page's frame (layouts/_frame_popup.html.erb,
# frame_popup_controller.js). Shared by every form that uses it:
# features/core/task_form_popup.feature, features/core/investor_access_form_popup.feature

# Bootstrap adds .show once the popup is open
FRAME_POPUP = ".modal.frame-popup.show".freeze

Then('the {string} popup should be open') do |title|
  # The form is inside an open popup, not pushed into the page
  expect(page).to have_css("#{FRAME_POPUP} .modal-title", text: title, wait: 10)
  expect(page).to have_css("#{FRAME_POPUP} .modal-body form")
end

When('I close the form popup') do
  # The form's own Close button, not the header X (which has no text)
  within(FRAME_POPUP) { find("button", exact_text: "Close").click }
end

Then('the form popup should be closed') do
  # The save's turbo_stream (or Close) empties the frame, and the backdrop goes
  # with the popup — a leftover backdrop would grey out the page for good
  expect(page).to have_no_css(FRAME_POPUP, wait: 10)
  expect(page).to have_no_css(".modal-backdrop")
end

Then('the {string} popup should show {string}') do |title, message|
  # A rejected save re-renders only the popup's body frame: still the same open popup
  within(FRAME_POPUP) do
    expect(page).to have_css(".modal-title", text: title)
    expect(page).to have_content(message, wait: 10)
  end
end

When('I save the popup form') do
  within(FRAME_POPUP) { click_on("Save") }
end

Then('the form should be on the page, not in a popup') do
  # Not a frame request, so no popup markup at all
  expect(page).to have_button("Save", wait: 10)
  expect(page).to have_no_css(".modal.frame-popup")
end
