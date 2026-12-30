# Steps for features/funds/commitments/ask_for_kyc.feature. The firm, @io and @lps come from spv_steps.rb; the records
# (@advisor_owners), prospect_wizard and prospect_sign_in from advisor_replaces_rm_steps.rb.

def afk_owner(name) = @advisor_owners.fetch(name).reload

def afk_investor(name) = Investor.find_by!(investor_name: name, entity: @entity)

# The interest or deal investor of one investor in an opportunity, deal or sale
def afk_record(name, target)
  case (owner = afk_owner(target))
  when InvestmentOpportunity then ExpressionOfInterest.find_by!(investment_opportunity: owner, investor: afk_investor(name))
  when Deal then DealInvestor.find_by!(deal: owner, investor: afk_investor(name))
  else Interest.find_by!(secondary_sale: owner, investor: afk_investor(name))
  end
end

def afk_as(user)
  Capybara.reset_sessions!
  log_in(user)
end

def afk_kyc(name, form: nil, verified: false)
  kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @lps[name]&.dig(:investor) || spv_lp(name)[:investor], kyc_type: "Individual",
                                         full_name: [name, form, "KYC"].compact.join(" "))
  form_type = @entity.form_types.find_by!(name: "IndividualKyc", tag: form) if form
  # On the row: neither the form nor the verification is what is under test here
  kyc.update_columns(verified:, type: "IndividualKyc", **(form_type ? { form_type_id: form_type.id } : {}))
  kyc.reload
end

Given('the firm uses secondary sales') do
  [@entity, @admin].each do |holder|
    holder.permissions.set(:enable_secondary_sale)
    holder.save!
  end
end

# ── The advisor's form ───────────────────────────────────────────────────────

Then('the advisor is taken into {string} and their KYC, linked to their record in {string}') do |name, target|
  eventually { expect(afk_investor(name).investor_kycs.count).to eq(1) }
  kyc = afk_investor(name).investor_kycs.first
  prospect_lands_on_kyc(kyc)
  expect(afk_record(name, target).investor_kyc_id).to eq(kyc.id)
end

Then('the advisor can open the form of that KYC') do
  kyc = InvestorKyc.last
  visit(edit_investor_kyc_path(kyc))
  expect(page).to have_no_content(/access denied/i)
  expect(page).to have_field("individual_kyc_full_name", visible: :all)
end

Then('the contacts of {string} have access to {string}') do |name, target|
  owner = afk_owner(target)
  investor = afk_investor(name)
  expect(AccessRight.where(owner:, access_to_investor_id: investor.id).pluck(:metadata).include?("Buyer")).to be(owner.is_a?(SecondarySale))
  expect(AccessRight.exists?(owner:, access_to_investor_id: investor.id)).to be(true)
end

# ── Moving forward ───────────────────────────────────────────────────────────

# Each record's own way: Approve, Active on the edit form, Shortlist. While the button is off, the same request is sent
# straight to the server, which must refuse too
When('the admin tries to move {string} forward in {string}') do |name, target|
  record = afk_record(name, target)
  afk_as(@admin)
  case record
  when DealInvestor
    visit(edit_deal_investor_path(record))
    select("Active", from: "deal_investor_status")
    click_on("Save")
    expect(page).to have_content(record.waiting_for_kyc? ? "Waiting for KYC" : "successfully updated")
  when ExpressionOfInterest
    visit(expression_of_interest_path(record))
    if record.waiting_for_kyc?
      expect(page).to have_button("Approve", disabled: true)
      browser_submit(:patch, approve_expression_of_interest_path(record))
    else
      click_on("Approve", match: :first)
      within("#confirmModal") { click_button("Approve") } if page.has_css?("#confirmModal.show", wait: 2)
    end
  else
    # Only a company lists its sales (SaleBasePolicy::Scope)
    [@entity, @admin].each { |holder| holder.update_columns(entity_type: "Company") }
    visit(interests_path(secondary_sale_id: record.secondary_sale_id))
    click_on("Change Status", match: :first)
    if record.waiting_for_kyc?
      expect(page).to have_button("Shortlist", disabled: true)
      browser_submit(:patch, short_list_interest_path(record), short_listed_status: "short_listed")
      expect(page).to have_content("Waiting for KYC")
    else
      click_on("Shortlist")
    end
  end
end

