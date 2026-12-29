Given('my firm has these dashboard widgets:') do |table|
  table.hashes.each do |row|
    DashboardWidget.create!(entity_id: @user.entity_id, dashboard_name: row["dashboard"], name: row["layout"], widget_name: row["widget"],
                            tags: row["widget"], size: "XL", enabled: row["enabled"] == "true")
                   .update_column(:position, row["position"].to_i)
  end
end

When('I open the {string} widgets tab') do |dashboard_name|
  visit dashboard_widgets_path(tab: dashboard_name)
end

When('I open the widgets page with the old filter link for {string}') do |dashboard_name|
  visit dashboard_widgets_path(q: RansackQueryBuilder.single("dashboard_name", :eq, dashboard_name))
end

Then('the widgets tab {string} should be open with {int} widgets') do |dashboard_name, count|
  expect(page).to have_css("#dashboard_widget_tabs .nav-link.active [data-tab-count='#{dashboard_name}']", text: count.to_s)
  expect(page).to have_css("[data-widgets-table] tbody tr", count:)
end

Then('the All widgets tab should be open') do
  expect(page).to have_css("#dashboard_widget_tabs .nav-link.active", text: "All", exact_text: true)
end

Then('the widgets page should list {string} under the layouts {string}') do |widgets, layouts|
  expect(page.all("[data-widget-layout]").pluck("data-widget-layout").join(", ")).to eq(layouts)
  expect(page.all("[data-widgets-table] tbody tr td:nth-child(2)").map { |cell| cell.text.strip }.join(", ")).to eq(widgets)
end

Then('the widgets page should list the widget {string}') do |widget_name|
  expect(page).to have_css("[data-widgets-table] td", text: widget_name)
end

Then('the widgets page should say the {string} shows its built-in widgets') do |dashboard_name|
  within("#built_in_widgets") do
    DashboardWidget.default_widgets_for(dashboard_name).each { |widget| expect(page).to have_text(widget.widget_name) }
  end
end

Then('the widgets page should not mention built-in widgets') do
  expect(page).to have_no_css("#built_in_widgets")
end

Then('the widgets filter should have the dashboard {string} chosen') do |dashboard_name|
  expect(page).to have_field(type: "text", with: dashboard_name).or have_select(selected: dashboard_name)
end

When('I click the first built-in widget of the {string}') do |dashboard_name|
  @built_in_widget = DashboardWidget.default_widgets_for(dashboard_name).first
  within("#built_in_widgets") { click_on(@built_in_widget.widget_name, exact: true) }
end

Then('the new widget form should have that built-in widget filled in') do
  expect(page).to have_field("dashboard_name", with: @built_in_widget.dashboard_name)
  # The type list itself is filled by JS from this hidden field
  expect(find("#selected_widget_name", visible: false).value).to eq(@built_in_widget.widget_name)
  expect(page).to have_field("dashboard_widget[tags]", with: @built_in_widget.widget_name)
  expect(page).to have_field("dashboard_widget[size]", with: @built_in_widget.size)
end

When('I open the filter of the widgets page') do
  click_on("Filter", exact: true)
end

Then('the first built-in widget of the {string} should explain itself in a tooltip') do |dashboard_name|
  widget = DashboardWidget.default_widgets_for(dashboard_name).first
  tooltip = Nokogiri::HTML.fragment(find("#built_in_widgets a[data-bs-toggle='tooltip']", text: widget.widget_name, match: :first)["data-bs-title"]).text
  expect(tooltip).to include(widget.explanation["shows"], widget.explanation["data"])
end
