# Steps for features/core/flash_alerts.feature - the page alerts drawn by layouts/_alerts.html.erb.
# "the page alert" is the one most recently matched by "I should see a {string} page alert {string}".

def flash_alert_node
  expect(@flash_alert).to be_present, "Match the alert first: Then I should see a \"success\" page alert \"...\""
  @flash_alert
end

When('I edit the investor and save it') do
  visit(edit_investor_path(@investor))
  click_on("Save")
end

When('I request a {string} fund report from the fund page') do |report_name|
  visit(fund_path(@fund))
  click_on("Reports")
  # Fund Reports is a submenu of Reports; "Generate Reports" exists in both menus, so scope the click
  find("#fund_reports").hover
  within("#fund_reports_menu") { click_on("Generate Reports") }
  select(report_name, from: "fund_report_name")
  fill_in('fund_report_start_date', with: Time.zone.parse("01/01/2024"))
  fill_in('fund_report_end_date', with: Time.zone.parse("31/12/2024"))
  click_on("Save")
end

Then('I should see a {string} page alert {string}') do |level, text|
  @flash_alert = find("#page_alerts .flash-alert.alert-#{level}", text:, wait: 20)
end

Then('the page alert has the {string} icon') do |icon|
  expect(flash_alert_node).to have_css("i.flash-alert-icon.ti.#{icon}")
end

Then('the page alert names the investor without a link, as the page is the investor\'s own') do
  within(flash_alert_node) do
    expect(page).to have_css("strong.flash-subject", text: @investor.reload.to_s)
    expect(page).to have_no_css("a.flash-subject")
  end
end

Then('the page alert has a {string} button') do |label|
  expect(flash_alert_node).to have_button(label)
end

Then('the page alert is marked as a job start') do
  expect(flash_alert_node["data-job-started"]).to eq("true")
end

Then('the page alert has a {string} link to the fund\'s reports') do |label|
  link = flash_alert_node.find_link(label)
  expect(link[:href]).to include(fund_reports_path(fund_id: @fund.id))
end

When('I click {string} on the page alert') do |label|
  within(flash_alert_node) { click_on(label) }
end

Then('the investor is soft deleted') do
  expect(Investor.exists?(@investor.id)).to be(false)
  expect(Investor.only_deleted.exists?(@investor.id)).to be(true)
end
