# Steps for features/funds/commitments/advisor_onboarding.feature (design: openspec/changes/advisor-lp-onboarding).
# Every When drives the real screens: the fund's Onboarding Partners screen, Onboard LPs, the wizard, the upload form.
# Givens may seed data directly.

Given('{string} is an advisor at {string}') do |email, firm|
  firm_entity = Entity.find_by(name: firm) || FactoryBot.create(:entity, name: firm, entity_type: "Investor Advisor")
  @advisor = FactoryBot.create(:user, email:, first_name: "Priya", last_name: "Nair", entity: firm_entity)
  expect(@advisor.reload.has_cached_role?(:investor_advisor)).to eq(true)
end

def advisor_fund(name)
  Fund.find_by!(name:)
end

# ── The grant, from the fund's own screen ─────────────────────────────────────

Given('the fund admin gives {string} Onboard on {string}') do |email, fund_name|
  log_in(@user)
  visit(fund_onboarding_partners_path(advisor_fund(fund_name)))
  fill_in("email", with: email)
  click_on("Give Onboard")
  expect(page).to have_content("can now onboard LPs into #{fund_name}")
end

When('the fund admin removes Onboard from {string} on {string}') do |email, fund_name|
  log_in(@user)
  visit(fund_onboarding_partners_path(advisor_fund(fund_name)))
  within("#onboarding_partners_table tr", text: email) { click_on("Remove Onboard") }
  expect(page).to have_content("Onboard removed")
end

Then('{string} should hold only the Onboard permission on {string}') do |email, fund_name|
  grant = AccessRight.find_by!(owner: advisor_fund(fund_name), user: User.find_by!(email:))
  expect(grant.permissions.to_a).to eq([:onboard])
end

# An LP made by fund staff (so there is something in the fund the advisor must not see)
Given('the fund admin has onboarded {string} into {string} without an advisor') do |name, fund_name|
  fund = advisor_fund(fund_name)
  onboarding = InvestorOnboarding.new(current_user: @user, investor_name: name, primary_email: "#{name.parameterize}@example.com",
                                      category: Investor.INVESTOR_CATEGORIES(@entity).first, kyc_type: "Individual", add_commitment: true,
                                      fund_id: fund.id, commitment_date: Time.zone.today, fund_close: "First Close", folio_id: "F-#{name.parameterize}")
  expect(InvestorOnboard.call(onboarding:).success?).to eq(true), onboarding.errors.full_messages.to_sentence
end

# ── The advisor's doors ──────────────────────────────────────────────────────

When('the advisor opens Onboard LPs') do
  log_in(@advisor)
  visit(onboard_lps_path)
end

Then('the advisor should see the fund {string} under {string}') do |fund_name, company|
  expect(page).to have_css(".card-header", text: company)
  expect(page).to have_content(fund_name)
  expect(page).to have_link("Onboard one LP")
  expect(page).to have_link("Upload a sheet")
end

Then('the advisor should not see the fund {string}') do |fund_name|
  expect(page).to have_no_content(fund_name)
end

# The entry is gone: no menu item, no fund buttons (an advisor with other clients is sent on to one of them)
Then('the advisor should no longer be able to onboard') do
  expect(page).to have_no_link("Onboard one LP")
  expect(page).to have_no_css("a[href='/onboard_lps']")
end

Then('the advisor should be refused') do
  expect(page).to have_content("Access Denied")
end

When('the advisor opens the wizard for {string}') do |fund_name|
  log_in(@advisor)
  visit(new_investor_onboarding_path(fund_id: advisor_fund(fund_name).id))
end

When('the advisor opens the funds list') do
  log_in(@advisor)
  visit(funds_path)
end

When('the advisor opens the KYC list') do
  visit(investor_kycs_path)
end

Then('the advisor should see the stakeholder {string} in the list') do |name|
  expect(page).to have_content(name)
end

Then('the advisor should not see the stakeholder {string} in the list') do |name|
  expect(page).to have_no_content(name)
end

