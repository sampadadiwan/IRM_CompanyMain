# Steps for features/funds/commitments/several_advisors_import.feature
# (InvestorOnboarding#several_advisors?, InvestorOnboard#add_several_advisors)

Given('the advisor firm {string} has the company admin {string}') do |firm, email|
  firm_entity = FactoryBot.create(:entity, name: firm, entity_type: "Investor Advisor")
  FactoryBot.create(:user, email:, entity: firm_entity).add_role(:company_admin)
end

# Her own Users page and Upload button, as the firm would do it
When('{string} uploads the sheet as her firm\'s employees') do |email|
  log_in(User.find_by!(email:))
  step 'I open the employee upload from the users page'
  step 'I upload the onboarding sheet from the browser'
  step 'the queued onboarding import runs with 2 imported and 0 failed'
end

Then('{string} should be investor advisors at {string}') do |emails, firm|
  emails.split(", ").each do |email|
    advisor = User.find_by!(email:)
    expect(advisor.has_cached_role?(:investor_advisor)).to eq(true)
    # The advisor's recorded home is what InvestorAdvisor requires of anyone added as an advisor
    expect([advisor.entity.name, advisor.advisor_entity.name]).to eq([firm, firm])
  end
end

Given('{string} has a login but is not an investor advisor') do |email|
  user = FactoryBot.create(:user, email:, entity: FactoryBot.create(:entity, entity_type: "Investment Fund"))
  expect(user.has_cached_role?(:investor_advisor)).to eq(false)
end

# Passes the role check, but InvestorAdvisor refuses them: there is no firm to record as their home
Given('{string} is an investor advisor with no advisor firm') do |email|
  user = FactoryBot.create(:user, email:, entity: FactoryBot.create(:entity, entity_type: "Investment Fund"))
  user.add_role(:investor_advisor)
  expect(user.reload.advisor_entity_id).to be_nil
end

When('I count the users and advisor firms') do
  @people_before = [User.count, Entity.where(entity_type: "Investor Advisor").count]
end

# The stakeholder's own user is not asked for in the sheet, so there is no new user at all
Then('no user or advisor firm should have been created') do
  expect([User.count, Entity.where(entity_type: "Investor Advisor").count]).to eq(@people_before)
end

# Each has the grant, the fund access and the approved access to the stakeholder, stamped with the upload
Then('{string} should have exactly the investor advisors {string} with the topics {string}') do |name, emails, topics|
  investor = onboarded_investor(name)
  expected = emails.split(", ")
  grants = InvestorAdvisor.where(entity_id: investor.investor_entity_id)
  expect(grants.map(&:email)).to match_array(expected)
  expect(grants.map(&:import_upload_id).uniq).to eq([@import_upload.id])
  expect(investor.investor_accesses.approved.map(&:email)).to match_array(expected)
  expect(investor.investor_accesses.map { |access| access.tag_list.to_s }.uniq).to eq([topics])
  grants.each { |grant| expect(AccessRight.exists?(owner: @fund, user_id: grant.user_id, entity_id: investor.investor_entity_id)).to eq(true) }
end

Then('nothing should be left of the stakeholders {string}') do |names|
  expect(@entity.investors.where(investor_name: names.split(", "))).to be_empty
  # Only the two good rows left a KYC, a commitment and advisor grants behind
  good = @entity.investors.pluck(:id)
  expect(InvestorKyc.where(entity_id: @entity.id).pluck(:investor_id)).to match_array(good)
  expect(@fund.capital_commitments.pluck(:investor_id)).to match_array(good)
  expect(InvestorAdvisor.where.not(entity_id: @entity.investors.select(:investor_entity_id))).to be_empty
end

Then('the stakeholder page of {string} should list {string}') do |name, emails|
  visit(investor_path(onboarded_investor(name)))
  # The users are in a lazy frame, loaded once scrolled into view
  page.execute_script('window.scrollTo(0, document.body.scrollHeight);')
  emails.split(", ").each { |email| expect(page).to have_content(email, wait: 15) }
end
