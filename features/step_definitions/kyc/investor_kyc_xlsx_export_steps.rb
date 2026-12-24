# Covers the investor_kycs/index.xlsx.axlsx export: custom fields must be cast to the
# right Excel cell type per field_type (DateField -> date, NumberField/Money -> numeric,
# MultiSelect -> joined text) instead of every value exporting as plain text.
#
# No Capybara/browser involved - the download is fetched via a plain HTTP session so the
# raw xlsx bytes can be read back with Roo and the cell types/values asserted directly.

require "tempfile"

Given('there is an IndividualKyc for the investor with custom field values {string}') do |args|
  form_type = @entity.form_types.find_by!(name: "IndividualKyc", tag: "Default")

  @investor_kyc = FactoryBot.build(:investor_kyc, entity: @entity, investor: @investor, kyc_type: "individual", form_type: form_type)

  args.split("|").each do |pair|
    label, value = pair.split(":", 2)
    fcf = form_type.form_custom_fields.find_by!(name: FormCustomField.to_name(label))
    @investor_kyc.properties[fcf.name] = fcf.field_type == "MultiSelect" ? value.split(",").map(&:strip) : value
  end

  @investor_kyc.save!
  puts "\n########### KYC for xlsx export test ############"
  puts @investor_kyc.to_json
end

When('I download the {string} xlsx export') do |form_type_name|
  form_type = @entity.form_types.find_by!(name: form_type_name, tag: "Default")

  @xlsx_session = ActionDispatch::Integration::Session.new(Rails.application)
  @xlsx_session.post "/users/sign_in", params: { user: { email: @user.email, password: "password" } }

  @xlsx_session.get "/investor_kycs.xlsx", params: { form_type_name: form_type_name, form_type_id: form_type.id }
  expect(@xlsx_session.response.status).to eq(200)

  tempfile = Tempfile.new(["investor_kycs_export", ".xlsx"], binmode: true)
  tempfile.write(@xlsx_session.response.body)
  tempfile.rewind

  @export_sheet = Roo::Spreadsheet.open(tempfile.path)
end

Then('the exported xlsx custom field {string} should be a date cell with value {string}') do |header, expected|
  value = exported_custom_field_value(header)
  expect(value).to be_a(Date) # DateTime < Date, so this also covers a time-of-day component if Roo returns one
  expect(value.to_date).to eq(Date.parse(expected))
end

Then('the exported xlsx custom field {string} should be a numeric cell with value {string}') do |header, expected|
  value = exported_custom_field_value(header)
  expect(value).to be_a(Numeric)
  expect(value.to_f).to eq(expected.to_f)
end

Then('the exported xlsx custom field {string} should be the text {string}') do |header, expected|
  value = exported_custom_field_value(header)
  expect(value.to_s).to eq(expected)
end

def exported_custom_field_column(header)
  headers = @export_sheet.row(1)
  col = headers.index(header)
  raise "Column '#{header}' not found among exported headers: #{headers.inspect}" unless col

  col
end

def exported_custom_field_value(header)
  @export_sheet.row(2)[exported_custom_field_column(header)]
end

# One AmlReport (re-runs re-use it, as GenerateAmlReportJob does) with a PDF Document per run, each
# stamped with the given created_at; the deleted one is newer, to prove soft-deleted PDFs are ignored.
Given('the KYC has AML report PDFs generated at {string} and a deleted one at {string}') do |times, deleted_time|
  aml_report = AmlReport.create!(entity: @entity, investor: @investor, investor_kyc: @investor_kyc, match_status: "No Match")
  add_pdf = lambda do |at|
    Document.create!(entity: @entity, user: @user, owner: aml_report, owner_tag: "AML", orignal: true, name: "AML Report - #{@investor_kyc.full_name} #{at}",
                     file: File.new("public/img/whatsappQR.png", "r"), folder: aml_report.document_folder, created_at: Time.zone.parse(at))
  end
  times.split(",").each { |at| add_pdf.call(at.strip) }
  add_pdf.call(deleted_time).destroy
end

