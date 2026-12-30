# Steps for features/funds/spv/*.feature and features/security/spv_tenant_isolation.feature
# (openspec/changes/us-spv-vehicle-and-conversion). Shared setup as in business-rules.md.
# sr_sign_in: security_c4_c7_h16_l10_steps.rb; browser_submit: support/browser_request_helpers.rb.

SPV_FIRM = "name=Priya Ventures;entity_type=Investment Fund;currency=USD;enable_funds=true;enable_inv_opportunities=true".freeze

def spv_template_file
  Rails.public_path.join("sample_uploads/Commitment Agreement Template.docx").open
end

def spv_usd(amount)
  ApplicationController.helpers.money_to_currency(Money.new((amount * 100).round, "USD"), {})
end

def spv_fund(name)
  Fund.find_by!(entity_id: @entity.id, name:)
end

def spv_template(name = "US co-invest")
  SpvTemplate.find_by!(entity_id: @entity.id, name:)
end

def spv_firm_admin(extra)
  step %(Im logged in as a user "first_name=Priya" for an entity "#{SPV_FIRM}#{extra}")
  step 'the user has role "company_admin"'
  @admin = @user
end

Given("I am the admin of an SPV firm") do
  spv_firm_admin(";enable_spv=true")
end

Given("I am the admin of a firm without the SPV feature") do
  spv_firm_admin("")
end

# ---------------------------------------------------------------- funds and templates

Given("the fund {string} with a commitment template") do |name|
  fund = FactoryBot.create(:fund, entity: @entity, name:, currency: "USD")
  Document.create!(entity: @entity, name: "Commitment Agreement", user: @user, owner: fund,
                   owner_tag: "Commitment Template", template: true, file: spv_template_file)
  @source_fund = fund
end

def create_spv_template(name, **attributes)
  SpvTemplate.create!({ entity: @entity, name:, market: "us", structure: "llc", formation_state: "DE", exemption: "506b",
                        ic_exemption: "3c1", max_investors: 100, default_unit_type: "Member", carry: 20,
                        management_fee: 0, setup_fee: 0, folio_id_prefix: "F-", fund_close_name: "First Close",
                        source_fund: @source_fund }.merge(attributes))
end

Given("the SPV template {string}") do |name|
  create_spv_template(name)
end

Given("the SPV template {string} without a source fund") do |name|
  create_spv_template(name, source_fund: nil)
end

Given("the SPV template {string} with no cap under 3\\(c)\\(7)") do |name|
  create_spv_template(name, max_investors: nil, ic_exemption: "3c7")
end

Given("the SPV template {string} with a cap of {int}") do |name, cap|
  create_spv_template(name, max_investors: cap)
end

When("I save an SPV template named {string} with unit class {string} and carry {string}") do |name, unit, carry|
  visit(spv_templates_path)
  click_link("New Template")
  fill_in("spv_template_name", with: name)
  fill_in("spv_template_default_unit_type", with: unit)
  fill_in("spv_template_carry", with: carry)
  fill_in("spv_template_folio_id_prefix", with: "F-")
  click_button("Save")
end

Then("the template {string} is listed") do |name|
  visit(spv_templates_path)
  expect(page).to have_css("table td", exact_text: name)
  expect(SpvTemplate.where(entity_id: @entity.id, name:).count).to eq(1)
end

Then("the SPV template is refused with {string}") do |message|
  expect(page).to have_css(".alert-danger", text: message)
end

Then("there are {int} SPV templates") do |count|
  expect(SpvTemplate.count).to eq(count)
end

When("I change the carry of the template {string} to {string}") do |name, carry|
  visit(edit_spv_template_path(spv_template(name)))
  fill_in("spv_template_carry", with: carry)
  click_button("Save")
  eventually { expect(spv_template(name).carry).to eq(carry.to_d) }
end

# ---------------------------------------------------------------- New SPV

When("I create the SPV {string} from the template {string}") do |name, template|
  visit(spvs_path)
  click_link("New SPV")
  select(template, from: "spv_template_id")
  fill_in("name", with: name)
  fill_in("target_company", with: "Northstar Robotics")
  fill_in("ein", with: "12-3454471")
  click_button("Save")
end

Then("the SPV {string} has unit class {string}, carry {int}, prefix {string}, {int} document template(s) and {int} commitments") do |name, unit, carry, prefix, docs, commitments|
  expect(page).to have_css("#spv_details", visible: :all)
  fund = spv_fund(name)
  expect(fund.spv?).to be(true)
  expect(fund.unit_types).to eq(unit)
  expect(fund.folio_id_prefix).to eq(prefix)
  expect(FundUnitSetting.find_by!(fund_id: fund.id, name: unit).carry.to_i).to eq(carry)
  expect(fund.documents.templates.count).to eq(docs)
  expect(fund.capital_commitments.count).to eq(commitments)
end

Then("the SPV {string} still has carry {int}") do |name, carry|
  expect(FundUnitSetting.find_by!(fund_id: spv_fund(name).id).carry.to_i).to eq(carry)
end

Then("the SPV {string} is in the Funds list and the SPVs list") do |name|
  # wait for the creation to land before navigating away
  expect(page).to have_css("#spv_details", visible: :all)
  visit(funds_path)
  expect(page).to have_content(name)
  visit(spvs_path)
  expect(page).to have_css("table td", text: name)
