# Steps for features/core/mobile_action_menu.feature (phone-only quick bar and action sheet).
# Width is set with "my browser is {int} pixels wide" (grid_columns_hand_built_lists_steps.rb).

MOBILE_ACTIONS_BAR = ".mobile-actions__bar".freeze
MOBILE_ACTIONS_MORE = "[data-mobile-actions-toggle]".freeze
MOBILE_ACTIONS_OPEN_SHEET = ".mobile-actions__sheet[open]".freeze

def capital_call_actions_row
  find("#capital_call_#{@capital_call.id}_actions")
end

# The index header's button row is the one carrying the controller
def list_header_row
  find("[data-controller~='mobile-actions']", match: :first)
end

# The open bottom sheet
def open_phone_sheet
  find(MOBILE_ACTIONS_OPEN_SHEET)
end

# The visible labels of a quick bar's tiles, in order
def quick_bar_tiles(row)
  row.find(MOBILE_ACTIONS_BAR, wait: 10).all(":scope > *", visible: true).map { |tile| tile.text.squish }
end

When("I open the fund's capital calls list") do
  visit capital_calls_path(fund_id: @fund.id)
  expect(page).to have_css("[data-controller~='mobile-actions']")
end

# Desktop guard: each named button is visible, still in the row, and not inside a bar or sheet
def expect_buttons_in_place(row, labels)
  labels.split(",").map(&:strip).each do |label|
    button = row.find(:link_or_button, label, match: :first, visible: true)
    expect(button).to be_visible
    expect(button.has_ancestor?(".mobile-actions", wait: 0)).to be(false), "#{label} was moved into the phone bar/sheet"
  end
end

Then("the capital call actions row shows its buttons in place: {}") do |labels|
  expect_buttons_in_place(capital_call_actions_row, labels)
end

Then("the list header shows its buttons in place: {}") do |labels|
  expect_buttons_in_place(list_header_row, labels)
end

Then("the capital call actions row has no phone quick bar") do
  row = capital_call_actions_row
  expect(row).to have_no_css(".mobile-actions", visible: :all)
end

Then("the capital call quick bar shows the tiles {string} and {string}") do |a, b|
  tiles = quick_bar_tiles(capital_call_actions_row)
  expect(tiles).to eq([a, b])
end

Then("the list header quick bar shows the tiles {string}, {string} and {string}") do |a, b, c|
  expect(quick_bar_tiles(list_header_row)).to eq([a, b, c])
end

When("I tap More in the list header") do
  list_header_row.find(MOBILE_ACTIONS_MORE).click
  expect(page).to have_css(MOBILE_ACTIONS_OPEN_SHEET)
end

Then("the phone sheet lists {string} and {string}") do |a, b|
  sheet = open_phone_sheet
  [a, b].each { |label| expect(sheet).to have_css(".mobile-actions__group a, .mobile-actions__group button", text: label, visible: true) }
end

When("I tap More in the capital call actions row") do
  capital_call_actions_row.find(MOBILE_ACTIONS_MORE).click
  expect(page).to have_css(MOBILE_ACTIONS_OPEN_SHEET)
end

Then("the phone sheet has a card titled {string} and lists {string}") do |title, label|
  sheet = open_phone_sheet
  expect(sheet).to have_css(".mobile-actions__group-title", text: title)
  expect(sheet).to have_css(".mobile-actions__group a, .mobile-actions__group button", text: label, visible: true)
end

Then("the phone sheet shows {string} in its red card at the end") do |label|
  danger = open_phone_sheet.find(".mobile-actions__group--danger")
  expect(danger).to have_css("a, button", text: label, visible: true)
  expect(danger.evaluate_script("this === this.parentElement.lastElementChild")).to be(true)
end

When("I tap {string} in the phone sheet") do |label|
  open_phone_sheet.find(:link_or_button, label, match: :first).click
end

# The sheet closes as the action is tapped (a Bootstrap modal can't show above an open <dialog>)
Then("the confirmation popup is shown") do
  expect(page).to have_no_css(MOBILE_ACTIONS_OPEN_SHEET)
  expect(page).to have_css("#confirmModal.show", visible: true)
end

# Static guard: strip comments, and each phone-only stylesheet must be one @media block at the phone
# breakpoint - and that breakpoint must be the one the controller collapses at
PHONE_ONLY_STYLESHEETS = %w[
  app/assets/stylesheets/custom/mobile_actions.scss
  app/assets/stylesheets/custom/mobile_tables.scss
].freeze

Then("every rule in the phone-only stylesheets is inside the phone media query") do
  query = "@media (max-width: 767.98px)"
  PHONE_ONLY_STYLESHEETS.each do |file|
    scss = Rails.root.join(file).read
    code = scss.gsub(%r{/\*.*?\*/}m, "").gsub(%r{//[^\n]*}, "").strip
    expect(code).to start_with("#{query} {"), "#{file} does not open with #{query}"
    # The block opened by the media query must close at the very end of the file
    depth = 0
    close_at = code.each_char.with_index.find do |ch, _i|
      depth += 1 if ch == "{"
      depth -= 1 if ch == "}"
      ch == "}" && depth.zero?
    end&.last
    expect(close_at).to eq(code.length - 1), "a rule in #{file} sits outside #{query}"
  end

  js = Rails.root.join("app/javascript/controllers/mobile_actions_controller.js").read
  expect(js).to include(%(const PHONE_QUERY = "(max-width: 767.98px)")), "controller breakpoint differs from the stylesheets"
end
