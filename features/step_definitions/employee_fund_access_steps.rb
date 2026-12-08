# Steps for features/funds/employee_fund_access.feature - the user page's "Fund Access" screen
# (Users::FundAccessesController), which grants one employee access to many funds at once.

def efa_employee(first_name)
  User.find_by!(first_name:)
end

def efa_fund_access(user, fund_name)
  fund = Fund.find_by!(name: fund_name)
  AccessRight.find_by(owner: fund, user_id: user.id)
end

Given('my firm has the employee {string} with read access to the fund {string}') do |first_name, fund_name|
  employee = FactoryBot.create(:user, entity: @user.entity, first_name:)
  fund = Fund.find_by!(name: fund_name, entity_id: @user.entity_id)
  AccessRight.create!(owner: fund, entity_id: fund.entity_id, user_id: employee.id, permissions: ["read"])
end

Given('my firm has the company admin {string}') do |first_name|
  admin = FactoryBot.create(:user, entity: @user.entity, first_name:)
  admin.add_role(:company_admin)
end

Given('there is a fund {string} in another company') do |name|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund", enable_funds: true)
  FactoryBot.create(:fund, entity_id: other.id, name:)
end

Given('there is an employee {string} in another company') do |first_name|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund", enable_funds: true)
  FactoryBot.create(:user, entity: other, first_name:)
end

When('I open the Fund Access screen for the employee {string}') do |first_name|
  visit(edit_user_fund_access_path(User.find_by!(first_name:)))
end

Then('the fund {string} is shown as already granted and locked') do |fund_name|
  fund = Fund.find_by!(name: fund_name)
  within("#fund_access_row_#{fund.id}") do
    expect(page).to have_content("Has access")
    expect(page).to have_css("input[type=checkbox][disabled][checked]")
    expect(page).to have_link("Manage on fund")
  end
end

When('I tick the funds {string} on the Fund Access screen') do |names|
  names.split(",").map(&:strip).each do |name|
    check("fund_access_fund_#{Fund.find_by!(name:).id}")
  end
  expect(page).to have_css("#fund_access_count", text: names.split(",").size.to_s)
  expect(page).to have_css("#fund_access_summary", text: "#{names.split(',').size} funds will be added")
end

When('I tick the fund access permission {string}') do |label|
  perm = label == "Delete" ? "destroy" : label.downcase
  check("fund_access_permission_#{perm}")
end

When('I click {string} on the Fund Access screen') do |label|
  find("#fund_access_submit", text: label).click
end

Then('the grant popup lists the funds {string}') do |names|
  within("#fundAccessModal") do
    expect(page).to have_content("Immediate Actions")
    expect(page).to have_content("Access to #{names.split(',').size} funds")
    names.split(",").map(&:strip).each { |name| expect(page).to have_css("#fund_access_modal_funds li", text: name) }
    expect(page).to have_content("Read, Update on each fund")
    expect(page).to have_content("No email is sent")
    expect(page).to have_content("already has are not changed")
  end
end

When('I confirm the grant in the fund access popup') do
  find("#fund_access_confirm").click
end

Then('I should see the notice {string}') do |text|
  expect(page).to have_content(text)
end

Then('the employee {string} has fund access to {string} with {string}') do |first_name, names, perms|
  employee = efa_employee(first_name)
  names.split(",").map(&:strip).each do |name|
    access_right = efa_fund_access(employee, name)
    expect(access_right).to be_present
    expect(access_right.permissions.to_a.map(&:to_s).sort).to eq(perms.split(",").map(&:strip).sort)
    expect(access_right.granted_by_id).to eq(@user.id)
  end
end

Then('the employee {string} still has only {string} on the fund {string}') do |first_name, perms, fund_name|
  access_right = efa_fund_access(efa_employee(first_name), fund_name)
  expect(access_right.permissions.to_a.map(&:to_s).sort).to eq(perms.split(",").map(&:strip).sort)
end

Then('I should see the Fund Access note that company admins already see every fund') do
  expect(page).to have_css("#fund_access_company_admin", text: "already see every fund")
  expect(page).to have_no_css("#fund_access_form")
end