end

# The SPV facts sit in the fund details panel, which starts closed on every fund
def spv_open_fund_details
  find(".show_details_link", match: :first).click
  expect(page).to have_css("#spv_details")
end

Then("the SPV details card of {string} shows:") do |name, table|
  # wait for the creation to land before navigating away
  expect(page).to have_css("#spv_details", visible: :all)
  visit(fund_path(spv_fund(name)))
  spv_open_fund_details
  table.raw.flatten.each { |text| expect(find("#spv_details")).to have_content(text) }
end

Then("the fund {string} shows no SPV details and is not in the SPVs list") do |name|
  visit(fund_path(spv_fund(name)))
  expect(page).to have_content(name)
  expect(page).to have_no_css("#spv_details", visible: :all)
  visit(spvs_path)
  expect(page).to have_css("h1", text: "SPVs")
  expect(page).to have_no_css("table td", text: name)
end

Then("the SPV is refused with {string}") do |message|
  expect(page).to have_css(".alert-danger", text: message)
end

Then("there is/are {int} SPV fund(s)") do |count|
  eventually { expect(Fund.where(vehicle_type: "spv").count).to eq(count) }
end

# ---------------------------------------------------------------- the opportunity and its EOIs

def spv_lp(name)
  lp_entity = FactoryBot.create(:entity, name:, entity_type: "Investor")
  investor = FactoryBot.create(:investor, entity_id: @entity.id, investor_entity_id: lp_entity.id, investor_name: name, category: "LP")
  user = FactoryBot.create(:user, entity: lp_entity)
  InvestorAccess.create!(investor:, user:, entity_id: @entity.id, email: user.email, first_name: user.first_name,
                         last_name: user.last_name, approved: true)
  user.update_columns(curr_role: "investor")
  @lps[name] = { investor:, user: user.reload }
end

# Approved with an allocation, set on the row: the allocation job is not what is under test
def spv_eoi(name, amount, allocated, approved: true)
  lp = @lps[name] || spv_lp(name)
  eoi = ExpressionOfInterest.create!(investment_opportunity: @io, entity: @entity, investor: lp[:investor],
                                     eoi_entity: lp[:investor].investor_entity, user: lp[:user],
                                     amount_cents: amount * 100, approved: false, verified: false, show_data_room: false)
  eoi.update_columns(approved:, allocation_amount_cents: (allocated * 100).round, investor_kyc_id: nil)
  eoi
end

def spv_kyc(name, verified: true)
  lp = @lps[name] || spv_lp(name)
  kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: lp[:investor])
  kyc.update_columns(verified:)
  kyc
end

def spv_opportunity(name)
  @lps = {}
  @io = FactoryBot.create(:investment_opportunity, entity: @entity, company_name: name, currency: "USD",
                                                   fund_raise_amount_cents: 200_000_000, min_ticket_size_cents: 2_500_000)
end

Given("the opportunity {string} with allocations locked") do |name|
  spv_opportunity(name)
  @io.update_columns(lock_allocations: true)
end

Given("the three approved and allocated expressions of interest") do
  spv_eoi("Harbor", 130_000, 100_000)
  spv_eoi("Lena", 260_000, 200_000)
  spv_eoi("Cedar", 125_000, 96_153.84)
end

# ---------------------------------------------------------------- tenant isolation

Given("Orion Capital, another firm with the SPV feature") do
  @orion = FactoryBot.create(:entity, name: "Orion Capital", entity_type: "Investment Fund", currency: "USD")
  %i[enable_spv enable_funds enable_inv_opportunities].each { |flag| @orion.permissions.set(flag) }
  @orion.save!
  @orion_fund = FactoryBot.create(:fund, entity: @orion, name: "Orion Fund I", currency: "USD")
  @orion_admin = FactoryBot.create(:user, entity: @orion)
  @orion_admin.add_role(:company_admin)
end

Given("Sam, an employee of my firm who is not an admin") do
  @sam = FactoryBot.create(:user, entity: @entity)
  @sam.remove_role(:company_admin)
end

When("Orion's admin is signed in") do
  sr_sign_in(@orion_admin)
end

When("Sam is signed in") do
  sr_sign_in(@sam)
end

When("the LP {string} is signed in") do |name|
  sr_sign_in(@lps[name][:user])
end

When("I post a template that copies Orion's fund") do
  browser_submit(:post, spv_templates_path, spv_template: { name: "Borrowed", default_unit_type: "Member", structure: "llc",
                                                            exemption: "506b", ic_exemption: "3c1", carry: 20,
                                                            management_fee: 0, setup_fee: 0, folio_id_prefix: "F-",
                                                            fund_close_name: "First Close", source_fund_id: @orion_fund.id })
end

When("I post vehicle type and market on the fund {string}") do |name|
  fund = spv_fund(name)
  browser_submit(:patch, fund_path(fund), fund: { details: "Forged", vehicle_type: "spv", market: "us" })
end

Then("the fund {string} has no vehicle type or market") do |name|
  fund = spv_fund(name)
  expect(fund.details.to_s).to include("Forged")
  expect([fund.vehicle_type, fund.market]).to eq([nil, nil])
end

