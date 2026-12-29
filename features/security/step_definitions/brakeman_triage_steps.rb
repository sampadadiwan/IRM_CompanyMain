# Steps for features/security/brakeman_triage_fixes.feature (BT1-BT4)

# Closes the attribute it is pasted into and adds an element with a known id
CRAFTED_FRAME = 'x"><img id="bt-probe" src="x">'.freeze

Given("the fund has {int} access rights") do |count|
  # One right per new staff user, enough to need a second page (10 per page)
  count.times do
    user = FactoryBot.create(:user, entity: @entity)
    AccessRight.create!(entity: @entity, owner: @fund, user_id: user.id, notify: false, permissions: [:read])
  end
end

When("I open the fund's access rights with a crafted frame value") do
  visit(access_rights_path(owner_id: @fund.id, owner_type: "Fund", entity_id: @entity.id, frame: CRAFTED_FRAME))
end

Then("the crafted markup is not on the page") do
  expect(page).to have_css("a", text: "2")
  expect(page).to have_no_css("#bt-probe", visible: :all)
end

Then("the page number links carry the crafted value as plain text") do
  link = page.all("a[data-turbo-frame]", visible: :all).find { |a| a.text.strip == "2" }
  expect(link["data-turbo-frame"]).to eq(CRAFTED_FRAME)
end

When("I click page {int} of the list") do |number|
  @first_page_rows = all("tbody tr").map(&:text)
  find("ul.pagination a", text: number.to_s, exact_text: true).click
end

Then("I see the remaining access rights") do
  # 12 rights: 10 on the first page, 2 on the second
  expect(page).to have_css("tbody tr", count: 2)
  expect(all("tbody tr").map(&:text) & @first_page_rows).to be_empty
end

Given("the fund has a report called {string}") do |name|
  @report = Report.create!(entity: @entity, user: @user, name:, curr_role: "employee", url: "/funds?units=true")
end

When("I change the report address to {string}") do |url|
  # Typed into the real edit form, as any member of the firm can
  visit(edit_report_path(@report))
  fill_in("report_url", with: url)
  find("input[type='submit'], button[type='submit']", match: :first).click
  expect(page).to have_content("successfully updated")
end

When("I open the report") do
  visit(report_path(@report))
  expect(page).to have_content(@report.name)
end

When("I browse all the reports") do
  visit(reports_path)
  expect(page).to have_content(@report.name)
end

Then("there is no script link on the page") do
  expect(page).to have_no_css("a[href^='javascript:alert']", visible: :all)
end

Then("the report name links to the report address") do
  expect(page).to have_link(@report.name, href: @report.reload.url)
end

Given("there is an employee {string} with no access to the fund") do |name|
  @employee = FactoryBot.create(:user, entity: @entity, first_name: name)
  @employee.add_role(:employee)
end

Given("the employee without access is signed in") do
  log_in(@employee)
end

# Sends what the form's rule check sends, from the signed-in session (CSRF is off in test)
def send_rule_check(body)
  page.driver.post("/validation_rules/evaluate", body)
  @rule_check = page.driver.response
end

When("a rule check is sent for the capital call") do
  send_rule_check(target_model: "CapitalCall", record_id: @saved_call.id)
end

When("a rule check is sent for a new allocation run on the fund") do
  send_rule_check(target_model: "AllocationRun", attributes: { fund_id: @fund.id })
end

Then("the rule check is refused as not found") do
  expect(@rule_check.status).to eq(404)
end

Then("the rule check answers") do
  expect(@rule_check.status).to eq(200)
  expect(JSON.parse(@rule_check.body).keys).to include("warnings", "blockers")
end

Given("there are two investor entities {string} and {string}") do |old_name, new_name|
  @old_entity = FactoryBot.create(:entity, name: old_name, entity_type: "Investor")
  @new_entity = FactoryBot.create(:entity, name: new_name, entity_type: "Investor")
end

When("I merge {string} into {string} on the merge screen") do |_old, _new|
  visit(merge_entities_path)
  fill_in("old_entity_id", with: @old_entity.id)
  fill_in("new_entity_id", with: @new_entity.id)
  find("input[type='submit']").click
end

Then("I see that the merge completed for {string}") do |new_name|
  expect(page).to have_content("Entity Merge Completed")
  expect(page).to have_current_path(entity_path(@new_entity), ignore_query: true)
  expect(page).to have_content(new_name)
end

When("a HEAD request is sent to the two merge screens") do
  # A HEAD request matches the GET route but request.get? is false for it
  @head_statuses = [merge_entities_path, merge_investors_path(entity_id: @entity.id)].map do |path|
    page.driver.browser.head(path)
    page.driver.browser.last_response.status
  end
end

Then("both answer without trying to merge") do
  expect(@head_statuses).to eq([200, 200])
end

Given("the fund has a saved capital call") do
  @saved_call = FactoryBot.create(:capital_call, fund: @fund, entity: @entity)
  expect(@saved_call).to be_persisted
end

Given("the employee is given read access to the fund") do
  AccessRight.create!(entity: @entity, owner: @fund, user_id: @employee.id, notify: false, permissions: [:read])
end

Given("the fund has a saved ratio run template") do
  @template = FactoryBot.create(:fund_ratio_run_template, entity: @entity, user: @user, anchor_fund: @fund, fund_ids: [@fund.id])
end

When("a rule check is sent for the ratio run template") do
  send_rule_check(target_model: "FundRatioRunTemplate", record_id: @template.id)
end

Given("another firm has a capital call for the investor {string}") do |investor_name|
  firm = FactoryBot.create(:entity, entity_type: "Investment Fund")
  fund = FactoryBot.create(:fund, entity: firm)
  # Built directly: the investor factory picks contacts from records this scenario does not have
  investor = Investor.new(entity: firm, investor_entity: FactoryBot.create(:entity, entity_type: "Investor"), investor_name:, primary_email: "hidden@example.com", category: "Lead Investor")
  investor.save!(validate: false)
  commitment = FactoryBot.create(:capital_commitment, entity: firm, fund:, investor:)
  @other_call = FactoryBot.create(:capital_call, entity: firm, fund:)
  # One remittance with no notice document: the seeded rule names its investor
  remittance = FactoryBot.build(:capital_remittance, entity: firm, fund:, capital_call: @other_call, capital_commitment: commitment, investor:, investor_name:)
  remittance.save!(validate: false)
  expect(@other_call.reload.capital_remittance_ids).not_to be_empty
end

When("a rule check is sent for the capital call with the other firm's id in the form values") do
  send_rule_check(target_model: "CapitalCall", record_id: @saved_call.id, attributes: { id: @other_call.id })
end

Then("the answer does not name {string}") do |name|
  expect(@rule_check.body).not_to include(name)
end
