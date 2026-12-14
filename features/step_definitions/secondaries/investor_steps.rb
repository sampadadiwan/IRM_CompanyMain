# Steps moved from features/step_definitions/shared/investor.rb (2026-12-08): the ones used mostly by features under
# features/secondaries/. Helpers they call stay in features/step_definitions/shared/investor.rb.

Given('there is an existing investor entity {string} with employee {string}') do |arg1, arg2|
  steps %(
      Given there is an existing investor "#{arg1}"
    )

  @employee_investor = FactoryBot.create(:user, entity: @investor_entity)
  key_values(@employee_investor, arg2)
  @employee_investor.save
  puts "\n####Employee Investor####\n"
  puts @employee_investor.to_json

  @investor_entity.reload
end

Given('the existing investor user has role {string}') do |role|
  @employee_investor.add_role(role)
end

Given('Given I upload an investor access file for employees') do
  visit(investor_path(Investor.first))
  find("#stakeholder_users_tab").click
  find("#upload_stakeholder_users").click

  fill_in('import_upload_name', with: "Test Investor Access Upload")
  attach_file('files[]', File.absolute_path('./public/sample_uploads/investor_access.xlsx'), make_visible: true)
  wait_for_upload('./public/sample_uploads/investor_access.xlsx') # JS direct-upload to /upload; returns once it lands (was sleep 8)
  click_on("Save")
  expect(page).to have_content("Import Upload:", wait: 15)
  ImportUploadJob.perform_now(ImportUpload.last.id)
end

Given('Given I upload an investors file for the company') do
  @import_file = "investors.xlsx"
  visit(investors_path)
  click_on("Actions")
  click_on("Upload")
  # sleep(1)
  fill_in('import_upload_name', with: "Test Investor Upload")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{@import_file}"), make_visible: true)
  wait_for_upload("./public/sample_uploads/#{@import_file}") # JS direct-upload to /upload; returns once it lands (was sleep 2)
  click_on("Save")
  expect(page).to have_content("Import Upload:")
  # sleep(2)
  ImportUploadJob.perform_now(ImportUpload.last.id)
  # sleep(3)
end