# The wizard, as the advisor fills it: fund and commitment are fixed, the advisor step is already them.
# advisor: nil keeps the default (the advisor), :none switches the advisor off, an email gives the LP to that colleague
def advisor_wizard(name, fund_name, advisor: nil)
  log_in(@advisor)
  visit(onboard_lps_path)
  within("tr", text: fund_name) { click_on("Onboard one LP") }
  expect(page).to have_css("#advisor_onboarding_banner", text: fund_name)
  click_on("Let's get started")

  # Each Next waits for the next step to show: the stakeholder step checks the name asynchronously before it lets go
  # 2. Stakeholder
  fill_in("investor_onboarding_investor_name", with: name)
  fill_in("investor_onboarding_primary_email", with: "#{name.parameterize}@example.com")
  click_on("Next")
  # 3. User (off) and 4. KYC (Individual)
  expect(page).to have_css(".card-header", text: "3. User", visible: :visible)
  click_on("Next")
  expect(page).to have_css(".card-header", text: "4. KYC", visible: :visible)
  click_on("Next")
  # 5. Commitment: required for an advisor, fund fixed
  expect(page).to have_css(".card-header", text: "5. Commitment", visible: :visible)
  expect(page).to have_css("input[type=checkbox][disabled][data-investor-onboarding-target='addCommitment']", visible: :all)
  expect(page).to have_field("investor_onboarding_fund_close")
  # A fund that already has a close offers it in a select; the first commitment types it
  if page.has_select?("investor_onboarding_fund_close", wait: 0)
    select("First Close", from: "investor_onboarding_fund_close")
  else
    fill_in("investor_onboarding_fund_close", with: "First Close")
  end
  fill_in("investor_onboarding_folio_id", with: "F-#{name.parameterize}")
  click_on("Next")
  # 6. Advisor: already the signed-in advisor
  expect(page).to have_css(".card-header", text: "6. Investor Advisor", visible: :visible)
  expect(page).to have_field("investor_onboarding_advisor_email", with: @advisor.email)
  expect(page).to have_css("#advisor_off_warning", text: "you will not be able to see this stakeholder")
  if advisor == :none
    find("label.ios-toggle:has(#investor_onboarding_add_advisor)").click
  elsif advisor
    fill_in("investor_onboarding_advisor_email", with: advisor)
    fill_in("investor_onboarding_advisor_first_name", with: "Dev")
    fill_in("investor_onboarding_advisor_last_name", with: "Rao")
  end
  click_on("Next")
  # 7. Notify stays off
  expect(page).to have_css(".card-header", text: "7. Send KYC Notification", visible: :visible)
  click_on("Onboard")
end

When('the advisor onboards {string} into {string} through the wizard') do |name, fund_name|
  advisor_wizard(name, fund_name)
end

When('the advisor onboards {string} into {string} through the wizard giving the LP to {string}') do |name, fund_name, colleague|
  advisor_wizard(name, fund_name, advisor: colleague)
end

When('the advisor onboards {string} into {string} through the wizard with no advisor') do |name, fund_name|
  advisor_wizard(name, fund_name, advisor: :none)
end

Given('{string} is a colleague advisor at {string}') do |email, firm|
  firm_entity = Entity.find_by!(name: firm)
  @colleague = FactoryBot.create(:user, email:, first_name: "Dev", last_name: "Rao", entity: firm_entity)
  expect(@colleague.reload.has_cached_role?(:investor_advisor)).to eq(true)
end

Then('the colleague should be the investor advisor of {string} and the advisor should not') do |name|
  investor = Investor.find_by!(investor_name: name)
  expect(InvestorAdvisor.exists?(entity_id: investor.investor_entity_id, user_id: @colleague.id)).to eq(true)
  expect(InvestorAdvisor.exists?(entity_id: investor.investor_entity_id, user_id: @advisor.id)).to eq(false)
end

Then('the advisor and the colleague should both be investor advisors of {string}') do |name|
  investor = Investor.find_by!(investor_name: name)
  expect(InvestorAdvisor.where(entity_id: investor.investor_entity_id).pluck(:user_id)).to match_array([@advisor.id, @colleague.id])
end

Then('the advisor should not be the investor advisor of {string}') do |name|
  investor = Investor.find_by!(investor_name: name)
  expect(InvestorAdvisor.exists?(entity_id: investor.investor_entity_id, user_id: @advisor.id)).to eq(false)
end

