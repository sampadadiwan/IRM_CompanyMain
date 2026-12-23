# Steps for features/funds/advisor_kyc_status_report.feature. @user / @entity (the fund's company
# admin) and @fund come from the shared steps.

module AdvisorKycStatusReportHelpers
  # The client's stakeholder record in the fund, made once per client
  def akr_client(name)
    @akr_clients ||= {}
    @akr_clients[name] ||= begin
      client = FactoryBot.create(:entity, name:, entity_type: "Investor")
      FactoryBot.create(:investor, entity: @entity, investor_entity: client, investor_name: name, category: "LP")
    end
  end

  # The client's folio and its KYC, made once per folio
  def akr_folio(investor, folio_id, kyc_status, fund: @fund)
    fund.capital_commitments.find_by(folio_id:) || begin
      kyc = FactoryBot.create(:investor_kyc, entity: fund.entity, investor:, full_name: "#{investor.investor_name} KYC",
                                             submission_status: kyc_status, expiry_date: 1.year.from_now)
      FactoryBot.create(:capital_commitment, entity: fund.entity, fund:, investor:, investor_kyc: kyc, folio_id:)
    end
  end

  # The same operation as the commitment's Actions > Add Investor Advisor
  def akr_add_advisor(email, investor, fund, firm: "Meridian Wealth")
    investor_advisor = InvestorAdvisor.build_for_folio(investor:, fund:, email:, acting_user: @user)
    result = AddFolioInvestorAdvisor.call(investor_advisor:, investor:, fund:,
                                          params: { investor_advisor: { advisor_entity_name: firm, first_name: email.split("@").first.titleize, last_name: "Advisor" } })
    expect(result.success?).to be(true), result[:errors].to_s
  end

  # Found by its heading: the widget has fewer columns than the report's page
  def akr_folio_cells
    column = all("#advisor_kyc_status_table thead th").map { |th| th.text.strip }.index("Folio") + 1
    all("#advisor_kyc_status_table tbody tr td:nth-child(#{column})").map(&:text)
  end

  def akr_rows
    all("#advisor_kyc_status_table tbody tr").map(&:text)
  end
end
World(AdvisorKycStatusReportHelpers)

Given('the report has advisor {string} of {string} for client {string} with folio {string} and a {string} KYC') do |email, firm, client, folio_id, kyc_status|
  investor = akr_client(client)
  akr_folio(investor, folio_id, kyc_status)
  akr_add_advisor(email, investor, @fund, firm:)
end

Given('the fund company also has a fund {string} where {string} acts for {string} on folio {string}') do |fund_name, email, client, folio_id|
  fund = FactoryBot.create(:fund, name: fund_name, entity: @entity)
  akr_folio(akr_client(client), folio_id, "link_sent", fund:)
  akr_add_advisor(email, akr_client(client), fund)
end

Given('client {string} also has folio {string} in {string}') do |client, folio_id, fund_name|
  akr_folio(akr_client(client), folio_id, "link_sent", fund: @entity.funds.find_by!(name: fund_name))
end

Given('the fund has not approved {string} for client {string}') do |email, client|
  InvestorAccess.find_by!(investor: akr_client(client), user: User.find_by!(email:)).update!(approved: false)
end

Given('another fund company has {string} acting for {string} on folio {string}') do |email, client, folio_id|
  company = FactoryBot.create(:entity, name: "Zenith Capital", entity_type: "Investment Fund")
  fund = FactoryBot.create(:fund, name: "Zenith Fund", entity: company)
  investor = FactoryBot.create(:investor, entity: company, investor_entity: akr_client(client).investor_entity, investor_name: client, category: "LP")
  akr_folio(investor, folio_id, "verified", fund:)
  # The grant on the client already exists (same client company): the second fund company adds only its
  # own fund access and stakeholder approval
  user = User.find_by!(email:)
  AccessRight.create!(owner: fund, entity: investor.investor_entity, user:, access_type: "Fund", metadata: "investor_advisor", notify: false)
  FactoryBot.create(:investor_access, entity: company, investor:, user:, email:, approved: true, is_investor_advisor: true)
end

