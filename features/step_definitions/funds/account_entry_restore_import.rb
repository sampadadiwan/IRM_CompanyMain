# Step definitions for features/funds/ledger/account_entry_restore_import.feature.
#
# Reused: the user / fund steps, "the fund has folios", "there is an enabled fund formula" and
# "there is a finished allocation run" (allocation_run_checker.rb), "there is a portfolio investment
# record for the fund" (access_rights_models_steps.rb, which leaves it in @record).
#
# features/support/env.rb leaves account_entries and allocation_runs out of DatabaseCleaner's
# truncation, so these scenarios clean up their own rows, as allocation_run_checker.rb does.

RESTORE_TEST_IDS = (9_100_000..9_100_999)

Before('@account_entry_restore_import') do
  AccountEntry.where(id: RESTORE_TEST_IDS).delete_all
end

After('@account_entry_restore_import') do
  fund_ids = [@fund&.id, @other_fund&.id].compact
  AccountEntry.where(fund_id: fund_ids).delete_all
  AccountEntry.where(id: RESTORE_TEST_IDS).delete_all
  AllocationRun.where(fund_id: fund_ids).delete_all
  FileUtils.rm_f(@restore_sheet_path) if @restore_sheet_path
end

# Turns a {placeholder} in the scenario into the id of the record it names
def restore_sheet_value(value)
  case value
  when /\A\{formula:(.+)\}\z/ then FundFormula.find_by!(name: Regexp.last_match(1)).id.to_s
  when "{run}" then @allocation_run.id.to_s
  when "{other run}" then @other_allocation_run.id.to_s
  when /\A\{investor:(.+)\}\z/ then arc_commitment!(Regexp.last_match(1)).investor_id.to_s
  when "{portfolio investment}"
    raise "Expected a PortfolioInvestment in @record, got #{@record.class}" unless @record.is_a?(PortfolioInvestment)

    @record.id.to_s
  else value
  end
end

def restore_sheet_text(text)
  text.gsub(/\{[^}]+\}/) { |placeholder| restore_sheet_value(placeholder) }
end

Given('the fund already has an account entry with id {string}') do |id|
  AccountEntry.create!(id: id.to_i, entity_id: @fund.entity_id, fund_id: @fund.id, entry_type: "Fee",
                       name: "Existing", reporting_date: Date.new(2024, 3, 31), amount_cents: 100)
end

Given('there is another fund {string} with a formula {string} and a finished allocation run') do |fund_name, formula_name|
  @other_fund = FactoryBot.create(:fund, entity_id: @fund.entity_id, name: fund_name, currency: @fund.currency)
  FundFormula.create!(entity_id: @other_fund.entity_id, fund: @other_fund, name: formula_name, entry_type: "Expense",
                      enabled: true, rule_type: "GenerateAccountEntry", formula: "0")
  @other_allocation_run = WithValidationRules.skip do
    AllocationRun.create!(entity_id: @other_fund.entity_id, fund: @other_fund, user: @user, status: "Success",
                          run_allocations: true, start_date: Date.new(2024, 1, 1), end_date: Date.new(2024, 3, 31))
  end
end

# Builds the sheet the way the restore download writes it: every value as text except the reporting date.
# The Fund column and any other required column the table leaves out are added (blank, Fund = the fund).
When('I import this account entries restore sheet') do |table|
  @restore_rows = table.hashes
  headers = ImportAccountEntry::STANDARD_HEADERS | table.headers
  @restore_sheet_path = Rails.root.join("tmp", "restore_sheet_#{SecureRandom.hex(4)}.xlsx").to_s

  package = Axlsx::Package.new
  package.workbook.add_worksheet(name: "AccountEntries") do |sheet|
    sheet.add_row(headers)
    @restore_rows.each do |row|
      values = headers.map do |h|
        if h == "Fund" then @fund.name
        elsif h == "Reporting Date" then Date.parse(row[h])
        else restore_sheet_value(row[h].to_s).presence
        end
      end
      sheet.add_row(values, types: headers.map { |h| h == "Reporting Date" ? :date : :string })
    end
  end
  package.serialize(@restore_sheet_path)

  @import_upload = ImportUpload.create!(entity: @entity, owner: @fund, import_type: "AccountEntry", name: "Restore",
                                        user_id: @user.id, import_file: File.open(@restore_sheet_path))
  ImportUploadJob.perform_now(@import_upload.id)
  @import_upload.reload
end

Then('the import should have {string} rows processed and {string} failed') do |processed, failed|
  expect([@import_upload.processed_row_count, @import_upload.failed_row_count])
    .to eq([processed.to_i, failed.to_i]), "row errors: #{@import_upload.row_errors.inspect}"
end

