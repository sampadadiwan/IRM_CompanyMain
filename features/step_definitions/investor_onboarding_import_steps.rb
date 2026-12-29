# Steps for features/funds/commitments/investor_onboarding_import.feature (ImportInvestorOnboarding).
# The sheet is built with the importer's own header list (InvestorOnboarding.columns), then run
# through the real service, so a column renamed in InvestorOnboardingColumns fails here.

Given('an onboarding import sheet with the rows') do |table|
  # Headers as given in the table (so an unknown column can be tested); cells as text
  @onboarding_sheet_path = File.join(Dir.tmpdir, "onboarding_import_#{SecureRandom.hex(4)}.xlsx")
  package = Axlsx::Package.new
  package.workbook.add_worksheet(name: "Onboarding") do |sheet|
    sheet.add_row(table.headers)
    table.hashes.each { |row| sheet.add_row(table.headers.map { |h| row[h].presence }) }
  end
  package.serialize(@onboarding_sheet_path)
end

# The import runs in the locale of the request that queued it, so the step sets the thread's locale
Given('the app locale is {string}') do |locale|
  @previous_locale = I18n.locale
  I18n.locale = locale.to_sym
end

After do
  I18n.locale = @previous_locale if @previous_locale
end

Then('the commitment of {string} should be dated {string}') do |name, date|
  investor = Investor.find_by!(entity_id: @entity.id, investor_name: name)
  expect(CapitalCommitment.find_by!(investor_id: investor.id).commitment_date.to_s).to eq(date)
end

When('the onboarding sheet is imported') do
  @import_upload = ImportUpload.create!(entity: @entity, owner: @entity, user: @user, name: "Onboarding import", import_type: "InvestorOnboarding",
                                        import_file: File.open(@onboarding_sheet_path))
  Chewy.strategy(:bypass) do
    File.open(@onboarding_sheet_path) { |file| ImportInvestorOnboardingService.call(import_file: file, import_upload: @import_upload) }
  end
  @import_upload.reload
end

When('the imported data is deleted') do
  Chewy.strategy(:bypass) { ImportUploadDeleteAllJob.perform_now(@import_upload.id, @user.id) }
end

Then('the onboarding import should have imported {int} row(s) and failed {int}') do |imported, failed|
  expect([@import_upload.processed_row_count, @import_upload.failed_row_count]).to eq([imported, failed]),
                                                                                   "status: #{@import_upload.status}, row errors: #{@import_upload.row_errors.inspect}"
end

# Row numbers are spreadsheet rows: the header is row 1
Then('onboarding import row {int} should be reported with {string}') do |row, message|
  error = @import_upload.row_errors.find { |e| e["row"] == row }
  expect(error).to be_present, "no error recorded for row #{row}: #{@import_upload.row_errors.inspect}"
  expect(error["message"]).to include(message)
end

Then('the onboarding import status should be {string}') do |status|
  expect(@import_upload.status).to eq(status)
end

Then('everything onboarded for {string} should be stamped with the upload') do |name|
  investor = Investor.find_by!(entity_id: @entity.id, investor_name: name)
  records = [investor, *investor.investor_accesses, *InvestorKyc.where(investor_id: investor.id), *CapitalCommitment.where(investor_id: investor.id)]
  expect(records.size).to be > 3
  expect(records.map(&:import_upload_id).uniq).to eq([@import_upload.id])
end

Then('the onboarding upload should have no imported records') do
  expect(@import_upload.imported_records_count).to eq(0)
end

# Drift guard: a field added to the wizard must be given a sheet column, or an excuse
Then('every onboarding form attribute should be an import column or listed as excluded') do
  covered = InvestorOnboarding.columns.map(&:attribute) + InvestorOnboarding::IMPORT_EXCLUDED.keys
  expect(InvestorOnboarding.form_attributes - covered).to eq([])
  # and the importer reads exactly the declared columns
  expect(ImportInvestorOnboarding::STANDARD_HEADERS).to eq(InvestorOnboarding.columns.map(&:header))
  # the shipped sample sheet is the one the spec generates, and leaves out only optional columns
  sample = Roo::Spreadsheet.open(InvestorOnboardingSampleSheet::PATH.to_s).sheet(0).row(1)
  expect(InvestorOnboardingSampleSheet::NOT_IN_SAMPLE).to eq(%i[import_ref_id])
  expect(sample).to eq(InvestorOnboardingSampleSheet.columns.map { |c| InvestorOnboardingSampleSheet.header_for(c) })
end

# ── Through the browser: wizard button -> upload page -> results ─────────────

When('I open the onboarding wizard and click Import from Excel') do
  visit(new_investor_onboarding_path)
  click_link("Import from Excel")
end

# The type is prefilled by the button, so the form shows no type picker; help and sample come from
# import_uploads/help/_investor_onboarding and ImportUpload::SAMPLES
Then('I see the onboarding upload page with its help and sample') do
  expect(page).to have_text("Upload : InvestorOnboarding")
  expect(page).to have_text("One row onboards one stakeholder")
  expect(page).to have_link("Sample upload format", href: "/sample_uploads/investor_onboardings.xlsx")
