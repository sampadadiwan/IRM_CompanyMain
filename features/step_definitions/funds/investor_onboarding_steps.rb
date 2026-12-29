# Steps for features/funds/commitments/investor_onboarding.feature (Onboard Stakeholder wizard).

# ── Setup ─────────────────────────────────────────────────────────────────────

Given('there is an investor advisor {string} named {string} {string} at {string}') do |email, first_name, last_name, firm|
  firm_entity = Entity.find_by(name: firm) || FactoryBot.create(:entity, name: firm, entity_type: "Investor Advisor")
  user = FactoryBot.create(:user, email:, first_name:, last_name:, entity: firm_entity)
  expect(user.reload.has_cached_role?(:investor_advisor)).to eq(true)
end

Given('the fund has an ad-hoc KYC notification {string}') do |subject|
  @custom_notification = @fund.custom_notifications.create!(entity_id: @fund.entity_id, subject:, body: "<p>Please complete your KYC</p>",
                                                            email_method: "adhoc_kyc_notification", for_type: "Fund", enabled: true)
end

Given('the company has a KYC required notification {string}') do |subject|
  @kyc_required_notification = @entity.custom_notifications.create!(entity_id: @entity.id, subject:, body: "<p>Please fill in your KYC</p>",
                                                                    email_method: "notify_kyc_required", for_type: "InvestorKyc", enabled: true)
end

Given('in the wizard I pick the KYC required notification {string}') do |subject|
  @kyc_required_pick = subject
end

Given('the fund has a commitment with folio id {string}') do |folio_id|
  investor = Investor.create!(entity: @fund.entity, investor_name: "Taken LP", primary_email: "taken-lp@example.com", category: "Prospective")
  expect(CapitalCommitmentCreate.call(capital_commitment: CapitalCommitment.new(
    entity_id: @fund.entity_id, fund: @fund, investor:, folio_id:, fund_close: "First Close",
    commitment_date: Time.zone.today, folio_currency: @fund.currency, orig_folio_committed_amount: 0
  )).success?).to eq(true)
end

# ── Onboarding through the service ───────────────────────────────────────────

# "Solo LP" → primary email solo-lp@example.com, folio F-solo-lp. args override the defaults below.
When('I onboard {string} with {string}') do |name, args|
  onboard_through_service(name, args)
end

# The firm is one the company works with, picked from the advisor step's dropdown by its id
When('I onboard {string} with {string} picking the advisor firm {string}') do |name, args, firm|
  onboard_through_service(name, args, advisor_entity_id: Entity.find_by!(name: firm, entity_type: "Investor Advisor").id.to_s)
end

def onboard_through_service(name, args, extra = {})
  slug = name.parameterize
  @onboarding = InvestorOnboarding.new(
    current_user: @user, investor_name: name, primary_email: "#{slug}@example.com",
    category: Investor.INVESTOR_CATEGORIES(@entity).first, tag_list: "Onboarded",
    first_name: "First", last_name: slug.titleize, kyc_type: "Individual",
    fund_id: @fund.id, commitment_date: Time.zone.today, orig_folio_committed_amount: 0, fund_close: "First Close", folio_id: "F-#{slug}",
    advisor_first_name: "Advisor", advisor_last_name: "Person", advisor_entity_id: "other", advisor_entity_name: "Some Advisors",
    send_notification: true, notification_kind: "kyc_required", custom_notification_id: @custom_notification&.id,
    kyc_required_notification_id: @kyc_required_notification&.id
  )
  # Not key_values: it logs model.id, which a form object doesn't have
  @onboarding.assign_attributes(args.split(";").to_h { |kv| kv.split("=", 2) }.merge(extra))
  @onboarding_result = InvestorOnboard.call(onboarding: @onboarding)
end

Then('the onboarding should succeed') do
  expect(@onboarding.errors.full_messages).to eq([])
  expect(@onboarding_result.success?).to eq(true)
end

Then('the onboarding should fail with {string}') do |message|
  expect(@onboarding_result.success?).to eq(false)
  @onboarding.errors.full_messages.join(" | ").should include(message)
end

# ── Onboarding through the wizard ────────────────────────────────────────────

