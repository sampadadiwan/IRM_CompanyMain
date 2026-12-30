# Steps for the first release of docs/rm_removal_plan.md: My Clients, the RM clean-up, an advisor on an opportunity / sale /
# deal, and an advisor's prospect interest. Reuses akr_* (advisor_kyc_status_report_steps.rb), spv_* (spv_steps.rb) and
# advisor_* (advisor_onboarding_steps.rb).

require Rails.root.join("lib/tasks/support/rm_cleanup").to_s

# ── My Clients: data ─────────────────────────────────────────────────────────

def myc_owner(type, name, firm = @entity)
  case type
  when "InvestmentOpportunity"
    InvestmentOpportunity.find_by(entity: firm, company_name: name) ||
    FactoryBot.create(:investment_opportunity, entity: firm, company_name: name, fund_raise_amount: 1_000_000, min_ticket_size: 1000)
  when "SecondarySale"
    SecondarySale.find_by(entity: firm, name:) || FactoryBot.create(:secondary_sale, entity: firm, name:, min_price: 100, max_price: 500)
  when "Deal"
    Deal.find_by(entity: firm, name:) || FactoryBot.create(:deal, entity: firm, name:)
  end
end

def myc_client_user(name)
  investor = akr_client(name)
  User.find_by(entity_id: investor.investor_entity_id) ||
    FactoryBot.create(:user, entity: investor.investor_entity).tap { |user| user.update_columns(curr_role: "investor") }
end

Given('the advisor {string} acts for these clients:') do |email, table|
  table.hashes.each do |row|
    investor = akr_client(row["client"])
    owner = myc_owner(row["type"], row["name"])
    investor_advisor = InvestorAdvisor.build_for_folio(investor:, fund: owner, email:, acting_user: @user)
    # The operation behind the Add Investor Advisor form
    result = AddFolioInvestorAdvisor.call(investor_advisor:, investor:, fund: owner, sale_side: row["side"].presence,
                                          params: { investor_advisor: { advisor_entity_name: "Meridian Wealth", first_name: "Asha", last_name: "Advisor" } })
    expect(result.success?).to be(true), result[:errors].to_s
  end
end

Given('{string} and {string} both sent an interest in {string}') do |first, second, name|
  opportunity = myc_owner("InvestmentOpportunity", name)
  [first, second].each do |client|
    ExpressionOfInterest.create!(investment_opportunity: opportunity, entity: @entity, investor: akr_client(client), eoi_entity: akr_client(client).investor_entity,
                                 user: myc_client_user(client), amount: 40_000, approved: false, verified: false, show_data_room: false)
  end
end

Given('{string} has withdrawn the interest in {string}') do |client, name|
  ExpressionOfInterest.find_by!(investment_opportunity: myc_owner("InvestmentOpportunity", name), investor: akr_client(client)).withdraw!
end

Given('{string} and {string} both have a bid and an offer in {string}') do |first, second, name|
  sale = myc_owner("SecondarySale", name)
  [first, second].each do |client|
    investor = akr_client(client)
    user = myc_client_user(client)
    FactoryBot.create(:interest, entity: @entity, secondary_sale: sale, investor:, interest_entity: investor.investor_entity, user:, quantity: 100, price: 200)
    FactoryBot.create(:offer, entity: @entity, secondary_sale: sale, investor:, user:, quantity: 50, price: 200)
  end
end

Given('{string} and {string} are both investors in the deal {string}') do |first, second, name|
  deal = myc_owner("Deal", name)
  [first, second].each do |client|
    FactoryBot.create(:deal_investor, deal:, entity: @entity, investor: akr_client(client), status: "Active", notes: "Too small for us")
  end
end

Given('both folios have a call due now, and one paid two years ago') do
  { "Due now" => [Time.zone.today, "Pending"], "Long ago" => [2.years.ago.to_date, "Paid"] }.each do |name, (due_date, status)|
    call = FactoryBot.create(:capital_call, fund: @fund, entity: @entity, name:, call_basis: "Upload", due_date:, call_date: due_date)
    @fund.capital_commitments.find_each do |commitment|
      remittance = CapitalRemittance.find_by(capital_call: call, capital_commitment: commitment) ||
                   FactoryBot.create(:capital_remittance, fund: @fund, entity: @entity, capital_call: call, capital_commitment: commitment,
                                                          investor: commitment.investor, folio_id: commitment.folio_id,
                                                          folio_committed_amount_cents: 1_000_000)
      # Set on the row: how a remittance comes to be paid is not under test
      remittance.update_columns(status:, call_amount_cents: 500_000, collected_amount_cents: status == "Paid" ? 500_000 : 0)
    end
  end
end