def afk_forward?(record)
  record.reload
  case record
  when DealInvestor then record.status == "Active"
  when ExpressionOfInterest then record.approved == true
  else record.short_listed
  end
end

Then('{string} has not moved in {string}, waiting for KYC') do |name, target|
  record = afk_record(name, target)
  expect(afk_forward?(record)).to be(false)
  visit(polymorphic_path(record))
  expect(page).to have_content("Waiting for KYC")
end

Then('{string} has moved forward in {string}') do |name, target|
  eventually { expect(afk_forward?(afk_record(name, target))).to be(true) }
end

When('the firm verifies the KYC of {string}') do |name|
  kyc = afk_investor(name).investor_kycs.first
  afk_as(@admin)
  # The request the Verify button of the KYC page sends
  browser_submit(:put, toggle_verified_investor_kyc_path(kyc))
  eventually { expect(kyc.reload.verified).to be(true) }
end

# ── Who opens the KYC ────────────────────────────────────────────────────────

Given('{string} is in {string} with a KYC that is not verified') { |name, target| afk_in_deal(name, target, verified: false) }
Given('{string} is in {string} with a verified KYC') { |name, target| afk_in_deal(name, target, verified: true) }

def afk_in_deal(name, target, verified:)
  kyc = afk_kyc(name, verified:)
  deal = afk_owner(target)
  deal_investor = DealInvestor.create!(deal:, entity: @entity, investor: kyc.investor, investor_kyc: kyc, status: "Pending",
                                       primary_amount: 40_000, skip_activity_generation: true)
  # Its own steps, starting on the deal's first
  deal_investor.create_activities
  deal_investor.update_columns(deal_activity_id: DealActivity.templates(deal).order(:sequence).pick(:id))
end

When('the advisor opens the KYC of {string}') do |name|
  prospect_sign_in
  visit(investor_kyc_path(InvestorKyc.find_by!(investor: @lps[name][:investor])))
end

