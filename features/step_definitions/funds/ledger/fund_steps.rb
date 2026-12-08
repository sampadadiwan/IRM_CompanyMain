# Steps moved from features/step_definitions/funds/fund.rb (2026-12-08): the ones used mostly by features under
# features/funds/ledger/. Helpers they call stay in features/step_definitions/funds/fund.rb.

When('I am at the fund details page') do
  visit(fund_url(@fund))
end

Given('there is a fund {string} for the entity') do |arg|
  @fund = FactoryBot.build(:fund, entity_id: @user.entity_id)
  key_values(@fund, arg)
  @fund.save
  puts "\n####Fund####\n"
  puts @fund.to_json
end

Given('my firm is an investor in the fund') do
  @investor = FactoryBot.create(:investor, entity: @fund.entity, investor_entity: @user.entity)
  puts "\n####Fund Investor####\n"
  puts @investor.to_json

  ar = AccessRight.create!(owner: @fund, access_type: "Fund",
                           access_to_investor_id: @investor.id, entity: @fund.entity)

  InvestorAccess.create!(entity: @investor.entity, investor: @investor,
                         first_name: @user.first_name, last_name: @user.last_name,
                         email: @user.email, granter: @user, approved: true)

  puts "\n####Granted Access####\n"
  puts ar.to_json

  @fund.reload
end

When('I visit the fund details page') do
  visit(fund_path(@fund))
end

Given('Given import file {string} for {string}') do |file, type|
  # Some types require form types to be present before import
  if ["InvestorKyc"].include?(type)
    FormType.where(entity: @entity, name: "IndividualKyc", tag: "Default").first_or_create!
    FormType.where(entity: @entity, name: "NonIndividualKyc", tag: "Default").first_or_create!
  elsif FormType::MULTIPLE_FORM_TYPES_ALLOWED.include?(type)
    FormType.where(entity: @entity, name: type, tag: "Default").first_or_create!
  end

  @import_file = file
  owner = @fund || @entity
  iu = ImportUpload.create!(entity: @entity, owner:, import_type: type, name: "Import #{type}", user_id: @user.id, import_file: File.open(File.absolute_path("./public/sample_uploads/#{file}")))
  ImportUploadJob.perform_now(iu.id)
  iu.reload
  # binding.pry if iu.failed_row_count > 0
  expect(iu.failed_row_count).to eq(0)
end