When('I onboard {string} with email {string} through the wizard with a commitment and the advisor {string}') do |name, email, advisor_email|
  visit(new_investor_onboarding_path)
  click_on("Let's get started")

  # 2. Stakeholder
  fill_in("investor_onboarding_investor_name", with: name)
  fill_in("investor_onboarding_primary_email", with: email)
  fill_in("investor_onboarding_tag_list", with: "Onboarded")
  click_on("Next")

  # 3. User (off by default)
  find("label.ios-toggle:has(#investor_onboarding_add_user)").click
  fill_in("investor_onboarding_first_name", with: "Zed")
  fill_in("investor_onboarding_last_name", with: "Partner")
  click_on("Next")

  # 4. KYC (Individual by default)
  expect(page).to have_select("investor_onboarding_kyc_type", selected: "Individual")
  click_on("Next")

  # 5. Commitment: the fund's fields arrive by turbo-stream once a fund is picked
  find("label.ios-toggle:has(#investor_onboarding_add_commitment)").click
  select(@fund.name, from: "investor_onboarding_fund_id")
  expect(page).to have_field("investor_onboarding_fund_close")
  fill_in("investor_onboarding_fund_close", with: "First Close")
  fill_in("investor_onboarding_folio_id", with: "F-ZED")
  click_on("Next")

  # 6. Advisor
  find("label.ios-toggle:has(#investor_onboarding_add_advisor)").click
  fill_in("investor_onboarding_advisor_email", with: advisor_email)
  fill_in("investor_onboarding_advisor_first_name", with: "Ada")
  fill_in("investor_onboarding_advisor_last_name", with: "Vise")
  # Not a firm this company works with yet, so it is "Other" - the name box shows only for that
  expect(page).to have_no_field("investor_onboarding_advisor_entity_name")
  select("Other (enter name)", from: "investor_onboarding_advisor_entity_id")
  fill_in("investor_onboarding_advisor_entity_name", with: "Vise Advisors")
  click_on("Next")

  # 7. Notify (off by default; KYC required once switched on)
  expect(page).to have_unchecked_field("investor_onboarding_send_notification", visible: :all)
  find("label.ios-toggle:has(#investor_onboarding_send_notification)").click
  expect(page).to have_checked_field("investor_onboarding_notification_kind_kyc_required")
  select(@kyc_required_pick, from: "investor_onboarding_kyc_required_notification_id") if @kyc_required_pick
  click_on("Onboard")
end

Then('I should see the onboarding notice {string}') do |message|
  expect(page).to have_content(message)
end

# ── Outcomes ─────────────────────────────────────────────────────────────────

def onboarded_investor(name)
  @entity.investors.find_by!(investor_name: name)
end

Then('the stakeholder {string} should have an approved user {string}') do |name, email|
  access = onboarded_investor(name).investor_accesses.find_by!(email:)
  expect(access.approved).to eq(true)
  expect(access.user.email).to eq(email)
end

Then('the stakeholder {string} should have a blank {string} KYC') do |name, kyc_type|
  kycs = onboarded_investor(name).investor_kycs
  expect(kycs.count).to eq(1)
  kyc = kycs.first
  expect(kyc.kyc_type).to eq(InvestorKyc.kyc_types.key(kyc_type))
  expect(kyc.type).to eq((kyc_type == "Individual" ? "IndividualKyc" : "NonIndividualKyc"))
  expect(kyc.completed_by_investor).to eq(false)
end

Then('the stakeholder {string} should have a commitment of 0 in the fund linked to its KYC') do |name|
  investor = onboarded_investor(name)
  commitment = @fund.capital_commitments.find_by!(investor:)
  expect(commitment.committed_amount_cents).to eq(0)
  expect(commitment.investor_kyc_id).to eq(investor.investor_kycs.first.id)
end

Then('the stakeholder {string} should have no commitments') do |name|
  expect(CapitalCommitment.exists?(investor: onboarded_investor(name))).to eq(false)
end

Then('{string} should be an investor advisor of {string} in the fund') do |email, name|
  investor = onboarded_investor(name)
  advisor = InvestorAdvisor.find_by!(entity_id: investor.investor_entity_id, email:)
  expect(AccessRight.where(owner: @fund, user_id: advisor.user_id).count).to be > 0
  expect(investor.investor_accesses.find_by!(email:).approved).to eq(true)
end

Then('there should be no stakeholder {string}') do |name|
  expect(@entity.investors.exists?(investor_name: name)).to eq(false)
end

Then('there should be no user {string}') do |email|
  expect(User.exists?(email:)).to eq(false)
end

