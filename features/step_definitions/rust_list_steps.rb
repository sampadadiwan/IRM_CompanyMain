# Steps of features/rust_lists: list pages checked in the browser, on the Rails app or, with RUST=true, on the Rust app.
# Also reuses "another firm has a fund {string}" (features/security). Reuses the steps of grid_columns_inline_settings_steps.rb and grid_columns_hand_built_lists_steps.rb.

module RustListSteps
  # The first cell of every data row, as the reader sees it
  def rl_names(table_id)
    all("table##{table_id} tbody tr td:first-child", wait: 0).map { |cell| cell.text.squish }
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
  expect(page).to have_css("table", wait: 20)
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