# Posts straight to the endpoint through a signed-in session, as a hand-crafted request would: the
# screen never offers another company's fund, so the controller itself has to refuse it.
When('I submit Fund Access for the employee {string} with the funds {string}') do |first_name, names|
  employee = efa_employee(first_name)
  fund_ids = names.split(",").map { |name| Fund.find_by!(name: name.strip).id }
  session = ActionDispatch::Integration::Session.new(Rails.application)
  session.post "/users/sign_in", params: { user: { email: @user.email, password: "password" } }
  session.follow_redirect!
  session.patch user_fund_access_path(employee), params: { fund_ids: }
  expect(session.response).to be_redirect
  @efa_alert = session.flash[:alert]
end

Then('Fund Access answers with the alert {string}') do |text|
  expect(@efa_alert).to include(text)
end

Then('the employee {string} has no fund access to {string}') do |first_name, fund_name|
  expect(efa_fund_access(efa_employee(first_name), fund_name)).to be_nil
end

Then('I should not be on the Fund Access screen') do
  expect(page).to have_no_css("#fund_access_form")
  expect(page).to have_no_current_path(/fund_access/)
end

# --- Fund advisors: advisors linked to this company (Company menu -> Advisors) ---------------------

def efa_advisor_grant(first_name)
  InvestorAdvisor.find_by!(user_id: User.find_by!(first_name:).id, entity_id: @user.entity_id)
end

Given('my firm has the fund advisor {string} with the allowed roles {string}') do |first_name, roles|
  advisor_firm = FactoryBot.create(:entity, entity_type: "Investor Advisor")
  advisor = FactoryBot.create(:user, entity: advisor_firm, first_name:)
  advisor.add_role(:investor_advisor)
  InvestorAdvisor.create!(entity_id: @user.entity_id, email: advisor.email, allowed_roles: roles.split(",").map(&:strip),
                          permissions: @user.entity.permissions, created_by: @user)
end

When('I open the advisor page for {string}') do |first_name|
  visit(investor_advisor_path(efa_advisor_grant(first_name)))
end

Then('I should see the Fund Access button') do
  expect(page).to have_css("#investor_advisor_fund_access_link", text: "Fund Access")
end

Then('I should not see the Fund Access button') do
  expect(page).to have_no_css("#investor_advisor_fund_access_link")
end

When('I open the Fund Access screen for the advisor {string}') do |first_name|
  visit(edit_investor_advisor_fund_access_path(efa_advisor_grant(first_name)))
end

Then('I should see the Fund Access screen for an advisor') do
  expect(page).to have_css("#fund_access_form")
  expect(page).to have_content("Advisor")
  expect(page).to have_css("#fund_access_table")
end

Then('the advisor {string} has fund access to {string} in my firm') do |first_name, names|
  grant = efa_advisor_grant(first_name)
  names.split(",").map(&:strip).each do |name|
    access_right = AccessRight.find_by(owner: Fund.find_by!(name:), user_id: grant.user_id)
    expect(access_right).to be_present
    # Recorded in the fund company, like an employee's - not as an investor-side advisor grant
    expect(access_right.entity_id).to eq(@user.entity_id)
    expect(access_right.metadata).to be_nil
    expect(access_right.permissions.to_a.map(&:to_s).sort).to eq(%w[read update])
  end
end

# --- List views -----------------------------------------------------------------------------------

When('I go to the users list') do
  visit(users_path)
end

When('I click Fund Access for {string} on the users list') do |first_name|
  find("#user_fund_access_link_#{User.find_by!(first_name:).id}").click
  expect(page).to have_css("#fund_access_form")
end

When('I go to the advisors list') do
  visit(investor_advisors_path)
end

When('I click Fund Access for {string} on the advisors list') do |first_name|
  find("#investor_advisor_fund_access_link_#{efa_advisor_grant(first_name).id}").click
  expect(page).to have_css("#fund_access_form")
end

Then('{string} has no Fund Access button on the advisors list') do |first_name|
  grant = efa_advisor_grant(first_name)
  expect(page).to have_css("#investor_advisor_#{grant.id}")
  expect(page).to have_no_css("#investor_advisor_fund_access_link_#{grant.id}")
end