# Jobs run inline in tests, but the wizard's request runs on the app server's thread
def onboarding_mails_to(email, subject_part)
  deadline = 10.seconds.from_now
  loop do
    mails = ActionMailer::Base.deliveries.select { |m| Array(m.to).include?(email) && m.subject.to_s.include?(subject_part) }
    return mails if mails.any? || Time.current > deadline

    sleep 0.25
  end
end

Then('{string} should receive the KYC required email') do |email|
  onboarding_mails_to(email, "Request to add KYC").should_not be_empty
end

Then('{string} should not receive the KYC required email') do |email|
  ActionMailer::Base.deliveries.select { |m| Array(m.to).include?(email) && m.subject.to_s.include?("Request to add KYC") }.should be_empty
end

Then('{string} should receive an email with subject containing {string}') do |email, subject_part|
  onboarding_mails_to(email, subject_part).should_not be_empty
end

Then('{string} should not receive an email with subject containing {string}') do |email, subject_part|
  ActionMailer::Base.deliveries.select { |m| Array(m.to).include?(email) && m.subject.to_s.include?(subject_part) }.should be_empty
end

# ── Advisor lookup ───────────────────────────────────────────────────────────

When('I look up the advisor {string} in the onboarding wizard') do |email|
  visit(advisor_lookup_investor_onboardings_path(email:))
  @advisor_lookup = JSON.parse(page.find("body").text)
end

Then('the advisor lookup should return {string} {string} at {string}') do |first_name, last_name, firm|
  expect(@advisor_lookup.slice("first_name", "last_name", "entity_name")).to eq({ "first_name" => first_name, "last_name" => last_name, "entity_name" => firm })
end

Then('the advisor lookup should return nothing') do
  expect(@advisor_lookup).to eq({})
end

# ── Duplicate stakeholder name / email ───────────────────────────────────────

# Nothing else was created by the refused onboarding (the Background makes no stakeholders)
Then('{string} should be the only stakeholder onboarded') do |name|
  expect(Investor.where(entity_id: @entity.id).pluck(:investor_name)).to eq([name])
end

When('I start onboarding {string} with the email {string}') do |name, email|
  visit(new_investor_onboarding_path)
  click_on("Let's get started")
  fill_in("investor_onboarding_investor_name", with: name)
  fill_in("investor_onboarding_primary_email", with: email)
end

When('I click Next on the Stakeholder step') do
  within("#step-2") { click_on("Next") }
end

Then('the Stakeholder step should say the primary email belongs to {string}') do |name|
  within("#primary_email_duplicate") do
    expect(page).to have_content("Primary email is already the primary email of a stakeholder in your firm")
    expect(page).to have_link(name, href: investor_path(Investor.find_by!(entity_id: @entity.id, investor_name: name)))
  end
  expect(page).to have_css("#investor_onboarding_primary_email.is-invalid")
end

Then('the wizard should still be on the Stakeholder step') do
  expect(page).to have_css("#step-2", visible: :visible)
  expect(page).to have_css("#step-3", visible: :hidden)
end

When('I change the primary email to {string} and click Next') do |email|
  fill_in("investor_onboarding_primary_email", with: email)
  expect(page).to have_no_css("#investor_onboarding_primary_email.is-invalid") # the live check cleared it
  within("#step-2") { click_on("Next") }
end

Then('the wizard should be on the User step') do
  expect(page).to have_css("#step-3", visible: :visible)
  # The user fields stay hidden until "Add the primary email as a user" is switched on (off by
  # default), so the step's own toggle is what shows we arrived
  within("#step-3") { expect(page).to have_content("Add the primary email as a user") }
end

# ── Advisor firm ─────────────────────────────────────────────────────────────

Given('another company called {string} is on CapHive') do |name|
  @other_company = FactoryBot.create(:entity, name:, entity_type: "Investment Fund")
end

Then('the advisor {string} should belong to a new firm {string}, not to that company') do |email, name|
  firm = User.find_by!(email:).entity
  expect([firm.name, firm.entity_type]).to eq([name, "Investor Advisor"])
  expect(firm.id).not_to eq(@other_company.id)
end

Then('the advisor {string} should belong to the firm {string}') do |email, name|
  expect(User.find_by!(email:).entity).to eq(Entity.find_by!(name:, entity_type: "Investor Advisor"))
end

Then("the onboarding wizard's advisor firms should be {string}") do |names|
  expect(InvestorOnboarding.new(current_user: @user).advisor_firms.pluck(:name)).to eq(names.split(",").map(&:strip))
end

# ── Tax ID ───────────────────────────────────────────────────────────────────

