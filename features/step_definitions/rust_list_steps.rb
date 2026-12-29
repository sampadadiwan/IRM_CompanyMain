# Steps of features/rust_lists: list pages checked in the browser, on the Rails app or, with RUST=true, on the Rust app.
# Also reuses "another firm has a fund {string}" (features/security). Reuses the steps of grid_columns_inline_settings_steps.rb and grid_columns_hand_built_lists_steps.rb.

module RustListSteps
  # The first cell of every data row, as the reader sees it
  def rl_names(table_id) = rl_texts("table##{table_id} tbody tr td:first-child")

  # The text of every visible match, read in one go. Reading them one by one can wait out the whole 15 seconds on a row that a refresh of the
  # list has just taken away
  def rl_texts(css)
    page.evaluate_script("Array.from(document.querySelectorAll(#{css.to_json})).filter(e => e.offsetParent !== null).map(e => e.innerText)").map(&:squish)
  end

  # Waits until the list shows the expected names; says what it showed when it never does
  def rl_expect_names(table_id, expected)
    gcs_eventually { yield(rl_names(table_id)) == yield(expected) }
  rescue Capybara::ExpectationNotMet
    raise Capybara::ExpectationNotMet, "rows were #{rl_names(table_id).inspect}, expected #{expected.inspect}"
  end

  def rl_list(text) = text.split(",").map(&:strip)
end
World(RustListSteps)

Given("my firm has {int} more funds") do |count|
  count.times { |i| FactoryBot.create(:fund, entity: @entity, name: "Extra Fund #{i + 1}") }
end

Given("I was given access to the fund {string} to look only") do |name|
  AccessRight.create!(entity: @entity, owner: Fund.find_by!(entity: @entity, name:), user_id: @user.id, notify: false, permissions: [:read])
end

# An investor's own user: access to the firm approved, and one fund opened to them
Given("I am signed in as an investor who was given the fund {string}") do |name|
  investor_entity = FactoryBot.create(:entity, entity_type: "Investor")
  investor = FactoryBot.create(:investor, entity: @entity, investor_entity:)
  @user = FactoryBot.create(:user, entity: investor_entity, curr_role: "investor")
  InvestorAccess.create!(entity: @entity, investor:, user: @user, email: @user.email, first_name: @user.first_name,
                         last_name: @user.last_name, approved: true, granter: User.first)
  AccessRight.create!(entity: @entity, owner: Fund.find_by!(entity: @entity, name:), access_to_investor_id: investor.id, notify: false)
  log_in(@user)
end

# The Rust app marks its pages with a badge. Without RUST=true (features/support/rust_backend.rb) Rails must have drawn the page
Then("the page should come from the app being tested") do
  expect(page).to have_css("table", wait: 20)
  drawn_by_rust = page.has_css?("#rendered-by-rust", visible: :all, wait: 0)
  expect(drawn_by_rust ? "Rust" : "Rails").to eq(RustBackend.enabled? ? "Rust" : "Rails")
end

# Pages the Rust app leaves to Rails, whichever app the browser opened
Then("the page should come from Rails") do
  # Hidden tables count: an empty documents list hides its table and shows only the hint (documents/_index)
  expect(page).to have_css("table", visible: :all, wait: 20)
  expect(page).to have_no_css("#rendered-by-rust", visible: :all, wait: 0)
end

Then("the {string} list should have the rows {string} in any order") do |table_id, names|
  rl_expect_names(table_id, rl_list(names), &:sort)
end

Then("the {string} list should have the rows {string} in this order") do |table_id, names|
  rl_expect_names(table_id, rl_list(names), &:itself)
end

Then("the {string} list should have {int} row(s)") do |table_id, count|
  gcs_eventually { rl_names(table_id).size == count }
end

# The filter panel: the attribute, how to compare, the value, then its search button
When("I filter the list where {string} {string} {string}") do |attribute, predicate, value|
  within(".show_filter", match: :first) do
    find("select.attribute-select").find("option[value='#{attribute}']").select_option
    find("select.predicate-select").find("option[value='#{predicate}']").select_option
    find(".value-field-text input").fill_in(with: value)
    find(".search-button").click
  end
end

When("I clear the list filter") do
  find("a.filter-clear").click
end

When("I go to page {int} of the list") do |number|
  find(".dt-paging, .dataTables_paginate").find("button, a", text: /\A#{number}\z/).click
end

Then("I should see the {string} button above the list") do |label|
  expect(page).to have_link(label, wait: 20)
end

Then("I should not see the {string} button above the list") do |label|
  expect(page).to have_no_link(label)
end

Then("the row {string} of the {string} list should have the buttons {string}") do |name, table_id, labels|
  row = find("table##{table_id} tbody tr", text: name)
  expect(row.all("td:last-child a, td:last-child button").map { |b| b.text.squish }.reject(&:empty?)).to eq(rl_list(labels))
end

# --- Lists sorted, searched and paged by the server (their search box: "I search the table for {string}") -------

# The text of every data row
def rl_rows(table_id) = rl_texts("table##{table_id} tbody tr")

# Which of the names have a row, in the order the list shows them
def rl_shown(table_id, names)
  rl_rows(table_id).filter_map { |row| names.find { |name| row.include?(name) } }
end

Then("the {string} list should show {string} and not {string}") do |table_id, shown, hidden|
  names = rl_list(shown)
  gcs_eventually { (rl_shown(table_id, names).uniq - names).empty? && rl_shown(table_id, names).uniq.size == names.size && rl_shown(table_id, rl_list(hidden)).empty? }
rescue Capybara::ExpectationNotMet
  raise Capybara::ExpectationNotMet, "rows were #{rl_rows(table_id).inspect}"
end

# The heading's own sort link; the list comes back from the server
When("I sort the {string} list with its {string} link") do |table_id, heading|
  find("table##{table_id} thead th a.sort_link", text: heading, match: :first).click
end

Then("the {string} list should show {string} in this order") do |table_id, names|
  gcs_eventually { rl_shown(table_id, rl_list(names)) == rl_list(names) }
rescue Capybara::ExpectationNotMet
  raise Capybara::ExpectationNotMet, "rows were #{rl_rows(table_id).inspect}"
end

When("I open page {int} with the list's page links") do |number|
  find(".pagination").find("a", text: /\A#{number}\z/).click
end
