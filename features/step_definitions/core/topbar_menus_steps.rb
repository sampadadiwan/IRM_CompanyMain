TOPBAR_MENU_TOGGLES = {
  "Notifications" => "drop2",
  "Help" => "help_menu_toggle",
  "Company" => "drop3",
  "Profile" => "profile_menu"
}.freeze

def topbar_toggle_id(name)
  TOPBAR_MENU_TOGGLES.fetch(name) { raise ArgumentError, "Unknown topbar menu #{name.inspect}" }
end

def expect_topbar_menu_open(name)
  id = topbar_toggle_id(name)
  expect(page).to have_css("##{id}.show[aria-expanded='true']")
  expect(page).to have_css(".dropdown-menu.show[aria-labelledby='#{id}']", visible: :visible)
end

def expect_topbar_menu_closed(name)
  id = topbar_toggle_id(name)
  expect(page).to have_css("##{id}[aria-expanded='false']")
  expect(page).to have_no_css(".dropdown-menu.show[aria-labelledby='#{id}']")
end

When('I open the {string} topbar menu') do |name|
  wait_for_page_to_settle
  find("##{topbar_toggle_id(name)}").click
end

Then('the {string} topbar menu should be open') do |name|
  expect_topbar_menu_open(name)
end

Then('the {string} topbar menu should be closed') do |name|
  expect_topbar_menu_closed(name)
end

Then('only the {string} topbar menu should be open') do |name|
  expect_topbar_menu_open(name)
  (TOPBAR_MENU_TOGGLES.keys - [name]).each { |other| expect_topbar_menu_closed(other) }
end

# A real mouse click on <main>'s own left padding, so it lands on no link, button or menu. Capybara's
# click(x:, y:) offsets from the element's centre here (w3c_click_offset), which can hit page content.
When('I click on the page body') do
  page.driver.with_playwright_page do |pw_page|
    pw_page.evaluate("window.scrollTo(0, 0)")
    box = pw_page.locator("main").first.bounding_box
    pw_page.mouse.click(box["x"] + 3, box["y"] + 3)
  end
end

When('I hover the {string} topbar icon') do |name|
  wait_for_page_to_settle
  find("##{topbar_toggle_id(name)}").hover
end

When('I move the mouse off the topbar') do
  find("main", match: :first).hover
end

Then('I should see the {string} topbar tooltip') do |text|
  expect(page).to have_css(".tooltip.show .tooltip-inner", exact_text: text)
end

Then('I should not see the {string} topbar tooltip') do |text|
  expect(page).to have_no_css(".tooltip.show .tooltip-inner", exact_text: text)
end