Then('the KYC of {string} should have the Tax ID {string}') do |name, pan|
  expect(InvestorKyc.find_by!(investor_id: onboarded_investor(name).id).PAN).to eq(pan)
end

Then('the KYC of {string} should have no Tax ID') do |name|
  InvestorKyc.find_by!(investor_id: onboarded_investor(name).id).PAN.should be_blank
end

# From the Stakeholder step (I start onboarding ...): past the User step (left off) to the KYC step
When('I go on to the KYC step and enter the Tax ID {string}') do |pan|
  within("#step-2") { click_on("Next") }
  within("#step-3") { click_on("Next") }
  expect(page).to have_css("#step-4", visible: :visible)
  fill_in("investor_onboarding_pan", with: pan)
end

When('I change the Tax ID to {string}') do |pan|
  fill_in("investor_onboarding_pan", with: pan)
end

# A warning, not an error: the field is not marked invalid. The stakeholder is named and linked to the
# KYC holding the Tax ID because this company admin may open that KYC.
Then('the KYC step should warn that the Tax ID is on the KYC of {string}') do |name|
  kyc = InvestorKyc.find_by!(investor_id: onboarded_investor(name).id)
  within("#tax_id_duplicate") do
    expect(page).to have_content("is already on the KYC of another stakeholder in your firm")
    expect(page).to have_link(name, href: investor_kyc_path(kyc))
  end
  expect(page).to have_no_css("#investor_onboarding_pan.is-invalid")
end

Then('the KYC step should show no Tax ID warning') do
  expect(page).to have_css("#tax_id_duplicate.d-none", visible: :all)
end

When('I click Next on the KYC step') do
  within("#step-4") { click_on("Next") }
end

Then('the wizard should be on the Commitment step') do
  expect(page).to have_css("#step-5", visible: :visible)
  within("#step-5") { expect(page).to have_content("Add a commitment") }
end

# ── Generate document ────────────────────────────────────────────────────────

# Switches off "Generate only when KYC is verified" on the template (Document#require_kyc_verified)
Given("the fund's template {string} generates for unverified KYCs") do |name|
  @fund.documents.templates.find_by!(name:).update!(require_kyc_verified: false)
end

# Generated documents carry the template's name (CapitalCommitmentDocJob#generate_doc_name, or a name pattern
# containing it); templates themselves are excluded
def generated_commitment_documents(name, template)
  commitment = CapitalCommitment.find_by!(investor_id: onboarded_investor(name).id)
  commitment.documents.not_templates.where("documents.name LIKE ?", "%#{template}%")
end

Then('the commitment of {string} should have a generated {string} document') do |name, template|
  expect(generated_commitment_documents(name, template).count).to eq(1)
end

Then('the commitment of {string} should have no generated {string} document') do |name, template|
  expect(generated_commitment_documents(name, template)).to be_empty
end

Then('the onboarding should have no warnings') do
  expect(@onboarding_result.warnings).to eq([])
end

Then('the uploader should have a warning alert containing {string}') do |text|
  expect(UserAlert.where(user_id: @user.id, level: "warning").pluck(:message).join(" | ")).to include(text)
end

Then('I should see the onboarding warning {string}') do |text|
  within(".alert-warning") { expect(page).to have_content(text) }
end

# Steps 2 → 5 with a commitment in the onboarding fund, the template picked and "Generate this document now" on
When('I onboard {string} through the wizard with the commitment template {string} generated now') do |name, template|
  visit(new_investor_onboarding_path)
  click_on("Let's get started")
  fill_in("investor_onboarding_investor_name", with: name)
  fill_in("investor_onboarding_primary_email", with: "#{name.parameterize}@example.com")
  within("#step-2") { click_on("Next") }
  within("#step-3") { click_on("Next") }
  within("#step-4") { click_on("Next") }

  # 5. Commitment: the template select and the toggle arrive with the fund's fields (turbo-stream)
  find("label.ios-toggle:has(#investor_onboarding_add_commitment)").click
  select(@fund.name, from: "investor_onboarding_fund_id")
  expect(page).to have_select("investor_onboarding_commitment_template")
  fill_in("investor_onboarding_fund_close", with: "First Close")
  fill_in("investor_onboarding_folio_id", with: "F-#{name.parameterize}")
  select(template, from: "investor_onboarding_commitment_template")
  find("label.ios-toggle:has(#investor_onboarding_generate_documents)").click
  within("#step-5") { click_on("Next") }
  within("#step-6") { click_on("Next") }
  click_on("Onboard")
end