Given('{string} is a Fund Advisor with access to the fund') do |email|
  home = FactoryBot.create(:entity, name: "Outside Staffing", entity_type: "Investor Advisor")
  user = FactoryBot.create(:user, email:, entity: home)
  user.add_role(:investor_advisor)
  # The grant and the fund access are on the fund's own company, unlike an investor advisor's
  InvestorAdvisor.create!(entity: @entity, email:, allowed_roles: ["employee"], permissions: @entity.permissions, created_by: @user)
  AccessRight.create!(owner: @fund, entity: @entity, user:, access_type: "Fund", notify: false)
end

Given('the KYC of folio {string} is verified but its submission status was never filled in') do |folio_id|
  # update_columns: a normal save would copy submission_status over the two flags
  @fund.capital_commitments.find_by!(folio_id:).investor_kyc
       .update_columns(submission_status: "not_sent", completed_by_investor: true, verified: true)
end

Given('the document extractor found on the KYC of folio {string}:') do |folio_id, table|
  # The shape KycDocExtractorAgent stores
  results = table.hashes.map do |row|
    { "target_field" => row["field"], "primary_doc" => row["document"], "primary_value" => row["value"], "status" => row["status"],
      "document_valid" => true, "freshness_status" => row["freshness"].presence, "extracted_at" => Time.current.iso8601 }.compact
  end
  kyc = @fund.capital_commitments.find_by!(folio_id:).investor_kyc
  kyc.update_columns(json_fields: (kyc.json_fields || {}).merge("extraction_results" => results))
end

When("I open Advisor KYC Status from the fund's Reports menu") do
  visit(fund_path(@fund))
  click_on("Reports", match: :first)
  click_on("Advisor KYC Status")
  expect(page).to have_css("#advisor_kyc_status_table tbody tr")
end

When('I open Advisor KYC Status from the dashboard') do
  # The switch above reloads the page; wait for it before leaving
  expect(page).to have_content("You have now been switched to the advisor role")
  visit(dashboard_entities_path)
  # It starts on the client switched into
  step %(I filter the advisor KYC report by stakeholder "Every stakeholder")
  expect(page).to have_no_css("#advisor_kyc_status_clear")
end

When('I open the dashboard as the advisor') do
  expect(page).to have_content("You have now been switched to the advisor role")
  visit(dashboard_entities_path)
end

When('I pick the fund company {string} on the dashboard') do |company|
  find("#topbar_gp_dropdown select[name='gp_entity_id']").select(company)
  expect(page).to have_content("You are currently viewing data for #{company}")
end

Then('the Advisor KYC Status widget shows only folios {string}') do |folio_ids|
  within("#advisor_kyc_status_widget") { step %(the advisor KYC report shows only folios "#{folio_ids}") }
end

When('I visit the page with the KYCs of every fund company') do
  visit(my_advisor_kyc_status_funds_path)
  # The dashboard has the filter and the table too; the cards are only on the page
  expect(page).to have_css("#advisor_kyc_status_cards")
end

Given('the client {string} has its own user {string}') do |client, email|
  investor = akr_client(client)
  user = FactoryBot.create(:user, email:, entity: investor.investor_entity)
  user.add_role(:investor)
  FactoryBot.create(:investor_access, entity: @entity, investor:, user:, email:, approved: true)
end

Then('the dashboard has no Advisor KYC Status widget') do
  # The other cards of the row are there, so the page has loaded
  expect(page).to have_content("Documents & Agreements")
  expect(page).to have_no_css("#advisor_kyc_status_widget")
end

When("I visit the fund's own Advisor KYC Status") do
  visit(advisor_kyc_status_fund_path(@fund))
end

Then("the fund's own Advisor KYC Status is refused") do
  expect(page).to have_content(/access denied/i)
  # They land on the dashboard, whose widget has the table too; the cards are only on the page
  expect(page).to have_no_css("#advisor_kyc_status_cards")
end

When('I filter the advisor KYC report by KYC status {string}') do |label|
  within("#advisor_kyc_status_filter") do
    select(label, from: "kyc_status")
    click_on("Filter")
  end
  expect(page).to have_css("#advisor_kyc_status_clear")
end

When('I filter the advisor KYC report by document extraction {string}') do |status|
  within("#advisor_kyc_status_filter") do
    select(status, from: "extraction_status")
    click_on("Filter")
  end
  expect(page).to have_css("#advisor_kyc_status_clear")
end

Then('the advisor KYC report has no link to the extraction report') do
  expect(page).to have_css("#advisor_kyc_status_table")
  expect(page).to have_no_css("a[href*='extraction-report-tab']", visible: :all)