When(/^an employee (with|without) access to "([^"]*)" opens the KYC of "([^"]*)"$/) do |access, target, name|
  employee = FactoryBot.create(:user, entity: @entity)
  employee.remove_role(:company_admin)
  AccessRight.create!(entity: @entity, owner: afk_owner(target), user_id: employee.id, notify: false, permissions: [:read]) if access == "with"
  afk_as(employee)
  visit(investor_kyc_path(InvestorKyc.find_by!(investor: @lps[name][:investor])))
end

Then('the KYC is refused') { expect(page).to have_content(/access denied/i) }

Then('the KYC is shown') do
  expect(page).to have_no_content(/access denied/i)
  expect(page).to have_content("Harbor KYC")
end

# ── An investor on their own ─────────────────────────────────────────────────

Given('{string} can see {string}') do |name, target|
  owner = afk_owner(target)
  AccessRight.create!(entity: @entity, owner:, access_to_investor_id: @lps[name][:investor].id, notify: false, access_type: owner.class.name,
                      metadata: owner.is_a?(SecondarySale) ? "Buyer" : "Investor")
end

Given('{string} has a KYC') { |name| @afk_kyc = afk_kyc(name) }

def afk_open_interest_form(name, target)
  owner = afk_owner(target)
  afk_as(@lps[name][:user])
  if owner.is_a?(InvestmentOpportunity)
    visit(new_expression_of_interest_path('expression_of_interest[investment_opportunity_id]': owner.id))
    fill_in("expression_of_interest_amount", with: 40_000)
  else
    visit(new_interest_path('interest[secondary_sale_id]': owner.id))
    fill_in("interest_buyer_entity_name", with: name)
    fill_in("interest_quantity", with: 100)
    fill_in("interest_price", with: 200)
  end
end

When('{string} sends an interest in {string} as a {string}') do |name, target, kyc_type|
  afk_open_interest_form(name, target)
  select(kyc_type, from: "kyc_type")
  click_on("Save")
end

Then('{string} is on the page of a new {string} KYC, linked to their interest in {string}') do |name, kyc_type, target|
  expect(page).to have_content("Please fill in your KYC")
  kyc = @lps[name][:investor].investor_kycs.reload.sole
  expect(page).to have_current_path(investor_kyc_path(kyc), ignore_query: true)
  expect(InvestorKyc.kyc_types[kyc.kyc_type] || kyc.kyc_type).to eq(kyc_type)
  expect(afk_record(name, target).investor_kyc_id).to eq(kyc.id)
end

Then('the link to that KYC was emailed to {string}') do |name|
  eventually { expect(ActionMailer::Base.deliveries.select { |mail| mail.subject.match?(/kyc/i) }.flat_map(&:to)).to include(@lps[name][:user].email) }
end

When('{string} sends an interest in {string} without choosing a KYC') do |name, target|
  afk_open_interest_form(name, target)
  click_on("Save")
end

Then('the interest is refused because a KYC {string}') { |text| expect(page).to have_content(text) }

When('{string} chooses their KYC and saves') do |_name|
  select(@afk_kyc.full_name, from: page.has_css?("#interest_investor_kyc_id", wait: 0) ? "interest_investor_kyc_id" : "expression_of_interest_investor_kyc_id")
  click_on("Save")
  expect(page).to have_content("successfully created")
end

Then('the interest of {string} in {string} uses that KYC and no other was made') do |name, target|
  expect(afk_record(name, target).investor_kyc_id).to eq(@afk_kyc.id)
  expect(InvestorKyc.where(investor: @lps[name][:investor]).count).to eq(1)
end

When('{string} posts an interest in {string} with the KYC of another investor') do |name, target|
  other = afk_kyc("Cedar")
  afk_as(@lps[name][:user])
  browser_submit(:post, interests_path, interest: { secondary_sale_id: afk_owner(target).id, investor_id: @lps[name][:investor].id, investor_kyc_id: other.id,
                                                    buyer_entity_name: name, quantity: 100, price: 200 })
end

Then('no interest was made in {string}') do |target|
  expect(page).to have_content("belongs to another investor")
  expect(Interest.where(secondary_sale: afk_owner(target))).to be_empty
end

# ── A deal's steps and bulk changes ──────────────────────────────────────────

Given('the firm has a Deal {string} with the steps {string}') do |name, steps|
  deal = (@advisor_owners ||= {})[name] = myc_owner("Deal", name)
  steps.split(", ").each.with_index(1) { |title, sequence| DealActivity.create!(deal:, entity: @entity, title:, sequence:, days: 5, status: :Incomplete) }
end

def afk_step(name, target)
  record = afk_record(name, target)
  record.deal_activities.find_by!(template_id: record.deal_activity_id)
end

When('the admin marks the step of {string} in {string} as done') do |name, target|
  step_record = afk_step(name, target)
  afk_as(@admin)
  browser_submit(:patch, deal_activity_path(step_record), deal_activity: { status: "Complete" })
end

Then('{string} is still on the step {string} of {string}, which is not done') do |name, title, target|
  current = afk_step(name, target)
  expect([current.title, current.Complete?]).to eq([title, false])
end

When('the admin advances {string} and {string} in {string} together') do |first, second, target|
  afk_as(@admin)
  browser_submit(:patch, bulk_advance_activity_deal_investors_path, ids: [first, second].map { |name| afk_record(name, target).id })
end

Then('{string} is on the step {string} and {string} is on the step {string} of {string}') do |first, first_step, second, second_step, target|
  eventually { expect([afk_step(first, target).title, afk_step(second, target).title]).to eq([first_step, second_step]) }
end

When('the admin sets {string} and {string} in {string} to {string} together') do |first, second, target, status|
  afk_as(@admin)
  browser_submit(:patch, bulk_update_status_deal_investors_path, ids: [first, second].map { |name| afk_record(name, target).id }, status:)
end

Then('{string} is {string} and {string} is {string} in {string}') do |first, first_status, second, second_status, target|
  eventually { expect([afk_record(first, target).status, afk_record(second, target).status]).to eq([first_status, second_status]) }
end

When('the admin changes {string} in {string} to {string}') do |name, target, status|
  afk_as(@admin)
  visit(edit_deal_investor_path(afk_record(name, target)))
  select(status, from: "deal_investor_status")
  click_on("Save")
  expect(page).to have_content("successfully updated")
end

Then('{string} is still {string} in {string}, and their details can be edited') do |name, status, target|
  visit(edit_deal_investor_path(afk_record(name, target)))
  fill_in("deal_investor_source", with: "A friend")
  click_on("Save")
  expect(page).to have_content("successfully updated")
  expect([afk_record(name, target).status, afk_record(name, target).source]).to eq([status, "A friend"])
end

# ── The KYC form ─────────────────────────────────────────────────────────────

Given('the firm has the KYC forms {string} and {string}') do |*tags|
  %w[IndividualKyc NonIndividualKyc].each do |name|
    tags.each { |tag| @entity.form_types.find_by(name:, tag:) || FormType.create!(entity: @entity, name:, tag:) }
  end
end

When('the admin sets {string} to ask for a KYC on the form {string}') do |target, form|
  owner = afk_owner(target)
  key = owner.model_name.param_key
  afk_as(@admin)
  visit(edit_polymorphic_path(owner))
  toggle_on("#{key}_ask_for_kyc")
  select(form, from: "#{key}_individual_kyc_form_type_id")
  click_on("Save")
  eventually { expect(owner.reload.individual_kyc_form_type&.tag).to eq(form) }
end

Then('the KYC of {string} is on the form {string}') { |name, form| expect(afk_investor(name).investor_kycs.first.form_type.tag).to eq(form) }

When('the admin creates the fund {string} that takes the KYC form {string}') do |name, form|
  afk_as(@admin)
  visit(new_fund_path)
  fill_in("fund_name", with: name)
  select("USD", from: "fund_currency")
  select(form, from: "fund_individual_kyc_form_type_id")
  within("#step-1") { click_on("Next") }
  find("#fund_next_to_features", visible: true).click
  within("#step-features") { click_on("Save") }
  eventually { expect(Fund.find_by!(name:).individual_kyc_form_type&.tag).to eq(form) }
end

Given('the firm also has the fund {string}') { |name| FactoryBot.create(:fund, entity: @entity, name:, currency: "USD") }

Then("the KYC form of {string} can't be changed any more") do |name|
  visit(edit_fund_path(Fund.find_by!(name:)))
  expect(page).to have_field("fund_individual_kyc_form_type_id", disabled: true, visible: :all)
end

When('the admin adds a commitment of {string} to {string} with their KYC on the form {string}') do |name, fund_name, form|
  fund = Fund.find_by!(name: fund_name)
  kyc = @lps[name][:investor].investor_kycs.find_by(full_name: "#{name} #{form} KYC") || afk_kyc(name, form:)
  afk_as(@admin)
  visit(new_capital_commitment_path('capital_commitment[fund_id]': fund.id))
  # Choosing the investor loads their KYCs
  select(name, from: "capital_commitment_investor_id")
  select(kyc.full_name, from: "capital_commitment_investor_kyc_id")
  fill_in("capital_commitment_commitment_date", with: Time.zone.today)
  fill_in("capital_commitment_folio_id", with: "AFK-#{form}")
  fund.capital_commitments.exists? ? select("First Close", from: "capital_commitment_fund_close") : fill_in("capital_commitment_fund_close", with: "First Close")
  fill_in("capital_commitment_orig_folio_committed_amount", with: 100_000)
  # Asked for when the fund has classes of units
  select(fund.unit_types_list.first, from: "capital_commitment_unit_type") if page.has_css?("#capital_commitment_unit_type", wait: 0)
  click_on("Save")
  # Saved or refused, before the next sign-in cuts the request off
  expect(page).to have_content(/successfully created|prohibited this capital_commitment/)
end

Then('the commitment to {string} is refused, naming the form {string}') do |fund_name, form|
  expect(page).to have_content("must be on the KYC form \"#{form}\"")
  expect(Fund.find_by!(name: fund_name).capital_commitments).to be_empty
end

Then('{string} has {int} commitment(s) in {string}') do |name, count, fund_name|
  eventually { expect(Fund.find_by!(name: fund_name).capital_commitments.where(investor: @lps[name][:investor]).count).to eq(count) }
end

When('the admin posts the KYC form {string} to {string}') do |form, fund_name|
  browser_submit(:patch, fund_path(Fund.find_by!(name: fund_name)),
                 fund: { details: "Forged", individual_kyc_form_type_id: @entity.form_types.find_by!(name: "IndividualKyc", tag: form).id })
end

Then('{string} still takes any KYC form') do |fund_name|
  fund = Fund.find_by!(name: fund_name)
  # The rest of the save went through, so the request did arrive
  expect([fund.details.to_s.include?("Forged"), fund.individual_kyc_form_type_id]).to eq([true, nil])
end

Given('{string} has KYCs on the forms {string} and {string}') { |name, *forms| forms.each { |form| afk_kyc(name, form:) } }

Given(/^"([^"]*)" takes (?:the KYC form "([^"]*)"|any KYC form)$/) do |target, form|
  afk_owner(target).update!(individual_kyc_form_type: form && @entity.form_types.find_by!(name: "IndividualKyc", tag: form))
