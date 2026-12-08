# Auto-assigned folio IDs — features/funds/commitments/auto_folio_id.feature (FundFolioIds, CapitalCommitment#assign_folio_id)
#
# The When steps drive the real screens in the browser (fund settings form, New Commitment form, import
# upload page). Givens only seed data. The New Commitment form has client-side validations
# (form_with validate: true), which a model-level step can't see. That's how a blank Folio Id was blocked
# in the browser while every server-side scenario passed.

# ── Setup ─────────────────────────────────────────────────────────────────────────────────────

Given('the fund auto-assigns folio IDs with prefix {string}') do |prefix|
  @fund.reload
  @fund.features.set(:auto_folio_id)
  @fund.folio_id_prefix = prefix
  @fund.save!
  expect(@fund.reload.auto_folio_id?).to eq(true)
end

# The two investors the Background creates, oldest first ("first" / "last" in the scenarios)
def auto_folio_investor(which)
  investors = @user.entity.investors.order(:id).last(2)
  which == "first" ? investors.first : investors.last
end

# ── Fund settings form ────────────────────────────────────────────────────────────────────────

When('I switch on auto-assign folio IDs with prefix {string} on the fund form') do |prefix|
  # Fund › Edit › Features step (open_fund_form_features, market_data_steps.rb)
  open_fund_form_features(@fund)
  # ios-toggle checkbox: the input is CSS-invisible, so tick it through its label
  check("fund_features_auto_folio_id", allow_label_click: true)
  # The prefix box only appears once the toggle is on (conditional-visibility controller)
  fill_in("fund_folio_id_prefix", with: prefix)
  click_on("Save")
  expect(page).to have_content("Fund was successfully updated.")
end

Then('the fund should auto-assign folio IDs with prefix {string}') do |prefix|
  @fund.reload
  expect(@fund.auto_folio_id?).to eq(true)
  expect(@fund.folio_id_prefix).to eq(prefix)
end

# ── New Commitment form ───────────────────────────────────────────────────────────────────────

# Same route a user takes: fund page › Commitments tab › New Commitment
def open_auto_folio_commitment_form
  visit(fund_url(@fund))
  click_on("Commitments")
  click_on("New Commitment")
  expect(page).to have_field("capital_commitment_folio_id")
end

When('I open the New Commitment form for the fund') do
  open_auto_folio_commitment_form
end

Then('the Folio Id field should say it is assigned automatically as {string}') do |folio_id|
  expect(page).to have_field("capital_commitment_folio_id", with: "", placeholder: "Assigned automatically on save (#{folio_id})")
  expect(page).to have_content("Leave blank to use the fund's next folio ID")
end

# Fills every required field on the open New Commitment form; folio_id "" leaves Folio Id blank
def fill_auto_folio_commitment_form(investor, folio_id)
  select(investor.investor_name, from: "capital_commitment_investor_id")
  fill_in("capital_commitment_orig_folio_committed_amount", with: 100_000)
  # Fund Close is a free-text box for a fund's first commitment, a select of the existing closes after
  if @fund.capital_commitments.exists?
    select("First Close", from: "capital_commitment_fund_close")
  else
    fill_in("capital_commitment_fund_close", with: "First Close")
  end
  fill_in("capital_commitment_folio_id", with: folio_id)
  fill_in("capital_commitment_commitment_date", with: Time.zone.today)
  select(@fund.currency, from: "capital_commitment_folio_currency")
  select(@fund.unit_types.split(",").first.strip, from: "capital_commitment_unit_type") if @fund.unit_types.present?
end

When('I save a commitment for the {word} investor on the form with folio ID {string}') do |which, folio_id|
  open_auto_folio_commitment_form
  fill_auto_folio_commitment_form(auto_folio_investor(which), folio_id)
  click_on("Save")
  # The browser must let the form through and the server must save it
  expect(page).to have_content("Capital commitment was successfully created.")
end

When('I try to save a commitment for the last investor on the form without a folio ID') do
  @commitments_before = @fund.capital_commitments.count
  open_auto_folio_commitment_form
  # A fund without auto-assign shows the plain Folio Id box, not the "assigned automatically" one
  expect(page).to have_no_content("Assigned automatically on save")
  fill_auto_folio_commitment_form(auto_folio_investor("last"), "")
  click_on("Save")
end

Then('the form should refuse the blank Folio Id and save nothing') do
  expect(page).to have_content("can't be blank")
  expect(page).to have_no_content("Capital commitment was successfully created.")
  expect(@fund.capital_commitments.count).to eq(@commitments_before)
end

Then("the fund's folio IDs should be {string}") do |ids|
  expect(@fund.capital_commitments.order(:id).pluck(:folio_id)).to eq(ids.split(","))
end

Then("the last capital commitment's folio ID should be {string}") do |folio_id|
  expect(@fund.capital_commitments.order(:id).last.folio_id).to eq(folio_id)
end

# ── Import upload page ────────────────────────────────────────────────────────────────────────

When('I upload a commitments file for the last investor with Folio No {string} and Update Only {string}') do |folio_no, update_only|
  values = { "Stakeholder" => auto_folio_investor("last").investor_name, "Fund" => @fund.name, "Folio Currency" => @fund.currency,
             "Committed Amount (Folio Currency)" => "1000000", "Fund Close" => "First Close", "Folio No" => folio_no,
             "Unit Type" => @fund.unit_types.to_s.split(",").first, "Commitment Date" => Time.zone.today.to_s,
             "Onboarding Completed" => "No", "Update Only" => update_only }
  # Every column of the commitment template, as a user's file has: the upload page's preview disables Save
  # while any standard column is missing (xlsx_preview_controller.js checkHeaders)
  row = ImportCapitalCommitment::STANDARD_HEADERS.index_with { |header| values[header] }
  # Generic xlsx builder (shareholder_position_steps.rb)
  file = build_shareholder_position_upload_file([row])

  # Same route a user takes: fund page › Commitments tab › Upload (as 'I upload {string} file for {string} of the fund')
  visit(fund_path(@fund))
  click_tab("Commitments")
  click_upload_on_tab
  fill_in("import_upload_name", with: "Commitments with blank Folio No")
  attach_file("files[]", file.path, make_visible: true)
  # The file goes up by JS direct upload first; Save is only usable once it has landed
  wait_for_upload(file.path)
  expect(page).to have_content("All required columns exist")
  click_on("Save")
  expect(page).to have_content("Import Upload:")
  @import_upload = ImportUpload.last
  ImportUploadJob.perform_now(@import_upload.id)
  @import_upload.reload
end

Then('the commitments upload should fail its row with {string}') do |message|
  expect(@import_upload.failed_row_count.to_i).to eq(1)
  # The import results file carries each row's outcome in the column after the data columns
  data = Roo::Spreadsheet.open(@import_upload.import_results.download.path)
  error_col = ImportServiceBase.new.get_headers(data.row(1)).length
  messages = (2..data.last_row).map { |i| data.row(i)[error_col].to_s }
  expect(messages.join(" | ")).to include(message)
end