Then('the exported xlsx column {string} should be the time {string}') do |header, expected|
  value = exported_custom_field_value(header)
  # Excel cells carry no zone: the export writes the app-zone wall-clock time
  expect(value.strftime("%Y-%m-%d %H:%M")).to eq(Time.zone.parse(expected).strftime("%Y-%m-%d %H:%M"))
end

Then('the exported xlsx should not have a {string} column') do |header|
  expect(@export_sheet.row(1)).not_to include(header)
end

Given('the entity has the registries {string} turned on') do |registries|
  { enable_ckyc: registries.include?("CKYC"), enable_kra: registries.include?("KRA") }.each do |flag, on|
    on ? @entity.permissions.set(flag) : @entity.permissions.unset(flag)
  end
  @entity.save!(validate: false)
end

Given('there is an {word} for the investor with PAN {string}') do |form_type_name, pan|
  form_type = @entity.form_types.find_by!(name: form_type_name, tag: "Default")
  kyc_type = form_type_name == "IndividualKyc" ? "individual" : "non_individual"
  @investor_kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor, kyc_type:, form_type:, PAN: pan)
end

def registry_lookup_for(kyc, source, pan, updated)
  kyc.kyc_datas.create!(entity: @entity, source:, PAN: pan, birth_date: Date.new(1985, 8, 16), phone: "9820012345", status: "Success",
                        registry_updated_on: updated.presence && Date.parse(updated))
end

Given('the KYC with PAN {string} has a {word} lookup last updated on {string}') do |pan, source, updated|
  registry_lookup_for(InvestorKyc.find_by!(entity: @entity, PAN: pan), source, pan, updated)
end

Given('the KYC with PAN {string} has a {word} lookup for PAN {string} last updated on {string}') do |pan, source, lookup_pan, updated|
  registry_lookup_for(InvestorKyc.find_by!(entity: @entity, PAN: pan), source, lookup_pan, updated)
end

def exported_cell_for_pan(header, pan)
  pan_col = exported_custom_field_column("PAN")
  row = (2..@export_sheet.last_row).find { |r| @export_sheet.cell(r, pan_col + 1) == pan }
  raise "No exported row for PAN #{pan}" unless row

  [row, exported_custom_field_column(header) + 1]
end

Then('the exported xlsx ends with the columns {string}') do |columns|
  expected = columns.split(",").map(&:strip)
  expect(@export_sheet.row(1).last(expected.size)).to eq(expected)
end

Then('the exported xlsx column {string} for PAN {string} should be the date {string}') do |header, pan, expected|
  row, col = exported_cell_for_pan(header, pan)
  expect(@export_sheet.cell(row, col)).to eq(Date.strptime(expected, "%d-%b-%Y"))
  expect(@export_sheet.excelx_format(row, col)).to eq("dd-mmm-yyyy")
end

Then('the exported xlsx column {string} for PAN {string} should be empty') do |header, pan|
  row, col = exported_cell_for_pan(header, pan)
  expect(@export_sheet.cell(row, col)).to be_nil
end

Then('the exported xlsx column {string} comes right after {string}') do |header, previous|
  expect(exported_custom_field_column(header)).to eq(exported_custom_field_column(previous) + 1)
end

def kyc_data_queries_in_export
  count = 0
  counter = lambda do |*, payload|
    count += 1 if payload[:sql].match?(/\bkyc_data\b/) && !payload[:cached] && payload[:name] != "SCHEMA"
  end
  ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { step 'I download the "IndividualKyc" xlsx export' }
  count
end

def add_kycs_with_registry_lookups(range)
  sources = %w[ckyc kra]
  range.each do |i|
    pan = format("ABCDE%04dF", i)
    step %(there is an IndividualKyc for the investor with PAN "#{pan}")
    sources.each { |source| registry_lookup_for(@investor_kyc, source, pan, "2025-11-01") }
  end
end

Then('the KYC xlsx export reads the lookups in the same number of queries for 2 and 20 KYCs') do
  add_kycs_with_registry_lookups(1..2)
  with_two = kyc_data_queries_in_export
  expect(with_two).to be_positive
  add_kycs_with_registry_lookups(3..20)
  expect(kyc_data_queries_in_export).to eq(with_two)
  expect(@export_sheet.last_row).to eq(21)
end
