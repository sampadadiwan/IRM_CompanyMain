# Steps for features/core/employee_fund_access.feature - the user page's "Fund Access" screen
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

Then('I should see the alert {string}') do |text|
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

# Posts straight to the endpoint, as a hand-crafted request would: the screen never offers
# another company's fund, so the controller itself has to refuse it.
When('I submit Fund Access for the employee {string} with the funds {string}') do |first_name, names|
  employee = efa_employee(first_name)
  fund_ids = names.split(",").map { |name| Fund.find_by!(name: name.strip).id }
  page.driver.submit(:patch, user_fund_access_path(employee), { fund_ids: })
end

Then('the employee {string} has no fund access to {string}') do |first_name, fund_name|
  expect(efa_fund_access(efa_employee(first_name), fund_name)).to be_nil
end

Then('I should not be on the Fund Access screen') do
  expect(page).to have_no_css("#fund_access_form")
  expect(page).to have_no_current_path(/fund_access/)
end
