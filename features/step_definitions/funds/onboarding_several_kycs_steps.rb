# Steps for features/funds/commitments/onboarding_several_kycs.feature (InvestorOnboarding#reused_stakeholder)

Then('{string} should be one stakeholder with {int} KYCs and the folios {string}, each on its own KYC') do |name, kycs, folios|
  investors = @entity.investors.where(investor_name: name).to_a
  expect(investors.size).to eq(1)
  commitments = CapitalCommitment.where(investor_id: investors.first.id)
  kyc_ids = InvestorKyc.where(investor_id: investors.first.id).pluck(:id)
  expect(kyc_ids.size).to eq(kycs)
  expect(commitments.map(&:folio_id)).to match_array(folios.split(", "))
  # Two folios on one KYC would mean the second row did not get its own
  linked = commitments.map(&:investor_kyc_id)
  expect(linked.uniq.size).to eq(linked.size)
  expect(linked - kyc_ids).to eq([])
end

Then('the stakeholder {string} should still have the tags {string}') do |name, tags|
  expect(onboarded_investor(name).tag_list.to_s).to eq(tags)
end

Then('the stakeholder {string} should have exactly the users {string}') do |name, emails|
  accesses = onboarded_investor(name).investor_accesses
  expect(accesses.map(&:email)).to match_array(emails.split(", "))
  expect(accesses.map(&:approved).uniq).to eq([true])
end

# The results file the uploader downloads. Row numbers are the sheet's own (the heading is row 1).
Then('the onboarding results should mark only rows {string} with the warning {string}') do |rows, warning|
  sheet = @import_upload.import_results.download { |file| Roo::Spreadsheet.open(file.path, extension: :xlsx).sheet(0).to_a }
  marked = sheet.each_index.select { |i| sheet[i].include?("Success with warnings") }
  expect(marked.map { |i| i + 1 }).to eq(rows.split(", ").map(&:to_i))
  marked.each { |i| expect(sheet[i].join(" | ")).to include(warning) }
end

# A skipped row counts as processed (ImportUtil#skip_row), so the results file is where the two are told apart
When('the queued onboarding import runs with {int} handled, of which {int} skipped, and {int} failed') do |handled, skipped, failed|
  step "the queued onboarding import runs with #{handled} imported and #{failed} failed"
  sheet = @import_upload.import_results.download { |file| Roo::Spreadsheet.open(file.path, extension: :xlsx).sheet(0).to_a }
  expect(sheet.count { |row| row.include?("Skipped") }).to eq(skipped)
end

Then('onboarding import row {int} should be skipped with {string}') do |number, reason|
  sheet = @import_upload.import_results.download { |file| Roo::Spreadsheet.open(file.path, extension: :xlsx).sheet(0).to_a }
  expect(sheet[number - 1].compact.last(2)).to eq(["Skipped", reason])
end

Then('the upload page should say {string}') do |message|
  visit(import_upload_path(@import_upload))
  expect(page).to have_text(message)
end

Then('the onboarding sample sheet should have Email right after Last Name and a comment on every heading') do
  book = Roo::Excelx.new(InvestorOnboardingSampleSheet::PATH.to_s)
  sheet = book.sheet(0)
  headers = sheet.row(1)
  expect(headers[headers.index("Last Name") + 1]).to eq("Email")
  helps = InvestorOnboardingSampleSheet.columns.map(&:help)
  expect((1..headers.size).map { |column| sheet.comment(1, column).to_s.strip }).to eq(helps)
  # The same help for viewers without comments; not the first sheet, which is the one imported
  expect(book.sheet("Column guide").to_a.drop(1).map(&:last)).to eq(helps)
end