Then('{string} should have been onboarded into {string}') do |name, company|
  expect(Investor.find_by!(investor_name: name).entity.name).to eq(company)
end

# E11 - the live check names no one: the advisor cannot open the fund company's other stakeholders
When('the advisor types the name of the existing stakeholder {string} in the wizard for {string}') do |name, fund_name|
  log_in(@advisor)
  visit(new_investor_onboarding_path(fund_id: advisor_fund(fund_name).id))
  click_on("Let's get started")
  fill_in("investor_onboarding_investor_name", with: name)
  fill_in("investor_onboarding_primary_email", with: "fresh-address@example.com")
end

Then('the wizard should say the name is taken without linking to it') do
  expect(page).to have_content("is already the name of a stakeholder in your firm")
  expect(page).to have_no_css("a[href^='/investors/']")
end

# E12 - the Onboard LPs page costs the same however many funds are granted
Given('the fund admin has given {string} Onboard on {int} more funds') do |email, count|
  user = User.find_by!(email:)
  count.times do |i|
    fund = FactoryBot.create(:fund, entity: @entity, name: "Extra Fund #{i}")
    AccessRight.create!(owner: fund, entity_id: @entity.id, user_id: user.id, access_type: "Fund", permissions: [:onboard])
  end
end

Then('Onboard LPs runs no more database queries than it did for one fund') do
  count_queries = lambda do
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { visit(onboard_lps_path) }
    count
  end
  many = count_queries.call
  # The same page with only the first fund granted: the other grants removed
  AccessRight.where(user_id: @advisor.id).where.not(owner_id: @first_grant_fund_id).delete_all
  one = count_queries.call
  puts "Onboard LPs queries: many=#{many} one=#{one}"
  expect(many).to be <= one
end

Given('the advisor has been shown Onboard LPs once with the fund {string}') do |fund_name|
  @first_grant_fund_id = advisor_fund(fund_name).id
end

Then('the advisor should be taken into her new client {string}') do |name|
  expect(page).to have_content("switched to the advisor role for #{name}")
end

Then('{string} should belong to {string} with a commitment in {string}') do |name, company, fund_name|
  investor = Investor.find_by!(investor_name: name)
  expect(investor.entity.name).to eq(company)
  expect(CapitalCommitment.where(investor_id: investor.id, fund_id: advisor_fund(fund_name).id).count).to eq(1)
end

Then('the advisor should be the investor advisor of {string}') do |name|
  investor = Investor.find_by!(investor_name: name)
  expect(InvestorAdvisor.where(entity_id: investor.investor_entity_id, user_id: @advisor.id).exists?).to eq(true)
end

# A form post the screen would not offer, sent from the signed-in page (the fund is one the advisor has no Onboard on)
When('the advisor posts the onboarding form for {string}') do |fund_name|
  log_in(@advisor)
  browser_submit(:post, investor_onboardings_path,
                 investor_onboarding: { investor_name: "Sneaky LP", primary_email: "sneaky@example.com", category: "Prospective",
                                        add_commitment: "1", fund_id: advisor_fund(fund_name).id, commitment_date: Time.zone.today.to_s, fund_close: "First Close", folio_id: "F-SNEAKY" })
end

# ── The sheet ────────────────────────────────────────────────────────────────

When('the advisor uploads the sheet for {string}') do |fund_name|
  log_in(@advisor)
  visit(onboard_lps_path)
  within("tr", text: fund_name) { click_on("Upload a sheet") }
  @upload_page_note = page.has_css?("#upload_fund_note", text: fund_name) && page.find("#upload_fund_note").text
  fill_in("import_upload_name", with: "Advisor sheet")
  attach_file("files[]", @onboarding_sheet_path, make_visible: true)
  click_on("Save")
  expect(page).to have_content("Import Upload:")
  @import_upload = ImportUpload.last
  Chewy.strategy(:bypass) { ImportUploadJob.perform_now(@import_upload.id) }
  @import_upload.reload
end

When('the advisor opens the {string} import for {string}') do |import_type, fund_name|
  log_in(@advisor)
  visit(new_import_upload_path('import_upload[import_type]': import_type, 'import_upload[owner_id]': advisor_fund(fund_name).id, 'import_upload[owner_type]': "Fund"))
end