end

When('the admin chooses {string} on a new commitment to {string}') do |name, fund_name|
  afk_as(@admin)
  visit(new_capital_commitment_path('capital_commitment[fund_id]': Fund.find_by!(name: fund_name).id))
  select(name, from: "capital_commitment_investor_id")
  @afk_kyc_select = "capital_commitment_investor_kyc_id"
end

When('the admin chooses {string} on a new interest in {string}') do |name, target|
  afk_as(@admin)
  visit(new_expression_of_interest_path('expression_of_interest[investment_opportunity_id]': afk_owner(target).id))
  # select2 hides the real select; its own event is what the page listens to
  page.execute_script("$('#expression_of_interest_investor_id').val(arguments[0]).trigger({ type: 'select2:select' })", @lps[name][:investor].id.to_s)
  @afk_kyc_select = "expression_of_interest_investor_kyc_id"
end

# The blank option's text is the reloaded list's own, so this waits for the reload
Then('the KYCs to choose from are {string}') do |names|
  expect(page).to have_select(@afk_kyc_select, options: ["Select Investor KYC"] + names.split(", "))
end

When('the admin posts a commitment of {string} to {string} with their KYC on the form {string}') do |name, fund_name, form|
  browser_submit(:post, capital_commitments_path,
                 capital_commitment: { entity_id: @entity.id, fund_id: Fund.find_by!(name: fund_name).id, investor_id: @lps[name][:investor].id,
                                       investor_kyc_id: InvestorKyc.find_by!(full_name: "#{name} #{form} KYC").id, folio_id: "AFK-FORGED", fund_close: "First Close",
                                       commitment_date: Time.zone.today.iso8601, folio_currency: "USD", orig_folio_committed_amount: 100_000 })
