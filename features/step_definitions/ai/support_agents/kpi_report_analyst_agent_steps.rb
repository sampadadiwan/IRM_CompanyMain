# Steps for features/ai/support_agents/kpi_report_analyst_agent.feature

# The AI's reply for each document: the spreadsheet's prompt has sheet references ("[[S1"), the PDF's has pages
def kra_reply(prompt)
  return [{ title: "One-off patent cost", detail: "A one-off legal cost.", tag: "legal", importance: 3, quote: "One-off legal cost of 12.5 lakh", source: "S1" }] if prompt.include?("[[S1")

  [{ title: "Largest customer has not renewed", detail: "It is 31% of revenue.", tag: "customers", importance: 5,
     quote: "has not renewed and the renewal remains under discussion", source: "P1" },
   { title: "Chart shows churn", detail: "Churn went up.", tag: "customers", importance: 2, quote: "Churn 4% up from 2%", source: "V1:1" },
   { title: "Acquired by a rival", detail: "Not in the document.", tag: "risk", importance: 5, quote: "The company was acquired by a rival", source: "P1" }]
end

def kra_company(name) = Investor.find_by!(entity_id: @entity.id, investor_name: name)

Given('the KPI Report Analyst is on, with a portfolio company {string} that has a KPI report') do |name|
  @entity.support_agents.set!(:kpi_report_analyst_agent)
  @kra_agent = FactoryBot.create(:support_agent, entity: @entity, agent_type: "KpiReportAnalystAgent", name: "KPI Report Analyst", enabled: true, json_fields: {})
  company_entity = FactoryBot.create(:entity, entity_type: "Company", name:)
  company = Investor.create!(entity: @entity, investor_entity: company_entity, investor_name: name, category: "Portfolio Company", primary_email: "cfo@kaveri.example")
  @kra_report = KpiReport.create!(entity: @entity, user: @user, portfolio_company: company, as_of: Date.new(2026, 9, 30), period: "Quarter", tag_list: "Actual")

  chat = double("chat")
  allow(chat).to receive(:ask) { |prompt, **| double("reply", content: kra_reply(prompt).to_json) }
  allow(LlmService).to receive(:ruby_llm_chat).and_return(chat)
end

Given('the KPI report has the file {string} named {string}') do |file, name|
  document = Document.new(name:, entity: @entity, owner: @kra_report, user: @user, send_email: false, orignal: true)
  document.file = Rails.root.join("test/fixtures/files/kpi_report_analyst", file).open
  document.save!
end

Given('an import has also made {string} reports for the same date') do |periods|
  periods.split(", ").each do |period|
    KpiReport.create!(entity: @entity, user: @user, portfolio_company: @kra_report.portfolio_company, as_of: @kra_report.as_of, period:, tag_list: "Actual")
  end
end

When('I run the KPI Report Analyst from the page of {string}') do |name|
  visit(investor_path(kra_company(name)))
  click_on("Misc")
  click_on("Run KPI Report Analyst")
  within("#run-kpi-report-analyst-modal") { click_on("Run Agent") }
  expect(page).to have_no_css("#run-kpi-report-analyst-modal.show")
end

Then('the notes of {string} show {string}') do |name, texts|
  visit(notes_path(owner_id: kra_company(name).id, owner_type: "Investor"))
  first, *rest = texts.split(", ")
  row = find("#notes tbody tr", text: first)
  rest.each { |text| expect(row).to have_text(text) }
end

Then('the notes of {string} do not show {string}') do |name, text|
  visit(notes_path(owner_id: kra_company(name).id, owner_type: "Investor"))
  expect(page).to have_css("#notes")
  expect(page).to have_no_text(text)
end

Then('{string} has {int} note(s)') do |name, count|
  visit(notes_path(owner_id: kra_company(name).id, owner_type: "Investor"))
  expect(page).to have_css("#notes tbody tr", count:)
end

Then("the KPI Report Analyst's last run shows {string} and {string}") do |file, reason|
  report = SupportAgentReport.find_by!(support_agent: @kra_agent, owner: @kra_report.portfolio_company)
  step = report.steps.find { |s| s["id"] == "read_documents" }
  expect(report.final_status).to eq("blocked")
  expect(step["failed_records"].first).to include("name" => file, "reason" => a_string_including(reason))
end

When(/^a colleague (with|without) access to "([^"]*)" opens the notes list$/) do |access, name|
  colleague = FactoryBot.create(:user, entity: @entity)
  colleague.add_role(:employee)
  colleague.permissions.set(:enable_investors)
  colleague.curr_role = "employee"
  colleague.save!(validate: false)
  AccessRight.create!(entity: @entity, owner: kra_company(name), user_id: colleague.id, access_type: "Investor", metadata: "colleague") if access == "with"

  Capybara.reset_sessions!
  log_in(colleague)
  visit(notes_path)
  expect(page).to have_css("#notes")
end

Then('the notes list shows {string}') { |text| expect(find("#notes")).to have_text(text) }
Then('the notes list does not show {string}') { |text| expect(find("#notes")).to have_no_text(text) }
