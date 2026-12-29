Then('every dashboard widget type should have an explanation') do
  missing = DashboardWidget.all_widgets.reject { |w| w.explanation.to_h.values_at("shows", "data").all?(&:present?) }
  expect(missing.map { |w| "#{w.dashboard_name}: #{w.widget_name}" }).to eq([])
  # And none left behind by a widget that was removed
  expect(DashboardWidget::EXPLANATIONS.keys - DashboardWidget.all_widgets.map(&:path)).to eq([])
end

When('I open the new widget form and pick {string} on the {string}') do |widget_name, dashboard_name|
  visit new_dashboard_widget_path
  select dashboard_name, from: "dashboard_name"
  select widget_name, from: "widget_name"
end

When("I change the widget form's dashboard to {string}") do |dashboard_name|
  select dashboard_name, from: "dashboard_name"
end

Then('the widget form should explain {string} with {string}') do |widget_name, text|
  expect(page).to have_css("[data-widget-explanation='#{widget_name}']", text:)
end

Then('the widget form should explain nothing') do
  expect(page).to have_no_css("[data-widget-explanation]")
end