Then('the upload page should say the sheet is for {string} and the Fund column is optional') do |fund_name|
  expect(@upload_page_note).to include(fund_name)
  expect(@upload_page_note).to include("Fund column is optional")
end

# ── Security ─────────────────────────────────────────────────────────────────

Given('{string} is an employee of the company with no fund access') do |email|
  @employee = FactoryBot.create(:user, email:, entity: @entity)
  @employee.add_role(:employee)
end

When('that employee opens the Onboarding Partners screen for {string}') do |fund_name|
  log_in(@employee)
  visit(fund_onboarding_partners_path(advisor_fund(fund_name)))
end

When('the fund admin tries to give {string} Onboard on {string}') do |email, fund_name|
  log_in(@user)
  visit(fund_onboarding_partners_path(advisor_fund(fund_name)))
  fill_in("email", with: email)
  click_on("Give Onboard")
end

Then('the fund admin should see {string}') do |message|
  expect(page).to have_content(message)
end

# The same post as above but carrying the advisor's own firm as entity_id (a hidden field a forger would add)
When('the advisor posts the onboarding form for {string} with their own firm as the company') do |fund_name|
  log_in(@advisor)
  browser_submit(:post, investor_onboardings_path,
                 investor_onboarding: { investor_name: "Sneaky LP", primary_email: "sneaky@example.com", category: "Prospective",
                                        add_commitment: "1", fund_id: advisor_fund(fund_name).id, commitment_date: Time.zone.today.to_s, fund_close: "First Close", folio_id: "F-SNEAKY",
                                        entity_id: @advisor.entity_id, approved: "1" })
end

# ── Review findings (R1, R2, R5) ─────────────────────────────────────────────

# R5 - the generic Access form: the grant is opened from the list and saved with Read ticked
When('the fund admin saves the access right of {string} on {string} with Read ticked') do |email, fund_name|
  grant = AccessRight.find_by!(owner: advisor_fund(fund_name), user: User.find_by!(email:))
  log_in(@user)
  visit(edit_access_right_path(grant))
  toggle_on("permissions_read")
  click_on("Save")
  expect(page).to have_current_path(access_right_path(grant), wait: 10)
end

Then('{string} should hold the permissions {string} on {string}') do |email, perms, fund_name|
  grant = AccessRight.find_by!(owner: advisor_fund(fund_name), user: User.find_by!(email:))
  expect(grant.permissions.to_a.map(&:to_s).sort).to eq(perms.split(",").map(&:strip).sort)
end

# R2 - an Onboard-only grant is not access to the fund's documents, and is no recipient
Then('{string} should have no data room access for {string}') do |fund_name, email|
  folder = advisor_fund(fund_name).data_room_folder
  expect(folder).to be_present
  expect(AccessRight.where(owner: folder, user: User.find_by!(email:))).to be_empty
end

Then('{string} should not be a notification recipient of {string}') do |email, fund_name|
  user = User.find_by!(email:)
  grant = AccessRight.find_by!(owner: advisor_fund(fund_name), user:)
  expect(grant.users).not_to include(user)
  expect(grant.notification_recipients).to be_empty
end

# R1 - an upload made by fund staff, which an advisor with Onboard on the fund must not be able to touch
Given('the fund admin has an onboarding upload on {string}') do |fund_name|
  fund = advisor_fund(fund_name)
  @staff_upload = ImportUpload.new(entity_id: fund.entity_id, owner: fund, import_type: "InvestorOnboarding", name: "Staff sheet", user_id: @user.id,
                                   status: "Completed", import_file: Rails.public_path.join("sample_uploads/doc_checks.xlsx").open)
  @staff_upload.save!(validate: false)
end

When('the advisor tries to delete the data of that upload') do
  log_in(@advisor)
  browser_submit(:delete, delete_data_import_upload_path(@staff_upload))
end

Then('the advisor should see {string}') do |text|
  expect(page).to have_content(text)
end

# What the advisor himself sees after an upload: his own upload's page, the failed-rows banner and the Results file
Then('the advisor should see the failed rows and the Results file on the upload page') do
  visit(import_upload_path(@import_upload))
  expect(page).to have_content("Import Upload:")
  expect(page).to have_content("Failed to import 1 rows")
  expect(page).to have_link("Results")
end