Then('the restored account entries should match the sheet exactly') do
  @restore_rows.select { |r| r["Id"].present? }.each do |r|
    ae = AccountEntry.find(r["Id"].to_i)
    puts "Checking restored entry #{ae.id} #{ae.name}"

    expect(ae.fund_id).to eq(@fund.id)
    expect(ae.folio_id).to eq(r["Folio No"].presence)
    expect(ae.capital_commitment&.folio_id).to eq(r["Folio No"].presence)
    expect(ae.reporting_date).to eq(Date.parse(r["Reporting Date"]))
    expect([ae.entry_type, ae.name]).to eq([r["Entry Type"], r["Name"]])
    # Exact to the last decimal - the amounts travel as text, never as floats
    expect(ae.amount_cents).to eq(BigDecimal(r["Amount (Fund Currency)"]) * 100)
    expect(ae.folio_amount_cents).to eq(BigDecimal(r["Amount (Folio Currency)"]) * 100) if r["Folio No"].present?
    expect(ae.tracking_amount_cents).to eq(BigDecimal(r["Tracking Amount"]) * 100)
    expect(ae.cumulative).to eq(r["Cumulative"] == "true")
    expect(ae.rule_for).to eq(r["Rule For"])
    expect(ae.notes).to eq(r["Notes"].presence)
    expect(ae.parent_type).to eq(r["Parent Type"].presence)
    expect(ae.parent_id).to eq(r["Parent Id"].present? ? restore_sheet_value(r["Parent Id"]).to_i : nil)
    expect(ae.ref_id).to eq(r["Ref Id"].to_i)
    expect(ae.fund_formula_id).to eq(restore_sheet_value(r["Fund Formula Id"]).to_i)
    expect(ae.allocation_run_id).to eq(@allocation_run.id)
    expect(ae.generated).to be(true)
    expect(ae.explanation.presence).to eq(r["Explanation"].present? ? JSON.parse(r["Explanation"]) : nil)
    expect(ae.json_fields["expense_head"]).to eq(r["Expense Head"].presence)
    expect(ae.import_upload_id).to eq(@import_upload.id)
  end
end

Then('the account entry {string} should have a new id and no formula, run, explanation or tracking amount') do |name|
  ae = @fund.account_entries.find_by!(name:)
  # A database-assigned id, not one from the sheet (it may still follow the highest id the sheet inserted)
  expect((@restore_rows || []).map { |r| r["Id"].to_i }).not_to include(ae.id)
  expect([ae.fund_formula_id, ae.allocation_run_id, ae.explanation.presence]).to eq([nil, nil, nil])
  expect(ae.generated).to be(false)
  expect(ae.tracking_amount_cents).to eq(0)
  expect(ae.import_upload_id).to eq(@import_upload.id)
end

RESTORE_COLUMN_FIELD_NAMES = %w[id fund_formula_id allocation_run_id explanation tracking_amount].freeze

def account_entry_custom_field_names
  FormType.where(entity_id: @entity.id, name: "AccountEntry").flat_map { |ft| ft.form_custom_fields.pluck(:name) }
end

Then('account entries should have the custom field {string} and none for the restore columns') do |field|
  names = account_entry_custom_field_names
  expect(names).to include(field)
  expect(names & RESTORE_COLUMN_FIELD_NAMES).to be_empty
end

Then('account entries should have no custom fields for the restore columns') do
  expect(account_entry_custom_field_names & RESTORE_COLUMN_FIELD_NAMES).to be_empty
end

Then('the import row errors should be') do |table|
  expected = table.hashes.map { |h| [h["row"].to_i, restore_sheet_text(h["message"])] }
  actual = (@import_upload.row_errors || []).map { |e| [e["row"].to_i, e["message"]] }
  expect(actual).to eq(expected)
end

Then('there should be no account entries with ids {string}') do |ids|
  expect(AccountEntry.where(id: ids.split(",").map(&:to_i)).count).to eq(0)
end

Then('the account entry with id {string} should have formula {string} and the allocation run') do |id, formula_name|
  ae = AccountEntry.find(id.to_i)
  expect(ae.fund_formula).to eq(FundFormula.find_by!(name: formula_name))
  expect(ae.allocation_run_id).to eq(@allocation_run.id)
end

When('I open the upload page for {string} imports into the fund') do |import_type|
  visit(new_import_upload_path('import_upload[entity_id]': @fund.entity_id, 'import_upload[owner_id]': @fund.id,
                               'import_upload[owner_type]': "Fund", 'import_upload[import_type]': import_type))
  expect(page).to have_content("Upload : #{import_type}")
end

Then('I should see that the upload has no preview') do
  expect(page).to have_css("[data-testid=xlsx-preview-off]", text: "No preview for this upload type")
  expect(page).to have_no_css("#xlsx-preview")
end

Then('I should see the upload preview') do
  expect(page).to have_css("#xlsx-preview", visible: :all)
  expect(page).to have_no_css("[data-testid=xlsx-preview-off]")
end