Given(/^(the advisor grant is removed|the contact is no longer approved|every module is switched off) for "([^"]*)" and "([^"]*)"$/) do |what, email, client|
  user = User.find_by!(email:)
  grant = InvestorAdvisor.find_by!(user:, entity: akr_client(client).investor_entity)
  case what
  # delete, not destroy: the rights stay behind, and must not count without the grant
  when "the advisor grant is removed" then grant.delete
  when "the contact is no longer approved" then InvestorAccess.where(user:, investor: akr_client(client)).update_all(approved: false)
  else
    AdvisorClientAccess::MODULES.each_value { |flag| grant.permissions.unset(flag) }
    grant.save!(validate: false)
  end
end

# ── My Clients: the screens ──────────────────────────────────────────────────

def myc_sign_in(email, client)
  Capybara.reset_sessions!
  @user = User.find_by!(email:)
  # The operation that added them set a random password; the Excel step signs in with this one
  @user.update!(password: "password")
  log_in(@user)
  visit(dashboard_entities_path)
  step %(I switch to becoming the advisor for "#{client}")
  expect(page).to have_content("You have now been switched to the advisor role")
end

# [section, client, the rest of the row] of every row on the page
def myc_rows
  MyClientsReport::SECTIONS.flat_map do |section|
    all("#my_clients_#{section.key}_table tbody tr", wait: 0).map do |tr|
      cells = tr.all("td").map { |td| td.text.strip }
      [section.key, cells.first, cells.drop(2).join(" ")]
    end
  end
end

When('the advisor {string} opens My Clients while switched into {string}') do |email, client|
  myc_sign_in(email, client)
  visit(my_clients_path)
  expect(page).to have_css("#my_clients_cards")
end

When('the advisor {string} opens the dashboard while switched into {string}') do |email, client|
  myc_sign_in(email, client)
  visit(dashboard_entities_path)
end

Then('My Clients shows exactly these rows:') do |table|
  rows = eventually do
    found = myc_rows
    expect(found.map { |row| row.first(2) }).to match_array(table.hashes.map { |row| [row["section"], row["client"]] }), found.inspect
    found
  end
  table.hashes.each do |expected|
    expect(rows).to include(satisfy { |section, client, text| [section, client] == [expected["section"], expected["client"]] && text.include?(expected["text"]) }), rows.inspect
  end
end

Then('the My Clients cards count the rows below them') do
  counts = myc_rows.group_by(&:first).transform_values(&:size)
  MyClientsReport::SECTIONS.each do |section|
    expect(find("#my_clients_cards")).to have_text(/#{counts.fetch(section.key, 0)}\s*#{section.title}|#{section.title}\s*#{counts.fetch(section.key, 0)}/i)
  end
end

# The rows and the filters' choices. Not the whole page: the top bar lists every client to switch to
Then('My Clients does not mention {string}') do |text|
  expect(page).to have_css("#my_clients_interests_table tbody tr")
  expect(all("#my_clients_filter option", visible: :all).map(&:text)).not_to include(text)
  all("table[id^='my_clients_']").each { |table| expect(table).to have_no_content(text) }
end
Then('My Clients mentions {string}') { |text| expect(find("#my_clients_interests_table")).to have_content(text) }

When('I open the My Clients row of {string} in {string}') do |client, section|
  within("#my_clients_#{section}_table tr", text: client) { click_on("Switch & Open") }
end

Then('I am switched to {string} and see {string}') do |client, text|
  expect(page).to have_content(text)
  expect(page).to have_no_css("#my_clients_cards")
  expect(@user.reload.entity).to eq(akr_client(client).investor_entity)
end

When('I filter My Clients by {string} {string}') do |label, choice|
  find("#my_clients_filter select[aria-label='#{label}']").select(choice)
  within("#my_clients_filter") { click_on("Filter") }
  expect(page).to have_css("#my_clients_clear")
end

Then('the My Clients Excel has the same rows as the page') do
  shown = myc_rows
  params = { client_id: find("#my_clients_filter select[aria-label='Client']").value }
  # A signed-in plain HTTP session, as acov_xlsx_rows (access_coverage_steps.rb), but every sheet
  session = ActionDispatch::Integration::Session.new(Rails.application)
  session.post "/users/sign_in", params: { user: { email: @user.email, password: "password" } }
  session.get "/my_clients.xlsx", params: params
  expect(session.response.status).to eq(200)
  book = Tempfile.create(["my_clients", ".xlsx"], binmode: true) do |file|
    file.write(session.response.body)
    file.flush
    sheets = Roo::Spreadsheet.open(file.path, extension: :xlsx)
    sheets.sheets.to_h { |name| [name, sheets.sheet(name).to_a.drop(1)] }
  end
  in_excel = book.flat_map { |title, rows| rows.map { |row| [MyClientsReport::SECTIONS.find { |section| section.title == title }.key, row.first] } }
  expect(in_excel).to match_array(shown.map { |row| row.first(2) })
end

When('I open My Clients filtered to a company that is not my client') do
  visit(my_clients_path(client_id: @entity.id))
end

Then('My Clients is empty') do
  expect(page).to have_css("#my_clients_empty", text: "No rows match these filters")
end

Then('the My Clients widget mentions {string} and not {string}') do |shown, hidden|
  within("#my_clients_widget") do
    expect(page).to have_content(shown)
    expect(page).to have_no_content(hidden)
  end
end

When('I choose every client in the My Clients widget') do
  within("#my_clients_widget") do
    find("select[aria-label='Client']").select("Every client")
    click_on("Filter")
  end
end

Then('the My Clients widget mentions {string}') { |text| within("#my_clients_widget") { expect(page).to have_content(text) } }

When('{string} opens the dashboard and then My Clients') do |email|
  Capybara.reset_sessions!
  log_in(User.find_by!(email:))
  visit(dashboard_entities_path)
  expect(page).to have_content("Documents & Agreements")
  @myc_widget_shown = page.has_css?("#my_clients_widget", wait: 0)
  visit(my_clients_path)
end

Then('there is no My Clients widget and the page is refused') do
  expect(@myc_widget_shown).to be(false)
  expect(page).to have_content(/access denied/i)
  expect(page).to have_no_css("#my_clients_cards")
end

# ── The RM clean-up ──────────────────────────────────────────────────────────

When('I add the contact {string} to an RM stakeholder {string}') do |email, name|
  lp_entity = FactoryBot.create(:entity, name:, entity_type: "Investor")
  investor = FactoryBot.create(:investor, entity: @entity, investor_entity: lp_entity, investor_name: name, category: "RM")
  visit(new_investor_access_path("investor_access[investor_id]": investor.id))
  fill_in("investor_access_first_name", with: "Sam")
  fill_in("investor_access_last_name", with: "Bridge")
  fill_in("investor_access_email", with: email)
  click_on("Save")
  eventually { expect(User.exists?(email:)).to be(true) }
end

Then('{string} has no RM role') do |email|
  user = User.find_by!(email:)
  expect(user.roles.pluck(:name)).to include("investor")
  expect(user.has_role?(:rm)).to be(false)
end

Given('{string} is a relationship manager firm that can see the opportunity') do |name|
  @rm = spv_lp(name)
  @rm[:investor].update_columns(category: "RM")
  @rm[:user].add_role(:rm)
  AccessRight.create!(owner: @io, entity: @entity, access_to_investor_id: @rm[:investor].id, notify: false)
end

When(/^the RM clean-up runs (as a dry run|for real)$/) do |how|
  output = StringIO.new
  @rm_refusal = nil
  @rm_left = begin
    RmCleanup.new(execute: how == "for real", out: output).run
  rescue RmCleanup::Blocked => e
    @rm_refusal = e.message
    nil
  end
  @rm_output = output.string
end

Then('the RM still has the role and their contact link') do
  expect(User.find(@rm[:user].id).has_role?(:rm)).to be(true)
  expect(InvestorAccess.approved.where(user: @rm[:user]).count).to eq(1)
  expect(@rm_output).to include("DRY RUN")
end

Then('no RM is left and their contact link is closed, not deleted') do
  expect(@rm_left).to eq(0)
  expect(InvestorAccess.where(user: @rm[:user]).pluck(:approved)).to eq([false])
end

When('the former RM opens the opportunity') do
  Capybara.reset_sessions!
  log_in(User.find(@rm[:user].id))
  visit(investment_opportunity_path(@io))
end

Then('the former RM is refused') do
  expect(page).to have_content(/access denied/i)
  expect(page).to have_no_content(@io.company_name)
end

Given('the advisor also has the RM role') { @advisor.add_role(:rm) }

Then('the RM clean-up lists the advisor for review and leaves the role') do
  expect(@rm_output).to include("REVIEW BY HAND user #{@advisor.id}")
  expect(User.find(@advisor.id).has_role?(:rm)).to be(true)
  expect(@rm_left).to eq(1)
end

# The interest and its sender come from spv_rm_interest_steps.rb
Given("that relationship manager's firm has the RM category") do
  @rm = @lps["Bridge Advisors"]
  @rm[:investor].update_columns(category: "RM")
end

Given("that interest is approved without a KYC") do
  @rm = @lps["Bridge Advisors"]
  @rm_eoi.update_columns(approved: true, investor_kyc_id: nil)
end

Given("the client's KYC is linked to that interest") { @rm_eoi.update_columns(investor_kyc_id: @rm_kyc.id) }

Then(/^the RM clean-up is refused, listing the interest, and the RM still has the role( and their contact link)?$/) do |_link|
  expect(@rm_refusal).to include("REFUSED")
  expect(@rm_output).to include("SETTLE FIRST interest #{@rm_eoi.id}")
  expect(User.find(@rm[:user].id).has_role?(:rm)).to be(true)
  expect(InvestorAccess.approved.where(user: @rm[:user]).count).to eq(1)
end

Then("no RM is left") do
  expect([@rm_refusal, @rm_left]).to eq([nil, 0])
end

# The firm's list of the RM stakeholder's contacts, with the Approve button of each
def rm_press_approve
  Capybara.reset_sessions!
  log_in(@admin)
  visit(investor_accesses_path(investor_id: @rm[:investor].id))
  click_button("Approve", exact: true, match: :first)
end

When("I press Approve on the former RM's contact") { rm_press_approve }

Then("the former RM's contact is still not approved") do
  expect(page).to have_content("was a relationship manager and still has access rights from then")
  expect(page).to have_button("Approve", exact: true)
  expect(InvestorAccess.where(user: @rm[:user]).pluck(:approved)).to eq([false])
end

When("I remove the RM firm's access right and press Approve on the contact") do
  grant = AccessRight.find_by!(owner: @io, access_to_investor_id: @rm[:investor].id)
  browser_submit(:delete, access_right_path(grant))
  eventually { expect(AccessRight.exists?(grant.id)).to be(false) }
  rm_press_approve
end

Then("the former RM's contact is approved") do
  eventually { expect(InvestorAccess.where(user: @rm[:user]).pluck(:approved)).to eq([true]) }
end

# Not verified: a verified KYC cannot be edited by anyone
Given("a client's KYC is filed under the RM's firm") { @rm_client_kyc = spv_kyc("Bridge Advisors", verified: false) }

When("the RM opens that KYC") do
  Capybara.reset_sessions!
  log_in(User.find(@rm[:user].id))
  visit(investor_kyc_path(@rm_client_kyc))
end

Then("the RM sees the KYC") do
  expect(page).to have_no_content(/access denied/i)
  expect(page).to have_content(@rm_client_kyc.full_name)
end

Then("the former RM is refused the KYC's page and its form") do
  Capybara.reset_sessions!
  log_in(User.find(@rm[:user].id))
  [investor_kyc_path(@rm_client_kyc), edit_investor_kyc_path(@rm_client_kyc)].each do |path|
    visit(path)
    expect(page).to have_content(/access denied/i)
    expect(page).to have_no_content(@rm_client_kyc.full_name)
  end
end

# On the row: the list has not accepted the role since the first release, but older grants still have it
Given("{string} is an advisor of {string} whose roles list RM") do |email, client|
  step %(the advisor "#{email}" acts for these clients:), table([%w[client type name side], [client, "InvestmentOpportunity", @io.company_name, ""]])
  InvestorAdvisor.find_by!(email:).update_columns(allowed_roles: %w[investor rm])
end

Then("{string} has only the roles {string}") do |email, roles|
  expect(User.find_by!(email:).roles.pluck(:name)).to match_array(roles.split(", "))
end

Given("the RM is also a contact of an ordinary investor of another firm") do
  other = FactoryBot.create(:entity, name: "Zenith Capital", entity_type: "Investment Fund")
  investor = FactoryBot.create(:investor, entity: other, investor_entity: @rm[:investor].investor_entity, investor_name: "Bridge Family", category: "LP")
  @rm_other_link = InvestorAccess.create!(investor:, user: @rm[:user], entity: other, email: @rm[:user].email, first_name: @rm[:user].first_name,
                                          last_name: @rm[:user].last_name, approved: true)
end

Then("only the RM's link as a relationship manager is closed") do
  expect(InvestorAccess.approved.where(user: @rm[:user]).pluck(:id)).to eq([@rm_other_link.id])
  expect(@rm_output).to include("CHECK", @rm_other_link.id.to_s)
  expect(@rm_left).to eq(0)
end

# ── An advisor on an opportunity, sale or deal ───────────────────────────────

Given('the firm has the stakeholders {string} and {string}') { |*names| names.each { |name| akr_client(name) } }

Given('the firm has a {word} {string}') { |type, name| (@advisor_owners ||= {})[name] = myc_owner(type, name) }

# The Access Rights tab of all three pages loads this list
def ado_open_form(owner)
  visit(access_rights_path(owner_id: owner.id, owner_type: owner.class.name, entity_id: owner.entity_id))
  find_by_id("owner_new_investor_advisor_btn").click
  expect(page).to have_css("#investor_advisor_for_owner_form")
end

def ado_fill_form(email, client, side: nil, firm: nil)
  # select2 hides the real select, so it is set through its own API
  page.execute_script("$('#investor_advisor_investor_id').val(arguments[0]).trigger('change')", akr_client(client).id.to_s)
  select(side, from: "investor_advisor_sale_side") if side
  fill_in("investor_advisor_email", with: email)
  if firm
    fill_in("investor_advisor_advisor_entity_name", with: firm)
    fill_in("investor_advisor_first_name", with: "Asha")
    fill_in("investor_advisor_last_name", with: "Advisor")
  end
  within("#investor_advisor_for_owner_form") { click_on("Save") }
end

When('I add the advisor {string} of {string} for {string} from the Access Rights of {string}') do |email, firm, client, name|
  owner = @advisor_owners.fetch(name)
  ado_open_form(owner)
  ado_fill_form(email, client, firm:, side: ("Buyer" if owner.is_a?(SecondarySale)))
  expect(page).to have_content("is now an investor advisor of #{client} for")
end

When('I try to add {string} for {string} on {string} as {string}') do |email, client, name, side|
  ado_open_form(@advisor_owners.fetch(name))
  ado_fill_form(email, client, side:)
end

Then('adding the advisor is refused with {string}') do |text|
  expect(page).to have_content(text)
  expect(AccessRight.where(owner: @advisor_owners.values.last).pluck(:metadata)).to eq(["Buyer"])
end

Then('{string} is an advisor of {string} on {string} and of nobody else') do |email, client, name|
  user = User.find_by!(email:)
  client_id = akr_client(client).investor_entity_id
  expect(AccessRight.where(user:).pluck(:owner_type, :owner_id, :entity_id)).to eq([[@advisor_owners[name].class.name, @advisor_owners[name].id, client_id]])
  expect(InvestorAdvisor.where(user:).pluck(:entity_id)).to eq([client_id])
  expect(InvestorAccess.approved.where(user:).pluck(:investor_id)).to eq([akr_client(client).id])
end

Given('another firm has an opportunity {string}') do |name|
  other = FactoryBot.create(:entity, name: "Zenith Capital", entity_type: "Investment Fund")
  @foreign_opportunity = myc_owner("InvestmentOpportunity", name, other)
end

When('I submit the advisor form for {string} with my own stakeholder {string}') do |_name, client|
  browser_submit(:post, create_for_investor_investor_advisors_path,
                 investor_advisor: { owner_type: "InvestmentOpportunity", owner_id: @foreign_opportunity.id, investor_id: akr_client(client).id,
                                     email: "asha@meridian.example", advisor_entity_name: "Meridian Wealth", first_name: "Asha", last_name: "Advisor" })
end

Then('no advisor was added') do
  expect(InvestorAdvisor.count).to eq(0)
  expect(AccessRight.where(owner: @foreign_opportunity)).to be_empty
end

When('I delete the contact {string} of {string}') do |email, client|
  access = InvestorAccess.find_by!(email:, investor: akr_client(client))
  browser_submit(:delete, investor_access_path(access))
  eventually { expect(InvestorAccess.exists?(access.id)).to be(false) }
end

Then('{string} has no access left on {string}') do |email, name|
  eventually { expect(AccessRight.where(user: User.find_by!(email:), owner: @advisor_owners.fetch(name))).to be_empty }
end

# ── An advisor's prospect interest ───────────────────────────────────────────

Given('the admin gives {string} Onboard on the opportunity') do |email|
  visit(investment_opportunity_onboarding_partners_path(@io))
  fill_in("email", with: email)
  click_on("Give Onboard")
  expect(page).to have_content(/can now onboard/i)
end

# The whole form for one prospect. The block fills the interest. The KYC and Notify steps are there only when the
# opportunity, deal or sale asks for a KYC
def prospect_wizard(target, name)
  target_name = target.name
  asks_kyc = target.reload.ask_for_kyc
  Capybara.reset_sessions!
  log_in(@advisor)
  visit(onboard_lps_path)
  within("tr", text: target_name) { click_on("Onboard one prospect") }
  expect(page).to have_css("#advisor_onboarding_banner", text: target_name)
  click_on("Let's get started")
  # As advisor_wizard: each Next waits for the next step
  fill_in("investor_onboarding_investor_name", with: name)
  fill_in("investor_onboarding_primary_email", with: "#{name.parameterize}@example.com")
  click_on("Next")
  expect(page).to have_css(".card-header", text: "3. User", visible: :visible)
  click_on("Next")
  if asks_kyc
    expect(page).to have_css(".card-header", text: "4. KYC", visible: :visible)
    expect(page).to have_content("asks for one, so it can't be skipped")
    click_on("Next")
  end
  expect(page).to have_css(".card-header", text: "#{asks_kyc ? 5 : 4}. Interest", visible: :visible)
  # Not merely hidden: no KYC field or email switch is on the page
  expect(page).to have_no_css("[id^=investor_onboarding_kyc], #investor_onboarding_pan, #investor_onboarding_send_notification", visible: :all) unless asks_kyc
  yield
  click_on("Next")
  expect(page).to have_css(".card-header", text: "#{asks_kyc ? 6 : 5}. Investor Advisor", visible: :visible)
  expect(page).to have_field("investor_onboarding_advisor_email", with: @advisor.email)
  if asks_kyc
    click_on("Next")
    expect(page).to have_css(".card-header", text: "7. Send KYC Notification", visible: :visible)
  end
  click_on("Onboard")
end

# As when onboarding into a fund: the KYC's page is refused to an advisor still at home, and the dashboard it falls back
# to switches them into this first client. From there the KYC opens
def prospect_lands_on_kyc(kyc)
  expect(page).to have_content("switched to the advisor role for #{kyc.investor.investor_name}")
  visit(investor_kyc_path(kyc))
  expect(page).to have_current_path(investor_kyc_path(kyc), ignore_query: true)
  expect(page).to have_no_content(/access denied/i)
end

# ── Ask for KYC ──────────────────────────────────────────────────────────────

Given('the opportunity asks for a KYC') { @io.update!(ask_for_kyc: true) }
Given('{string} asks for a KYC') { |target| @advisor_owners.fetch(target).update!(ask_for_kyc: true) }

# Its own Edit form, saved, then its details
When('the admin turns on Ask for KYC on the form of {string}') do |target|
  owner = @advisor_owners.fetch(target)
  expect(owner.reload.ask_for_kyc).to be(false)
  Capybara.reset_sessions!
  log_in(@admin)
  visit(edit_polymorphic_path(owner))
  toggle_on("#{owner.model_name.param_key}_ask_for_kyc")
  # A sale's form is a wizard with Save on its last step
  2.times { find(".nextBtn", visible: :visible).click } if owner.is_a?(SecondarySale)
  click_on("Save")
  eventually { expect(owner.reload.ask_for_kyc).to be(true) }
end

Then('the details of {string} say Ask for KYC is on') do |target|
  visit(polymorphic_path(@advisor_owners.fetch(target)))
  # On a tab or in a closed card, so in the page but not on show
  expect(find("#ask_for_kyc", visible: :all).text(:all).strip).to eq("Yes")
end

When('the advisor posts Ask for KYC to {string} straight to the server') do |target|
  owner = @advisor_owners.fetch(target)
  prospect_sign_in
  browser_submit(:patch, polymorphic_path(owner), owner.model_name.param_key => { ask_for_kyc: "1" })
end

Then('{string} still does not ask for a KYC') do |target|
  expect(page).to have_content(/access denied/i)
  expect(@advisor_owners.fetch(target).reload.ask_for_kyc).to be(false)
end

# The setting decides, not what is posted
Then('{string} was created with {int} KYC(s) and no KYC email') do |name, count|
  eventually { expect(InvestorKyc.where(investor: Investor.find_by!(investor_name: name)).count).to eq(count) }
  expect(ActionMailer::Base.deliveries.map(&:subject).grep(/kyc/i)).to be_empty
end

When('the advisor sends an interest of {int} for the prospect {string}') do |amount, name|
  prospect_wizard(@io, name) { fill_in("investor_onboarding_interest_amount", with: amount) }
end

Then('{string} has no KYC, an unapproved interest of {int} and the advisor as their advisor') do |name, amount|
  expect(page).to have_css("#sent_interest", text: name)
  investor = Investor.find_by!(investor_name: name, entity: @entity)
  expect(investor.investor_kycs.count).to eq(0)
  eoi = ExpressionOfInterest.find_by!(investor:, investment_opportunity: @io)
  expect([eoi.amount.to_i, eoi.approved, eoi.investor_kyc_id]).to match([amount, be_falsey, nil])
  expect(InvestorAdvisor.exists?(user: @advisor, entity_id: investor.investor_entity_id)).to be(true)
end

Then('{string} is a stakeholder with a KYC and an unapproved interest of {int}, and the advisor is their advisor') do |name, amount|
  eventually { expect(Investor.find_by!(investor_name: name, entity: @entity).investor_kycs.count).to eq(1) }
  investor = Investor.find_by!(investor_name: name, entity: @entity)
  prospect_lands_on_kyc(investor.investor_kycs.first)
  eoi = ExpressionOfInterest.find_by!(investor:, investment_opportunity: @io)
  expect([eoi.amount.to_i, eoi.approved, eoi.investor_kyc_id, eoi.investor_name]).to match([amount, be_falsey, investor.investor_kycs.first.id, be_blank])
  expect(InvestorAdvisor.exists?(user: @advisor, entity_id: investor.investor_entity_id)).to be(true)
end

When('the admin approves and allocates the interest of {string} and creates the SPV') do |name|
  Capybara.reset_sessions!
  @user = @admin
  log_in(@admin)
  eoi = ExpressionOfInterest.find_by!(investor: Investor.find_by!(investor_name: name))
  visit(expression_of_interest_path(eoi))
  click_on("Approve", match: :first)
  within("#confirmModal") { click_button("Approve") } if page.has_css?("#confirmModal.show", wait: 2)
  eventually { expect(eoi.reload.approved).to be(true) }
  # Allocated and locked on the rows, as the other SPV scenarios: the allocation is not under test here
  eoi.update_columns(allocation_amount_cents: eoi.amount_cents)
  @io.update_columns(lock_allocations: true)
  step "I create the SPV from the opportunity"
end

Then("the SPV's commitment of {string} uses their KYC and the advisor has access to the SPV") do |name|
  spv = SpvConversion.completed.last.fund
  investor = Investor.find_by!(investor_name: name)
  expect(spv.capital_commitments.pluck(:investor_id, :investor_kyc_id)).to eq([[investor.id, investor.investor_kycs.first.id]])
  expect(AccessRight.exists?(owner: spv, user: @advisor, entity_id: investor.investor_entity_id)).to be(true)
end

Then("the SPV's commitment of {string} has no KYC, is blocked until it has one, and the advisor has access to the SPV") do |name|
  spv = SpvConversion.completed.last.fund
  investor = Investor.find_by!(investor_name: name)
  expect(spv.capital_commitments.pluck(:investor_id, :investor_kyc_id)).to eq([[investor.id, nil]])
  expect(AccessRight.exists?(owner: spv, user: @advisor, entity_id: investor.investor_entity_id)).to be(true)
  result = SpvEligibility.for(spv.capital_commitments).values.first
  expect([result.status, result.reasons]).to eq([:blocked, ["No KYC on this commitment"]])
end

Then('the prospect form is refused and no stakeholder {string} exists') do |name|
  # Refused by the page or by the server; either way the advisor is still on the form
  expect(page).to have_no_content("interest created")
  expect(page).to have_css("#advisor_onboarding_banner")
  expect(Investor.exists?(investor_name: name)).to be(false)
end

When('the advisor opens the prospect form') do
  Capybara.reset_sessions!
  log_in(@advisor)
  visit(new_investor_onboarding_path(investment_opportunity_id: @io.id))
end

When('the advisor posts a prospect {string} straight to the server') do |name|
  Capybara.reset_sessions!
  log_in(@advisor)
  browser_submit(:post, investor_onboardings_path,
                 investor_onboarding: { investor_name: name, primary_email: "#{name.parameterize}@example.com", category: "Prospective", kyc_type: "Individual",
                                        investment_opportunity_id: @io.id, interest_amount: "40000" })
end

Then('no stakeholder {string} exists') do |name|
  expect(Investor.exists?(investor_name: name)).to be(false)
  expect(ExpressionOfInterest.count).to eq(0)
end

Given("the opportunity's last date has passed") { @io.update_columns(last_date: 1.day.ago.to_date) }

Then('the advisor is not an advisor of {string}') do |name|
  investor = Investor.find_by!(investor_name: name)
  expect(InvestorAdvisor.exists?(user: @advisor, entity_id: investor.investor_entity_id)).to be(false)
  expect(ExpressionOfInterest.count).to eq(0)
end

# ── The same for a deal or a secondary sale ──────────────────────────────────

# From the link on the record's own Access Rights tab
Given('the admin gives {string} Onboard on {string} from its page') do |email, name|
  Capybara.reset_sessions!
  log_in(@admin)
  visit(polymorphic_path(@advisor_owners.fetch(name)))
  visit(URI(find_by_id("onboarding_partners_link", visible: :all)[:href]).path)
  fill_in("email", with: email)
  click_on("Give Onboard")
  expect(page).to have_content("can now onboard LPs into #{name}")
end

def prospect_security_event(kind, name)
  event = SecurityEvent.where(kind:, entity_id: @entity.id, user_id: @advisor.id).order(:id).last
  expect(event&.details.to_h.values).to include(name)
end

Then('{string} being given Onboard on {string} is a security event') { |_email, name| eventually { prospect_security_event("onboard.granted", name) } }

Then('the advisor cannot open {string}') do |name|
  owner = @advisor_owners.fetch(name)
  Capybara.reset_sessions!
  log_in(@advisor)
  # A deal's investors read its overview, not its page
  [polymorphic_path(owner), (overview_deal_path(owner) if owner.is_a?(Deal))].compact.each do |path|
    visit(path)
    expect(page).to have_content(/access denied/i)
  end
end

When('the advisor sends an interest in {string} for the prospect {string}') do |target, name|
  prospect_wizard(@advisor_owners.fetch(target), name) do
    if @advisor_owners.fetch(target).is_a?(SecondarySale)
      fill_in("investor_onboarding_interest_quantity", with: 100)
      fill_in("investor_onboarding_interest_price", with: 200)
    else
      fill_in("investor_onboarding_interest_amount", with: 40_000)
    end
  end
end

Then(/^"([^"]*)" is new to the firm, with (a|no) KYC and the advisor as their advisor on "([^"]*)"$/) do |name, kyc, target|
  eventually { expect(Investor.find_by!(investor_name: name, entity: @entity).investor_kycs.count).to eq(kyc == "a" ? 1 : 0) }
  investor = Investor.find_by!(investor_name: name, entity: @entity)
  if kyc == "a"
    prospect_lands_on_kyc(investor.investor_kycs.first)
  else
    expect(page).to have_content("switched to the advisor role for #{name}")
    expect(page).to have_css("#sent_interest", text: name)
  end
  expect(InvestorAdvisor.exists?(user: @advisor, entity_id: investor.investor_entity_id)).to be(true)
  # The right is for this client, without Onboard; in a sale it is a buyer's
  owner = @advisor_owners.fetch(target)
  right = AccessRight.find_by!(owner:, user: @advisor, entity_id: investor.investor_entity_id)
  expect([right.permissions.to_a, right.metadata]).to eq([[], owner.is_a?(SecondarySale) ? "Buyer" : "investor_advisor"])
end

Then(/^the interest of "([^"]*)" in "([^"]*)" waits for the firm as (a pending deal investor|a buyer, not a seller)$/) do |name, target, record|
  investor = Investor.find_by!(investor_name: name)
  owner = @advisor_owners.fetch(target)
  if record.include?("deal")
    line = DealInvestor.find_by!(investor:, deal: owner)
    expect([line.status, line.primary_amount.to_i]).to eq(["Pending", 40_000])
  else
    bid = Interest.find_by!(investor:, secondary_sale: owner)
    expect([bid.short_listed_status, bid.quantity, bid.price.to_i, bid.interest_entity_id]).to eq(["pending", 100, 200, investor.investor_entity_id])
    expect(Offer.where(secondary_sale: owner)).to be_empty
  end
end

Given('{string} is the advisor of {string} on {string}') do |email, client, target|
  owner = @advisor_owners.fetch(target)
  investor = @lps.fetch(client)[:investor]
  investor_advisor = InvestorAdvisor.build_for_folio(investor:, fund: owner, email:, acting_user: @admin)
  # The operation behind the Add Investor Advisor form
  result = AddFolioInvestorAdvisor.call(investor_advisor:, investor:, fund: owner, sale_side: ("Buyer" if owner.is_a?(SecondarySale)), params: { investor_advisor: {} })
  expect(result.success?).to be(true), result[:errors].to_s
end

# An advisor who already has a client is switched into them by the first page they open, which would replace the page
# under test: let that happen first
def prospect_sign_in
  Capybara.reset_sessions!
  log_in(@advisor)
  return if @advisor.reload.investor_advisor_id || !InvestorAdvisor.exists?(user: @advisor)

  visit(dashboard_entities_path)
  expect(page).to have_content("You have now been switched to the advisor role")
end

def prospect_id_param(owner)
  { OnboardingTarget.kind_of(owner).id_attribute => owner.id }
end

When('the advisor opens the prospect form of {string}') do |target|
  prospect_sign_in
  visit(new_investor_onboarding_path(prospect_id_param(@advisor_owners.fetch(target))))
end

def post_prospect(name, target, price: 200, **extra)
  prospect_sign_in
  owner = @advisor_owners.fetch(target)
  interest = owner.is_a?(SecondarySale) ? { interest_quantity: 100, interest_price: price } : { interest_amount: 40_000 }
  browser_submit(:post, investor_onboardings_path,
                 investor_onboarding: { investor_name: name, primary_email: "#{name.parameterize}@example.com", category: "Prospective", kyc_type: "Individual",
                                        **prospect_id_param(owner), **interest, **extra })
end

When('the advisor posts a prospect {string} with a KYC and its email for {string} straight to the server') do |name, target|
  post_prospect(name, target, pan: "ABCPE1234F", add_user: "1", first_name: "Dune", last_name: "Family", send_notification: "1", notification_kind: "kyc_required")
end

When('the advisor posts a prospect {string} for {string} straight to the server') { |name, target| post_prospect(name, target) }
When('the advisor posts a prospect {string} at {int} a share for {string} straight to the server') { |name, price, target| post_prospect(name, target, price:) }

Then('nothing was created for {string}') do |name|
  expect(Investor.exists?(investor_name: name)).to be(false)
  expect([ExpressionOfInterest, DealInvestor, Interest, InvestorKyc].sum(&:count)).to eq(0)
end

Then('nothing was created for {string} and the refusal for {string} is a security event') do |name, target|
  step %(nothing was created for "#{name}")
  prospect_security_event("onboard.refused", target)
end

Given('{string} is closed') do |target|
  owner = @advisor_owners.fetch(target)
  owner.is_a?(Deal) ? owner.update_columns(status: "Closed") : owner.update_columns(start_date: 10.days.ago, end_date: 1.day.ago)
end

# ── Whose email an advisor may use ───────────────────────────────────────────

Given('a {string} company {string} has the primary email {string}') do |type, name, email|
  FactoryBot.create(:entity, name:, entity_type: type, primary_email: email)
end

Given('{string} is a user of the {string} company {string}') do |email, type, name|
  FactoryBot.create(:user, email:, entity: FactoryBot.create(:entity, name:, entity_type: type))
end

Then("the advisor is told the email can't be used, and nothing about {string}") do |name|
  expect(page).to have_css("#onboarding_errors", text: "can't be used to onboard this stakeholder")
  expect(page).to have_no_content(name)
end

Then('the advisor has nothing to do with {string}') do |name|
  company = Entity.find_by!(name:)
  expect(InvestorAdvisor.where(entity: company)).to be_empty
  expect(AccessRight.where(entity: company)).to be_empty
  expect(@advisor.reload.entity_id).not_to eq(company.id)
end

# ── Grant Access ─────────────────────────────────────────────────────────────

# The request the Grant Access form sends, plus a permission the form does not offer
When('the admin posts a Grant Access on {string} for {string} with Onboard') do |target, email|
  owner = @advisor_owners.fetch(target)
  log_in(@admin)
  visit(polymorphic_path(owner))
  page.execute_script(<<~JS, access_rights_path, owner.class.name, owner.id, User.find_by!(email:).id)
    const [url, ownerType, ownerId, userId] = arguments;
    const body = new URLSearchParams();
    body.append("access_right[owner_type]", ownerType);
    body.append("access_right[owner_id]", ownerId);
    body.append("access_right[access_type]", ownerType);
    body.append("access_right[user_id][]", userId);
    ["read", "onboard"].forEach((permission) => body.append("access_right[permissions][]", permission));
    const token = document.querySelector("meta[name=csrf-token]")?.content;
    const headers = { "Accept": "text/vnd.turbo-stream.html" };
    if (token) headers["X-CSRF-Token"] = token;
    fetch(url, { method: "POST", body: body, headers: headers });
  JS
end

When('the admin posts the edit of that access right on {string} with Onboard') do |target|
  grant = AccessRight.find_by!(owner: @advisor_owners.fetch(target), user: @advisor)
  browser_submit(:patch, access_right_path(grant), access_right: { permissions: %w[read update onboard] })
end

Then('{string} can read and update {string} but not onboard into it') do |email, target|
  owner = @advisor_owners.fetch(target)
  user = User.find_by!(email:)
  eventually { expect(AccessRight.find_by!(owner:, user:).permissions.to_a).to match_array(%i[read update]) }
  expect(OnboardingAuthority.allowed?(user, owner)).to be(false)
end

Then('{string} can read {string} but not onboard into it') do |email, target|
  owner = @advisor_owners.fetch(target)
  user = User.find_by!(email:)
  eventually { expect(AccessRight.find_by!(owner:, user:).permissions.to_a).to eq([:read]) }
  expect(OnboardingAuthority.allowed?(user, owner)).to be(false)
end
