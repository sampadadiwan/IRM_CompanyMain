# Employee import (features/core/employee_import.feature). The sheet, browser upload and row error steps are the
# onboarding import's (investor_onboarding_import_steps.rb).

Given('another firm already has the user {string}') do |email|
  @other_firm = FactoryBot.create(:entity, entity_type: "Company")
  FactoryBot.create(:user, entity: @other_firm, email:)
end

When('I open the employee upload from the users page') do
  visit(users_path)
  find_by_id("upload_employees_btn").click
  expect(page).to have_text("Upload : Employee")
  expect(page).to have_link("Sample upload format", href: "/sample_uploads/employees.xlsx")
end

When('my company admin role is removed') do
  @user.remove_role(:company_admin)
end

Then('the users page lists {string} but not {string}') do |listed, unlisted|
  # The upload's own page must open too: this type has no records to list
  visit(import_upload_path(@import_upload))
  expect(page).to have_text("Import Upload:")
  visit(users_path)
  listed.split(", ").each { |name| expect(page).to have_link(name) }
  unlisted.split(", ").each { |name| expect(page).to have_no_link(name, exact: true) }
end

Then('the employee {string} has the roles {string} and my modules') do |email, roles|
  employee = User.find_by!(email:)
  expect(employee.entity_id).to eq(@user.entity_id)
  expect(employee.roles.map(&:name).sort).to eq(roles.split(", "))
  # enable_kanban follows enable_deals on every save (User#update_kanban_permissions)
  expect(employee.permissions.to_a - [:enable_kanban]).to match_array(@user.reload.permissions.to_a - [:enable_kanban])
  expect(employee.extended_permissions.to_a).to eq([])
end

Then('the employee {string} has the details {string}') do |email, details|
  employee = User.find_by!(email:)
  details.split(";").map { |pair| pair.split("=") }.each { |field, value| expect(employee.public_send(field).to_s).to eq(value) }
end

Then('{string} still belongs to the other firm') do |email|
  expect(User.find_by!(email:).entity_id).to eq(@other_firm.id)
end

Then('the users page has no employee upload') do
  visit(users_path)
  expect(page).to have_css("#users_header")
  expect(page).to have_no_css("#upload_employees_btn")
end

Then('opening the employee upload directly is refused') do
  visit(new_import_upload_path("import_upload[import_type]": "Employee"))
  expect(page).to have_content("Access Denied")
end
