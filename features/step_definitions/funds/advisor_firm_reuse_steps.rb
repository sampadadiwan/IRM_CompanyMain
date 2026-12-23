# Steps for features/funds/commitments/advisor_firm_reuse.feature (CreateInvestorAdvisorEntity)

# An advisor in a firm of their own, on a stakeholder of `company` - which is what makes the firm one that
# company works with (InvestorAdvisor.advisor_firms_for). Always a new firm, so a repeated name is a duplicate.
def create_company_advisor(company, email, firm)
  firm_entity = FactoryBot.create(:entity, name: firm, entity_type: "Investor Advisor")
  user = FactoryBot.create(:user, email:, entity: firm_entity)
  slug = email.parameterize
  investor = Investor.create!(entity: company, investor_name: "LP of #{slug}", primary_email: "lp-#{slug}@example.com", category: "Prospective")
  InvestorAccess.create!(investor:, entity_id: company.id, email:, first_name: user.first_name, last_name: user.last_name, approved: true)
  # The setup is only worth testing against if the company really counts the firm as its own
  expect(InvestorAdvisor.advisor_firms_for(company).pluck(:id)).to include(firm_entity.id)
end

Given('the company {string} works with the advisor {string} of a firm {string}') do |company, email, firm|
  other = Entity.find_by(name: company) || FactoryBot.create(:entity, name: company, entity_type: "Investment Fund")
  create_company_advisor(other, email, firm)
end

Given('my own company works with the advisor {string} of a firm {string}') do |email, firm|
  create_company_advisor(@entity, email, firm)
end

When('I add the new advisor {string} of the firm {string}') do |email, firm|
  fill_in('investor_advisor_email', with: email)
  fill_in('investor_advisor_advisor_entity_name', with: firm)
  fill_in('investor_advisor_first_name', with: "New")
  fill_in('investor_advisor_last_name', with: "Advisor")
  click_on("Save")
end

When('I upload the investor advisor sheet from the fund page') do
  visit(fund_path(@fund))
  click_on("Import")
  click_on("Import Investor Advisors")
  fill_in('import_upload_name', with: "Advisor upload")
  attach_file('files[]', @onboarding_sheet_path, make_visible: true)
  wait_for_upload(@onboarding_sheet_path)
  click_on("Save")
  expect(page).to have_content("Import Upload:")
end

# By id, not name: two firms of the same name is exactly what must not happen
Then('the advisors {string} and {string} should be in the same firm {string}') do |email, other_email, firm|
  mine, other = [email, other_email].map { |e| User.find_by!(email: e).entity }
  expect([mine.name, mine.entity_type]).to eq([firm, "Investor Advisor"])
  expect(mine.id).to eq(other.id)
end

Then('there should be {int} advisor firm(s) named {string}') do |count, firm|
  expect(Entity.where(name: firm, entity_type: "Investor Advisor").count).to eq(count)
end