end

When('I upload the onboarding sheet from the browser') do
  fill_in('import_upload_name', with: "Browser onboarding")
  attach_file('files[]', @onboarding_sheet_path, make_visible: true)
  click_on("Save")
  expect(page).to have_content("Import Upload:")
end

# In test the after_create job is not queued (ImportUpload#run_import_job), so run the real one
When('the queued onboarding import runs with {int} imported and {int} failed') do |imported, failed|
  Chewy.strategy(:bypass) { ImportUploadJob.perform_now(ImportUpload.last.id) }
  @import_upload = ImportUpload.last.reload
  expect([@import_upload.processed_row_count, @import_upload.failed_row_count]).to eq([imported, failed])
end

# Delete Imported Data is only drawn with ?debug (import_uploads/show.html.erb), as for every import type
Then('the upload page shows {int} imported and {int} failed rows, listing {string}, {string} and {string} but not {string}') do |imported, failed, *names|
  *listed, unlisted = names
  visit(import_upload_path(@import_upload, debug: 1))
  expect(page).to have_button("Delete Imported Data")
  expect(page).to have_text(/Successfully Imported\s+#{imported}/)
  expect(page).to have_text(/Failed Rows\s+#{failed}/)
  # The stakeholders the upload created are in a lazy turbo-frame, which loads only once scrolled into view
  page.execute_script('window.scrollTo(0, document.body.scrollHeight);')
  listed.each { |name| expect(page).to have_text(name, wait: 15) }
  expect(page).to have_no_text(unlisted)
end

Given('the onboarding fund has commitment templates {string} and {string}') do |first, second|
  [first, second].each do |name|
    Document.create!(name:, owner_tag: "Commitment Template", owner: @fund, entity_id: @fund.entity_id, user: @user,
                     file: File.new("public/sample_uploads/Commitment Agreement Template.docx", "r"))
  end
end

Then('the KYC and the commitment of {string} should have the signatories {string}') do |name, emails|
  investor = Investor.find_by!(entity_id: @entity.id, investor_name: name)
  expect(InvestorKyc.find_by!(investor_id: investor.id).esign_emails).to eq(emails)
  expect(CapitalCommitment.find_by!(investor_id: investor.id).esign_emails).to eq(emails)
end

# The template's own name is stored, whatever case the sheet used
Then('the commitment of {string} should be set to generate only {string}') do |name, template|
  investor = Investor.find_by!(entity_id: @entity.id, investor_name: name)
  expect(CapitalCommitment.find_by!(investor_id: investor.id).commitment_template_name).to eq(template)
end

# The template selection of a fund-wide run (no template picked), without rendering anything
Then('generating commitment documents for the fund should use only {string} for {string}') do |template, name|
  investor = Investor.find_by!(entity_id: @entity.id, investor_name: name)
  commitment = CapitalCommitment.find_by!(investor_id: investor.id)
  job = CapitalCommitmentDocJob.new
  job.instance_variable_set(:@fund, commitment.fund)
  expect(Array(job.templates(commitment)).map(&:name)).to eq([template])
  # The fund itself still offers both, so the run starts
  expect(job.templates.map(&:name)).to contain_exactly("Class A Agreement", "Class B Agreement")
  # ... and the end-of-run warning names the skipped template and the folio
  expect(job.designated_template_skip_message).to eq(
    "Skipped Class A Agreement for 1 folio given a different commitment template at onboarding: #{commitment} (#{template})"
  )
end

# The shipped sample shows the newer optional columns, with a value in the full example row (row 3)
Then('the onboarding sample sheet should have the columns {string} and {string} filled in its full example') do |*headers|
  sheet = Roo::Spreadsheet.open(InvestorOnboardingSampleSheet::PATH.to_s).sheet(0)
  headers.each do |header|
    index = sheet.row(1).index(header)
    expect(index).to be_present, "#{header} is not a column of the sample sheet"
    expect(sheet.row(3)[index]).to be_present, "the sample's full example leaves #{header} blank"
  end
end

# H-FT3 — the KYC form the onboarded stakeholder's blank KYC uses
Then('the stakeholder {string} KYC should be on the form tagged {string}') do |name, tag|
  expect(onboarded_investor(name).investor_kycs.first.form_type&.tag).to eq(tag)
end

Then('the commitment of {string} should be set to generate all of {string} and {string}') do |name, first, second|
  investor = Investor.find_by!(entity_id: @entity.id, investor_name: name)
  expect(CapitalCommitment.find_by!(investor_id: investor.id).commitment_template_names).to eq([first, second])
end

Then('generating commitment documents for the fund should use {string} and {string} for {string}') do |first, second, name|
  investor = Investor.find_by!(entity_id: @entity.id, investor_name: name)
  commitment = CapitalCommitment.find_by!(investor_id: investor.id)
  job = CapitalCommitmentDocJob.new
  job.instance_variable_set(:@fund, commitment.fund)
  expect(Array(job.templates(commitment)).map(&:name)).to contain_exactly(first, second)
end