end

# ── The ways round it ────────────────────────────────────────────────────────

Given('{string} already has a verified KYC') { |name| afk_kyc(name, verified: true) }

When('the admin posts an interest of {string} in {string} with the KYC of {string}') do |name, target, other|
  afk_as(@admin)
  browser_submit(:post, expression_of_interests_path,
                 expression_of_interest: { investment_opportunity_id: afk_owner(target).id, entity_id: @entity.id, investor_id: @lps[name][:investor].id,
                                           investor_kyc_id: InvestorKyc.find_by!(investor: @lps[other][:investor]).id, amount: 40_000 })
end

# Written straight to the row: no screen makes one any more
Given('an old interest of {string} in {string} is linked to the KYC of {string}') do |name, target, other|
  expect(ExpressionOfInterest.where(investment_opportunity: afk_owner(target))).to be_empty
  eoi = ExpressionOfInterest.create!(investment_opportunity: afk_owner(target), entity: @entity, investor: @lps[name][:investor], user: @lps[name][:user],
                                     eoi_entity: @lps[name][:investor].investor_entity, amount: 40_000)
  eoi.update_columns(investor_kyc_id: InvestorKyc.find_by!(investor: @lps[other][:investor]).id)
end

Given('{string} is a pending buyer in {string} with a KYC that is not verified') do |name, target|
  kyc = afk_kyc(name)
  Interest.create!(secondary_sale: afk_owner(target), entity: @entity, investor: kyc.investor, interest_entity: kyc.investor.investor_entity, user: @lps[name][:user],
                   investor_kyc: kyc, buyer_entity_name: name, quantity: 100, price: 200)
end

When('the admin allocates {int} shares to {string} in {string} and marks it verified') do |quantity, name, target|
  afk_as(@admin)
  browser_submit(:patch, allocate_interest_path(afk_record(name, target)), interest: { allocation_quantity: quantity, verified: "1" })
end

Then('{string} is not verified as a buyer in {string}') do |name, target|
  expect(page).to have_content("Waiting for KYC")
  expect(afk_record(name, target).verified).to be_falsey
end

# The rule the import's save! runs into
Then('an imported allocation for {string} in {string} is refused, waiting for KYC') do |name, target|
  allocation = Allocation.new(entity: @entity, secondary_sale: afk_owner(target), interest: afk_record(name, target), quantity: 50, verified: true)
  allocation.send(:buyer_kyc_verified)
  expect(allocation.errors.full_messages.to_sentence).to include("Waiting for KYC")
end