def spv_screens
  paths = [spvs_path, new_spv_path, spv_templates_path, new_spv_template_path]
  paths << edit_spv_template_path(spv_template) if SpvTemplate.exists?(entity_id: @entity.id)
  paths << new_investment_opportunity_spv_conversion_path(@io) if @io
  paths
end

Then("the SPV screens are refused") do
  spv_screens.each do |path|
    visit(path)
    expect(page).to have_text(/Access Denied|doesn't exist|not found/i), "#{path} was not refused"
  end
end

Then("there is no SPV menu or button") do
  visit(root_path)
  expect(page).to have_css(".sidebar-link", visible: :all)
  expect(page).to have_no_css("a.sidebar-link[href='/spvs']", visible: :all)
  next unless @io

  visit(investment_opportunity_path(@io))
  expect(page).to have_content(@io.company_name)
  expect(page).to have_no_link("Create SPV", visible: :all)
end

Then("Priya's SPV {string} is refused to me") do |name|
  visit(fund_path(spv_fund(name)))
  expect(page).to have_text("Access Denied")
end

def spv_post_create(name)
  browser_submit(:post, investment_opportunity_spv_conversion_path(@io),
                 spv_template_id: spv_template.id, fund_name: name, commitment_date: Time.zone.today.iso8601)
end

When("I post a new SPV and a creation from the opportunity") do
  @before_counts = [Fund.count, SpvConversion.count]
  browser_submit(:post, spvs_path, spv_template_id: spv_template.id, name: "Forged SPV", target_company: "Forged")
  spv_post_create("Forged SPV")
end

When("I post an undo of the SPV creation") do
  browser_submit(:delete, spv_conversion_path(SpvConversion.completed.last))
end

Then("nothing was created or removed") do
  expect([Fund.count, SpvConversion.count]).to eq(@before_counts)
end

Then("the SPV creation is still in place") do
  conversion = SpvConversion.last
  expect(conversion.status).to eq("completed")
  expect(conversion.fund.deleted_at).to be_nil
end

# ---------------------------------------------------------------- preview

def spv_open_preview
  visit(investment_opportunity_path(@io))
  click_button("Allocation", exact: true)
  click_on("Create SPV")
  expect(page).to have_css("#spv_plan_rows")
end

When("I preview the SPV") do
  spv_open_preview
end

def spv_rows
  expect(page).to have_css("#spv_plan_rows tbody tr")
  all("#spv_plan_rows tbody tr").map { |tr| tr.all("td").map { |td| td.text.strip } }
end

Then("the preview lists {int} rows totalling {float} with accounts {string} to {string}") do |count, total, first, last|
  rows = spv_rows
  expect(rows.size).to eq(count)
  expect(rows.first[3]).to eq(first)
  expect(rows.last[3]).to eq(last)
  expect(page).to have_content(spv_usd(total))
  expect(page).to have_button("Create SPV", disabled: false)
end

Then("previewing created no records") do
  expect([Fund.where(vehicle_type: "spv").count, CapitalCommitment.count, SpvConversion.count, SpvConversionLine.count]).to eq([0, 0, 0, 0])
end

# The budget is on the plan itself: the page layout's queries are not this change's
Then("the preview plan runs at most {int} queries") do |limit|
  io = InvestmentOpportunity.find(@io.id)
  template = spv_template
  queries = []
  subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
    queries << payload[:sql] unless payload[:name].to_s.in?(%w[SCHEMA TRANSACTION]) || payload[:cached]
  end
  SpvConversionPlan.build(io:, template:, fund_name: "Budget SPV", commitment_date: Time.zone.today)
  ActiveSupport::Notifications.unsubscribe(subscriber)
  expect(queries.size).to be <= limit, "#{queries.size} queries:\n#{queries.join("\n")}"
end

Given("a fourth expression of interest from {string} that is not approved") do |name|
  spv_eoi(name, 50_000, 40_000, approved: false)
end

Given("an approved expression of interest from {string} with no allocation") do |name|
  spv_eoi(name, 50_000, 0)
end

Then("{string} is listed as left out because {string}") do |name, reason|
  expect(find("#spv_excluded_rows")).to have_css("tr", text: /#{name}.*#{reason}/m)
  expect(find("#spv_plan_rows")).to have_no_content(name)
end

Then("the preview has no blocker") do
  expect(page).to have_no_css("#spv_blockers")
  expect(page).to have_button("Create SPV", disabled: false)
end

Given("a second expression of interest from {string} allocated {int}") do |name, amount|
  spv_eoi(name, amount, amount)
end

Given("the allocation of {string} is raised by hand to {int}") do |name, amount|
  ExpressionOfInterest.find_by!(investment_opportunity: @io, investor: @lps[name][:investor]).update_columns(allocation_amount_cents: amount * 100)
end

Then("the SPV preview warns {string}") do |text|
  expect(find("#spv_warnings")).to have_content(text)
end

Then("the preview shows {int} rows") do |count|
  expect(spv_rows.size).to eq(count)
end

Given("{string} has an unverified KYC and {string} has two KYCs, the older one verified") do |unverified, two|
  spv_kyc(unverified, verified: false)
  spv_kyc(two, verified: true)
  spv_kyc(two, verified: false)
end

Then("the preview shows the KYC of {string} as {string}") do |name, state|
  row = spv_rows.find { |cells| cells.first == name }
  expect(row[4]).to eq(state)
end

Given("the opportunity's allocations are unlocked") do
  @io.update_columns(lock_allocations: false)
end

When("I lock the allocations from the opportunity page") do
  visit(investment_opportunity_path(@io))
  click_button("Allocation", exact: true)
  click_button("Lock allocations")
  within("#lockAllocationsModal") do
    ["Allocations stop changing", "Everything else stays", "Next: Create SPV"].each { |title| expect(page).to have_content(title) }
    click_button("Lock Allocations")
  end
  expect(page).to have_content("Investment opportunity was successfully updated")
  expect(@io.reload.lock_allocations).to be(true)
end

Given("every allocation is zero") do
  ExpressionOfInterest.where(investment_opportunity: @io).update_all(allocation_amount_cents: 0)
end

Then("the preview is blocked with {string}") do |message|
  expect(find("#spv_blockers")).to have_content(message)
  expect(page).to have_button("Create SPV", disabled: true)
end

# An RM sent the EOI for a client; approval never made (or support removed) the client's investor record
Given("an RM's expression of interest for {string} with no investor record") do |name|
  spv_lp("Bridge Advisors")
  @lps["Bridge Advisors"][:user].add_role(:rm)
  eoi = spv_eoi("Bridge Advisors", 50_000, 40_000)
  eoi.update_columns(investor_name: name, investor_email: "client@example.com")
end

# ---------------------------------------------------------------- create

def spv_confirm
  click_button("Create SPV")
  within("#spvCreateModal") { click_button("Create SPV") }
end

When("I create the SPV from the opportunity") do
  @before_investors = [Investor.count, InvestorKyc.count]
  spv_open_preview
  spv_confirm
  expect(page).to have_content("SPV created with", wait: 30)
end

Given("the SPV has been created from the opportunity") do
  step "I create the SPV from the opportunity"
  @conversion = SpvConversion.completed.last
  @spv = @conversion.fund
end

def spv_commitments
  CapitalCommitment.where(fund_id: @spv.id).order(:folio_id)
end

Then("the SPV has {int} commitments numbered {string} to {string} in unit class {string} dated today") do |count, first, last, unit|
  @conversion = SpvConversion.completed.last
  @spv = @conversion.fund
  list = spv_commitments.to_a
  expect(list.size).to eq(count)
  expect([list.first.folio_id, list.last.folio_id]).to eq([first, last])
  expect(list.map(&:unit_type).uniq).to eq([unit])
  expect(list.map(&:commitment_date).uniq).to eq([Time.zone.today])
  expect(list.sum(&:committed_amount_cents)).to eq(39_615_384)
  expect(@spv.name).to eq("Northstar Robotics SPV")
end

Then("every investor of the SPV has access to it") do
  investor_ids = spv_commitments.map(&:investor_id).uniq
  expect(AccessRight.where(owner: @spv, access_to_investor_id: investor_ids).distinct.count(:access_to_investor_id)).to eq(investor_ids.size)
end

Given("the SPV investor {string} has a verified KYC") do |name|
  @lena_kyc = spv_kyc(name)
end

# Approving an RM's EOI repoints the KYC to the client, leaving eoi.investor as the RM
Given("an RM sent the expression of interest of {string} with the client's KYC") do |name|
  @cedar_kyc = spv_kyc(name)
  spv_lp("Bridge Advisors")
  rm = @lps["Bridge Advisors"][:user]
  rm.add_role(:rm)
  eoi = ExpressionOfInterest.find_by!(investment_opportunity: @io, investor: @lps[name][:investor])
  eoi.update_columns(investor_id: @lps["Bridge Advisors"][:investor].id, user_id: rm.id, investor_kyc_id: @cedar_kyc.id)
end

Then("the commitments reuse those investors and KYCs") do
  list = CapitalCommitment.where(fund_id: SpvConversion.completed.last.fund_id)
  expect(list.find_by!(investor_id: @lps["Lena"][:investor].id).investor_kyc_id).to eq(@lena_kyc.id)
  expect(list.find_by!(investor_id: @lps["Cedar"][:investor].id).investor_kyc_id).to eq(@cedar_kyc.id)
  expect(list.pluck(:investor_id)).not_to include(@lps["Bridge Advisors"][:investor].id)
  expect([Investor.count, InvestorKyc.count]).to eq(@before_investors)
end

def spv_undo
  # Jobs queued, as on Sidekiq, not run inside the request: AccessRightsDeletedJob (any fund delete) raises on the
  # already-deleted folder. active_job_inline_patch.rb puts the inline adapter back after the scenario
  ActiveJob::Base.queue_adapter = :test
  visit(fund_path(@spv))
  click_button("Actions")
  click_button("Undo SPV creation")
  within("#spvUndoModal") { click_button("Undo creation") }
  expect(page).to have_content(/SPV creation undone|cannot be undone/, wait: 30)
  ActiveJob::Base.queue_adapter = :inline
end

When("I undo the SPV creation") do
  spv_undo
end

Then("the SPV creation is undone") do
  expect(page).to have_content("SPV creation undone", wait: 30)
  expect(Fund.where(id: @spv.id)).to be_empty
  expect(CapitalCommitment.where(fund_id: @spv.id)).to be_empty
  expect(@conversion.reload.status).to eq("undone")
end

Then("the investors and KYCs are kept and the opportunity can be edited again") do
  expect([Investor.count, InvestorKyc.count]).to eq(@before_investors)
  # the undo's redirect must not carry DELETE on to the opportunity or its EOIs
  io = InvestmentOpportunity.find(@io.id)
  expect(ExpressionOfInterest.where(investment_opportunity_id: io.id).count).to eq(3)
  # allocations stay locked, as they were; unlocking them is allowed again
  expect(InvestmentOpportunityPolicy.new(@admin, io).toggle_lock_allocations?).to be(true)
  visit(investment_opportunity_path(io))
  expect(page).to have_button("Delete")
end

Then("a new SPV exists with the same investors") do
  expect(Fund.where(vehicle_type: "spv").count).to eq(1)
  expect(CapitalCommitment.count).to eq(3)
  expect([Investor.count, InvestorKyc.count]).to eq(@before_investors)
end

When("I change the commitment date of {string} to yesterday") do |folio|
  visit(edit_capital_commitment_path(spv_commitments.find_by!(folio_id: folio)))
  fill_in("capital_commitment_commitment_date", with: I18n.l(Time.zone.yesterday))
  find("#capital_commitment_commitment_date").send_keys(:tab)
  click_button("Save")
end

Then("the commitment {string} is dated yesterday") do |folio|
  eventually { expect(spv_commitments.find_by!(folio_id: folio).commitment_date).to eq(Time.zone.yesterday) }
end

When("the confirm is submitted twice") do
  2.times { spv_post_create("Northstar SPV I, LLC") }
end

Then("there is one SPV with {int} commitments") do |count|
  expect(Fund.where(vehicle_type: "spv").count).to eq(1)
  expect(CapitalCommitment.count).to eq(count)
  expect(SpvConversion.count).to eq(1)
end

When("the creation job runs again") do
  SpvConversionJob.perform_now(@conversion.id)
end

Then("the commitment of {string} has no KYC and no KYC was made") do |name|
  commitment = CapitalCommitment.find_by!(investor_id: @lps[name][:investor].id)
  expect(commitment.investor_kyc_id).to be_nil
  expect(InvestorKyc.where(investor_id: commitment.investor_id)).to be_empty
end

def spv_member_notices
  Noticed::Notification.where(type: "SpvMemberNotifier::Notification")
end

Then("{string} are each told once of their commitment in the new SPV") do |names|
  spv = SpvConversion.completed.last.fund
  users = names.split(", ").map { |name| @lps.fetch(name)[:user] }
  eventually { expect(spv_member_notices.pluck(:recipient_id)).to match_array(users.map(&:id)) }
  expect(spv_member_notices.map(&:message).uniq).to eq(["You have a commitment in #{spv.name}: send your eligibility declaration and tax form, then sign"])
  eventually do
    mails = ActionMailer::Base.deliveries.select { |mail| mail.subject == "Your commitment in #{spv.name}: what to do next" }
    expect(mails.flat_map(&:to)).to match_array(users.map(&:email))
  end
end

Then("the notice of {string} opens her KYC") do |name|
  sr_sign_in(@lps[name][:user])
  visit(notifications_path)
  expect(page).to have_content("Your commitment in Northstar Robotics SPV: what to do next")
  visit(spv_member_notices.find_by!(recipient_id: @lps[name][:user].id).url)
  expect(page).to have_content(@lena_kyc.full_name)
  expect(page).to have_current_path(investor_kyc_path(@lena_kyc), ignore_query: true)
end

When("the member notice jobs run again") do
  CapitalCommitment.where(fund_id: SpvConversion.completed.last.fund_id).pluck(:id).each { |id| SpvMemberNoticeJob.perform_now(id) }
end

Given("the investor {string} has no login") do |name|
  @lps.fetch(name)[:investor].investor_accesses.destroy_all
end

Given("only the advisor {string} has a login for the investor {string}") do |email, name|
  investor = @lps.fetch(name)[:investor]
  investor.investor_accesses.destroy_all
  advisor = FactoryBot.create(:user, email:, entity: FactoryBot.create(:entity, name: "Wealthwise Advisors", entity_type: "Investor Advisor"))
  access = InvestorAccess.create!(investor:, user: advisor, entity_id: @entity.id, email:, first_name: "Priya", last_name: "Nair", approved: true)
  expect(access.is_investor_advisor).to be(true)
end

Given("the contact of the investor {string} is an advisor at that firm") do |name|
  lp = @lps.fetch(name)
  lp[:user].update_columns(advisor_entity_id: lp[:investor].investor_entity_id)
  lp[:investor].investor_accesses.update_all(is_investor_advisor: true)
end

Then("the reason for {string} is {string}") do |name, reason|
  expect(find("#spv_members_without_login tr", text: name)).to have_content(reason)
end

Then("only {string} is listed as a member with no login") do |name|
  expect(page).to have_css("#spv_members_without_login tbody tr", count: 1)
  expect(find("#spv_members_without_login tbody tr")).to have_content(name)
end

When("I invite {string} for the member {string}") do |email, name|
  find("#spv_members_without_login tr", text: name).click_link("Invite")
  within(".modal.show") do
    fill_in("investor_access_email", with: email)
    fill_in("investor_access_first_name", with: "Casey")
    fill_in("investor_access_last_name", with: "Contact")
    click_button("Save")
  end
end

Then("{string} has the login {string} and is no longer listed") do |name, email|
  # the row says so at once, and the popup has closed
  expect(find("#spv_members_without_login tr", text: name)).to have_content("Login added")
  expect(page).to have_no_css(".modal.show")
  access = InvestorAccess.find_by!(investor: @lps.fetch(name)[:investor], email:)
  expect([access.approved, access.user.email]).to eq([true, email])
  # a fresh look at the page lists nobody
  visit(spv_conversion_path(SpvConversion.completed.last))
  expect(page).to have_content("SPV created with")
  expect(page).to have_no_css("#spv_members_without_login")
end

# The New Commitment form's service; the form itself is covered by the commitment features
When("{string} is added by hand to the new SPV and to an ordinary fund") do |name|
  investor = spv_lp(name)[:investor]
  [@spv, FactoryBot.create(:fund, entity: @entity, name: "Flagship II", currency: "USD")].each do |fund|
    commitment = FactoryBot.build(:capital_commitment, fund:, entity: @entity, investor:, unit_type: fund.unit_types.split(",").first, fund_close: "First Close")
    expect(CapitalCommitmentCreate.call(capital_commitment: commitment)).to be_success
  end
end

# Support removes a fund outside the undo flow (soft delete; fund-delete jobs are not what is under test)
When("support deletes the SPV fund") do
  @spv.update_columns(deleted_at: Time.zone.now)
end

Then("the opportunity can be previewed again") do
  spv_open_preview
  expect(page).to have_no_css("#spv_blockers")
end

Given("a capital call on the SPV with nothing paid") do
  @call = FactoryBot.create(:capital_call, fund: @spv, entity: @entity, call_basis: "Percentage of Commitment",
                                           percentage_called: 10, fund_closes: ["First Close"],
                                           close_percentages: { "First Close" => 10 })
  CapitalCallJob.perform_now(@call.id, "Generate") if CapitalRemittance.where(capital_call_id: @call.id).none?
  expect(CapitalRemittance.where(fund_id: @spv.id).count).to be_positive
end

Then("the call and its remittances are removed") do
  expect(CapitalCall.where(id: @call.id)).to be_empty
  expect(CapitalRemittance.where(fund_id: @spv.id)).to be_empty
end

When("I open the preview and the allocations are then unlocked") do
  spv_open_preview
  @io.update_columns(lock_allocations: false)
end

When("I confirm the SPV") do
  spv_confirm
end

Given("a commitment rule that rejects amounts above {int}") do |amount|
  ValidationRule.create!(entity_id: @entity.id, target_model: "CapitalCommitment", name: "Ticket ceiling", severity: "blocker",
                         enabled: true, params: {}, message_template: "Amount is above the ceiling",
                         condition_tree: { "op" => "AND", "conditions" => [{ "field" => "orig_folio_committed_amount_cents", "op" => "gt", "value" => amount * 100 }] })
end

When("I confirm the SPV from the preview") do
  spv_open_preview
  spv_confirm
end

Then("no SPV was saved and the status page names {string}") do |name|
  expect(page).to have_content("#{name}: Amount is above the ceiling", wait: 30)
  expect(page).to have_content("Nothing was saved")
  expect(Fund.where(vehicle_type: "spv")).to be_empty
  expect(CapitalCommitment.count).to eq(0)
  expect(SpvConversion.last.status).to eq("failed")
end

# ---------------------------------------------------------------- freeze

def spv_snapshot
  [ExpressionOfInterest.where(investment_opportunity: @io).order(:id).map { |e| [e.amount_cents, e.approved, e.allocation_amount_cents] },
   InvestmentOpportunity.find_by(id: @io.id)&.lock_allocations]
end

def spv_expect_refused
  expect(page).to have_text("This opportunity has an SPV. Undo the SPV to change expressions of interest.")
  expect(spv_snapshot).to eq(@frozen)
end

Then("every change to an expression of interest is refused") do
  # an unapproved one, so approve / edit / allocate would otherwise be allowed
  @admin.add_role(:approver)
  extra = spv_eoi("Delta", 50_000, 0, approved: false)
  approved = ExpressionOfInterest.where(investment_opportunity: @io, approved: true).first
  @frozen = spv_snapshot
  browser_submit(:post, expression_of_interests_path, expression_of_interest: { investment_opportunity_id: @io.id, investor_id: @lps["Harbor"][:investor].id, amount: 75_000 })
  spv_expect_refused
  browser_submit(:patch, expression_of_interest_path(extra), expression_of_interest: { amount: 75_000 })
  spv_expect_refused
  browser_submit(:patch, approve_expression_of_interest_path(extra))
  spv_expect_refused
  browser_submit(:patch, approve_expression_of_interest_path(approved))
  spv_expect_refused
  browser_submit(:delete, expression_of_interest_path(approved))
  spv_expect_refused
  browser_submit(:patch, allocate_expression_of_interest_path(extra), expression_of_interest: { allocation_amount: 1000 })
  spv_expect_refused
end

Then("running allocation, unlocking and deleting the opportunity are refused") do
  @frozen = spv_snapshot
  browser_submit(:post, allocate_investment_opportunity_path(@io))
  spv_expect_refused
  browser_submit(:patch, toggle_investment_opportunity_path(@io, lock_allocations: true))
  spv_expect_refused
  browser_submit(:delete, investment_opportunity_path(@io))
  spv_expect_refused
  # no button that would only be refused
  visit(expression_of_interests_path(investment_opportunity_id: @io.id))
  expect(page).to have_css("h1", text: "Interests")
  expect(page).to have_no_link("New interest")
  @io.update_columns(show_express_interest: true)
  [{ preview: true }, { preview: true, template: "light_simple" }].each do |query|
    visit(investment_opportunity_path(@io, query))
    expect(page).to have_content(@io.company_name)
    expect(page).to have_no_link(text: /express interest/i)
  end
end

# ---------------------------------------------------------------- undo refusals

Given("one payment is recorded against a capital call of the SPV") do
  step "a capital call on the SPV with nothing paid"
  remittance = CapitalRemittance.where(fund_id: @spv.id).first
  # validate: false — history: the member paid before a payment from a Blocked member was refused (H17)
  CapitalRemittancePayment.new(fund: @spv, entity: @entity, capital_remittance: remittance, amount_cents: 100,
                               folio_amount_cents: 100, payment_date: Time.zone.today).save!(validate: false)
end

Given("a commitment added to the SPV by hand") do
  FactoryBot.create(:capital_commitment, fund: @spv, entity: @entity, investor: @lps["Harbor"][:investor],
                                         unit_type: "Member", fund_close: "First Close")
end

Given("a document of the SPV has been signed") do
  Document.create!(entity: @entity, name: "Signed Agreement", user: @user, owner: spv_commitments.first,
                   file: spv_template_file).update_columns(esign_status: "completed")
end

# Out for signature with two signers, as the e-sign providers leave it: the document says "requested" until all have signed
def spv_document_out_for_signature(owner, signed:)
  document = Document.create!(entity: @entity, name: "Agreement", user: @user, owner:, file: spv_template_file)
  %w[first second].each { |who| ESignature.create!(document:, entity: @entity, email: "#{who}@example.com", label: "Other") }
  document.e_signatures.update_all(status: "requested")
  document.e_signatures.first.update_columns(status: "signed") if signed
  document.update_columns(sent_for_esign: true, esign_status: "requested")
end

Given("one of the two signers of a {string} document of the SPV has signed") do |kind|
  step "a capital call on the SPV with nothing paid" if kind == "remittance"
  owner = { "commitment" => -> { spv_commitments.first }, "fund" => -> { @spv },
            "remittance" => -> { CapitalRemittance.where(fund_id: @spv.id).first } }.fetch(kind).call
  spv_document_out_for_signature(owner, signed: true)
end

Given("a commitment document of the SPV is sent for signature but not signed") do
  spv_document_out_for_signature(spv_commitments.first, signed: false)
end

Given("a signed copy is filed on the SPV") do
  Document.create!(entity: @entity, name: "LLC Agreement", user: @user, owner: @spv, owner_tag: "Signed", file: spv_template_file)
end

Given("a remittance of the SPV shows money collected but not verified") do
  step "a capital call on the SPV with nothing paid"
  CapitalRemittance.where(fund_id: @spv.id).first.update_columns(collected_amount_cents: 100, verified: false)
end

Then("the undo is refused with {string}") do |message|
  expect(page).to have_content(message, wait: 30)
  expect(Fund.where(id: @spv.id)).to exist
  expect(CapitalCommitment.where(fund_id: @spv.id).count).to be >= 3
  expect(@conversion.reload.status).to eq("completed")
end

# ---------------------------------------------------------------- existing funds and opportunities are unchanged

Given("an ordinary opportunity {string}") do |name|
  spv_opportunity(name)
  spv_lp("Harbor")
end

Then("the fund {string} can be viewed and edited as before") do |name|
  fund = spv_fund(name)
  visit(fund_path(fund))
  expect(page).to have_content(name)
  expect(page).to have_no_css("#spv_details", visible: :all)
  visit(edit_fund_path(fund))
  expect(page).to have_no_content(/vehicle type/i)
  fill_in("fund_tag_list", with: "Growth")
  within("#step-1") { click_button("Next", match: :first) }
  find("#save_fund").click
  eventually { expect(fund.reload.tag_list.to_s).to include("Growth") }
  expect([fund.vehicle_type, fund.market]).to eq([nil, nil])
end

def spv_open_allocation_menu
  visit(investment_opportunity_path(@io))
  expect(page).to have_button("Delete")
  click_button("Allocation", exact: true)
  expect(page).to have_css(".dropdown-item", text: "Allocate")
  expect(page).to have_css(".dropdown-item", text: "Lock interests")
end

Then("the opportunity menu has no SPV items") do
  spv_open_allocation_menu
  expect(page).to have_no_css(".dropdown-item", text: /SPV|Lock allocations/, visible: :all)
end

Then("the opportunity menu keeps its items and adds the SPV ones") do
  spv_open_allocation_menu
  expect(page).to have_css(".dropdown-item", text: "Create SPV")
  expect(page).to have_css(".dropdown-item", text: "Lock allocations")
end

Then("an expression of interest can still be added from the Interests tab") do
  visit(investment_opportunity_path(@io))
  click_on "New interest"
  select("Harbor", from: "expression_of_interest_investor_id")
  fill_in("expression_of_interest_amount", with: 75_000)
  click_on("Save")
  expect(page).to have_content("Expression of interest was successfully created")
end

# ---------------------------------------------------------------- filings that stop an undo (X28, E25)

def spv_form_d(**attributes)
  SpvFiling.create!(entity: @entity, fund: @spv, kind: "form_d", state: "", sequence: 1, triggered_on: Time.zone.today,
                    due_on: Time.zone.today + 15, **attributes)
end

Given("the first sale of the new SPV is confirmed") do
  expect(SpvFirstSale.confirm(@spv, user: @admin, date: Time.zone.today, entered: true)).to be_success
end

Given("proof of the Form D of the new SPV was uploaded") do
  spv_form_d(status: "evidenced", filed_on: Time.zone.today, filed_by: "counsel")
end

Given("the Form D of the new SPV was found on the SEC site") do
  spv_form_d(status: "verified", filed_on: Time.zone.today, accession_number: "0001999999-26-000001")
end

Given("the new SPV owes a Form D") do
  spv_form_d(status: "open", provisional: true)
end

# ---------------------------------------------------------------- signatory emails (H13, E22)

Given("the fund {string} has the signatory {string}") do |name, email|
  spv_fund(name).update!(esign_emails: email)
end

Given("{string} has a KYC signed by {string}") do |name, email|
  spv_kyc(name).update_columns(esign_emails: email)
end

Given("{string} named a signatory on the expression of interest") do |name|
  @signatory = @lps[name][:user]
  ExpressionOfInterest.find_by!(investment_opportunity: @io, investor: @lps[name][:investor]).update_columns(investor_signatory_id: @signatory.id)
end

Then("the preview shows the signatory of {string} as {string}") do |name, email|
  expect(find("#spv_plan_rows tbody tr", text: name)).to have_content(email)
end

Then("the preview does not warn about the fund's signatory") do
  expect(page).to have_content("Fund signatory: gp@example.com")
  expect(page).to have_no_content("No fund signatory email")
end

Then("the SPV is signed for the fund by {string}") do |email|
  @spv = SpvConversion.completed.last.fund
  expect(@spv.esign_emails).to eq(email)
end

Then("the commitments are signed by {string} for {string} and the named signatory for {string}") do |email, first, second|
  emails = spv_commitments.pluck(:investor_id, :esign_emails).to_h
  expect(emails[@lps[first][:investor].id]).to eq(email)
  expect(emails[@lps[second][:investor].id]).to eq(@signatory.email)
end

# ---------------------------------------------------------------- editing the SPV details (H14, X29, X30)

When("I change the SPV {string} to EIN {string}, {string}, {string} and a cap of {string}") do |name, ein, exemption, ic_exemption, cap|
  # wait for the creation, or the last save, to land before navigating away
  expect(page).to have_css("#spv_details", visible: :all)
  visit(fund_path(spv_fund(name)))
  click_button("Actions")
  click_link("Edit Fund")
  # The step bar is drawn once the wizard has started; before that, Next does nothing
  expect(page).to have_css("nav[data-wizard-step-tabs]")
  # Fund details, then signatures and ratios, then the SPV's own step
  click_button("Next")
  click_button("Next: SPV details")
  # The stored EIN is in the box, in full
  expect(find_field("spv_setting_ein").value).to eq(SpvSetting.find_by!(fund: Fund.find_by!(entity_id: @entity.id, name:)).ein.to_s)
  fill_in("spv_setting_ein", with: ein)
  select(exemption, from: "spv_setting_exemption")
  select(ic_exemption, from: "spv_setting_ic_exemption")
  fill_in("spv_setting_max_investors", with: cap)
  within("#step-spv") { click_button("Save") }
end

When("{int} investors are in the SPV {string}") do |count, name|
  expect(page).to have_css("#spv_details", visible: :all)
  @lps = {}
  count.times do |index|
    FactoryBot.create(:capital_commitment, fund: spv_fund(name), entity: @entity, investor: spv_lp("Member #{index}")[:investor],
                                           unit_type: "Member", fund_close: "First Close")
  end
end

Given("my firm has the SPV {string}") do |name|
  fund = FactoryBot.create(:fund, entity: @entity, name:, currency: "USD", vehicle_type: "spv", market: "us")
  fund.create_spv_setting!(entity: @entity, exemption: "506b", ic_exemption: "3c1", structure: "llc", formation_state: "DE", ein: "12-3454471")
end

When("I open and post the details of the SPV {string}") do |name|
  fund = Fund.find_by!(name:)
  visit(edit_spv_path(fund))
  expect(page).to have_text(/Access Denied|doesn't exist|not found/i)
  browser_submit(:patch, fund_path(fund), fund: { tag_list: "Growth" }, spv_setting: { ein: "00-0000000", exemption: "506c", max_investors: 5 })
end

Then("the details of the SPV {string} are unchanged") do |name|
  expect(page).to have_text(/Access Denied|doesn't exist|not found/i)
  setting = Fund.find_by!(name:).spv_setting
  expect([setting.ein, setting.exemption, setting.max_investors]).to eq(["12-3454471", "506b", 100])
end