end

When('I filter the advisor KYC report by stakeholder {string}') do |stakeholder|
  within("#advisor_kyc_status_filter") do
    select(stakeholder, from: "investor_id")
    click_on("Filter")
  end
end

When('I filter the advisor KYC report by fund {string}') do |fund_name|
  within("#advisor_kyc_status_filter") do
    select(fund_name, from: "fund_id")
    click_on("Filter")
  end
  expect(page).to have_css("#advisor_kyc_status_clear")
end

Then('the advisor KYC report shows these rows') do |table|
  table.raw.each do |cells|
    expect(akr_rows).to include(satisfy { |row| cells.all? { |cell| row.include?(cell) } }), "no row with #{cells.join(', ')} in #{akr_rows}"
  end
end

Then('the advisor KYC report shows only folio {string}') do |folio_id|
  expect(akr_folio_cells).to eq([folio_id])
end

Then('the advisor KYC report shows only folios {string}') do |folio_ids|
  expect(page).to have_css("#advisor_kyc_status_table tbody tr", count: folio_ids.split(",").size)
  expect(akr_folio_cells).to match_array(folio_ids.split(","))
end

Then("the advisor KYC report's Committed card is the total of folios {string}") do |folio_ids|
  total = @fund.capital_commitments.where(folio_id: folio_ids.split(",")).sum(&:committed_amount)
  shown = find("#advisor_kyc_status_cards").text.delete("^0-9.\n")
  expect(shown).to include(format("%.2f", total.to_f))
end

Then('the advisor KYC report does not mention {string}') do |text|
  # page.html: an extra column may be folded behind the row's arrow, where the visible text misses it
  expect(page).to have_css("#advisor_kyc_status_table")
  expect(page.html).not_to include(text)
end

module AdvisorKycStatusReportHelpers
  def akr_kyc(folio_id)
    CapitalCommitment.find_by!(folio_id:).investor_kyc
  end

  # The widget's row of a folio
  def akr_widget_row(folio_id)
    find("#advisor_kyc_status_widget tbody tr", text: folio_id)
  end
end

Given('the KYC of folio {string} has expired') do |folio_id|
  akr_kyc(folio_id).update_columns(expiry_date: 1.day.ago.to_date)
end

Given('the KYC of folio {string} is current') do |folio_id|
  expect(akr_kyc(folio_id).expiry_date).to be > Time.zone.today
end

Then('the widget offers these actions') do |table|
  table.raw.each do |folio_id, button|
    # The action is the row's last cell
    expect(akr_widget_row(folio_id).all("td").last.text.strip).to eq(button.presence || "—"), "folio #{folio_id}"
  end
end

Then("the widget leaves out the advisor's own and the KYC detail columns") do
  headings = all("#advisor_kyc_status_widget thead th").map { |th| th.text.strip }
  expect(headings).to eq(["Stakeholder", "Investing Entity", "Folio", "Fund Name", "Commitment Amount", "KYC Status",
                          "KYC Agent Check Status", "Agent Result", "Action"])
end

When('I press {string} on the widget row of folio {string}') do |button, folio_id|
  within(akr_widget_row(folio_id)) { click_on(button) }
end

Then('the advisor is on the {string} page of the KYC of folio {string} acting for {string}') do |action, folio_id, client|
  kyc = akr_kyc(folio_id)
  path = action == "edit" ? edit_investor_kyc_path(kyc) : investor_kyc_path(kyc)
  expect(page).to have_current_path(path, ignore_query: true)
  expect(page).to have_no_content(/access denied/i)
  expect(User.find_by!(email: "asha@meridian.example").entity.name).to eq(client)
  if action == "show"
    # Where the request is made after switching
    expect(page).to have_css("#investor_kyc_send_notification_btn")
  else
    # The form is open for filling in: it can be sent to the fund
    expect(page).to have_css("form.wizard_form")
  end
end

When('I confirm the request for updates') do
  within(".modal.show[id^='askForUpdatesModal_']") { click_on("Send Request") }
end

Then('the fund is told that updates were requested for the KYC of folio {string}') do |folio_id|
  expect(page).to have_content("Notification sent successfully")
  expect(page).to have_current_path(investor_kyc_path(akr_kyc(folio_id)))
end
