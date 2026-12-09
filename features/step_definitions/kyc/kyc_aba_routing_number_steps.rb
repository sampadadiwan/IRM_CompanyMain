# frozen_string_literal: true

# Steps for features/kyc/kyc_aba_routing_number.feature (kyc-aba-routing-number). "Given" steps set history up
# through the models; "When" steps drive the real KYC wizard and the import upload screen in the browser.
module KycAbaWorld
  def aba_kyc(name)
    InvestorKyc.find_by!(entity_id: @entity.id, full_name: name)
  end

  # An individual KYC of the investor in the firm's IndividualKyc form; status as given ("verified" or "completed")
  def aba_create_kyc(investor_name, name, status:, aba: nil)
    investor = Investor.find_by!(entity_id: @entity.id, investor_name:)
    form_type = FormType.find_by(entity_id: @entity.id, name: "IndividualKyc")
    kyc = FactoryBot.build(:investor_kyc, entity: @entity, investor:, kyc_type: "individual", full_name: name, form_type:,
                                          verified: status == "verified", completed_by_investor: true,
                                          submission_status: status, esign_emails: nil)
    kyc.type = kyc.type_from_kyc_type
    kyc.verified_by_id = @user.id if status == "verified"
    kyc.save!(validate: false)
    # The starting number is history, not a change: written straight to the column
    kyc.update_columns(aba_routing_number: aba.presence)
    kyc
  end

  # The KYC wizard's second page holds the bank details
  def aba_open_bank_page(kyc)
    visit(edit_investor_kyc_path(kyc))
    click_on("Next")
    expect(page).to have_field("individual_kyc_bank_account_number")
  end

  # A one-row KYC sheet (Update Only) for the KYC. An Integer is written as an Excel number cell. Verified is blank,
  # so the row itself neither verifies nor unverifies the KYC
  def aba_kyc_sheet(kyc, number)
    path = Rails.root.join("tmp", "kyc_aba_#{SecureRandom.hex(4)}.xlsx")
    package = Axlsx::Package.new
    package.workbook.add_worksheet(name: "KYCs") do |sheet|
      headers = ImportInvestorKyc::STANDARD_HEADERS
      values = { "Stakeholder" => kyc.investor.investor_name, "Investing Entity" => kyc.full_name, "Pan/Tax Id" => kyc.PAN,
                 "Address" => kyc.address, "Correspondence Address" => kyc.corr_address, "Kyc Type" => "Individual",
                 "Date Of Birth" => kyc.birth_date.to_s, "Bank Name" => kyc.bank_name, "Branch Name" => kyc.bank_branch,
                 "Bank Account Number" => kyc.bank_account_number.to_s, "Account Type" => kyc.bank_account_type,
                 "Ifsc Code" => kyc.ifsc_code, "Aba Routing Number" => number, "Verified" => nil, "Update Only" => "Yes",
                 "Send Kyc Form To User" => "No" }
      sheet.add_row(headers)
      # Integer cells stay numbers in the file, which is how Excel hands a typed routing number back
      sheet.add_row(headers.map { |header| values[header] })
    end
    package.serialize(path.to_s)
    path
  end

  # The KYC page's Upload KYC Details screen, then the import job; the row must import cleanly
  def aba_upload_sheet(kyc, number)
    file = aba_kyc_sheet(kyc, number)
    uploads_before = ImportUpload.count
    visit(new_import_upload_path("import_upload[import_type]" => "InvestorKyc", sample_upload: "INVESTOR_KYCS_SAMPLE"))
    fill_in("import_upload_name", with: "ABA routing numbers")
    attach_file("files[]", file.to_s, make_visible: true)
    wait_for_upload(file.to_s)
    click_on("Save")
    eventually { expect(ImportUpload.count).to be > uploads_before }
    ImportUploadJob.perform_now(ImportUpload.last.id)
    upload = ImportUpload.last.reload
    expect(upload.failed_row_count.to_i).to eq(0), [upload.error_text, upload.row_errors].inspect
  ensure
    FileUtils.rm_f(file) if file
  end
end
World(KycAbaWorld)

# Scenarios run as the US server; the in-process app server reads the same ENV. Restored after each scenario.
Before("@kyc_aba") do
  @aba_site_was = ENV.fetch("CURRENT_SITE", nil)
  ENV["CURRENT_SITE"] = "US"
end

After("@kyc_aba") do
  ENV["CURRENT_SITE"] = @aba_site_was
end

# ── setup ─────────────────────────────────────────────────────────────────────

Given("the investor {string} has the unverified KYC {string}") do |investor_name, name|
  aba_create_kyc(investor_name, name, status: "completed")
end

Given("the investor {string} has the verified KYC {string} with the ABA routing number {string}") do |investor_name, name, aba|
  aba_create_kyc(investor_name, name, status: "verified", aba:)
end

Given("the investor {string} has the unverified KYC {string} with the ABA routing number {string}") do |investor_name, name, aba|
  aba_create_kyc(investor_name, name, status: "completed", aba:)
end

# ── on the page ───────────────────────────────────────────────────────────────

# H1, H2, X1 — edit the KYC, type the number on the bank details page, save
When("I enter the ABA routing number {string} on the KYC {string}") do |value, name|
  aba_open_bank_page(aba_kyc(name))
  fill_in("individual_kyc_aba_routing_number", with: value)
  click_on("Next")
  click_on("Save")
  expect(page).to have_content(KYC_SAVE_RESULT)
end

# E3, E4 — Excel hands a typed routing number back as a number
When("I upload a KYC sheet updating {string} with the ABA routing number {int} as a number") do |name, number|
  aba_upload_sheet(aba_kyc(name), number)
end

# H3, E2 — a verified KYC cannot be edited on the form (unverify first), so its number changes through an import
When("I upload a KYC sheet updating {string} with the ABA routing number {string}") do |name, value|
  aba_upload_sheet(aba_kyc(name), value)
end

# ── what it shows and stores ─────────────────────────────────────────────────

Then("the KYC {string} has the ABA routing number {string}") do |name, value|
  expect(aba_kyc(name).aba_routing_number).to eq(value.presence)
end

Then("the KYC page of {string} shows the ABA routing number {string}") do |name, value|
  visit(investor_kyc_path(aba_kyc(name)))
  # The label is upper-cased by CSS, so match it either way
  expect(page).to have_css("#kyc_aba_routing_number", text: /ABA Routing Number/i)
  expect(find("#kyc_aba_routing_number")).to have_text(value)
end

Then("the KYC form says {string}") do |text|
  expect(page).to have_text(text)
end

Then("the KYC form of {string} has no ABA routing number field") do |name|
  aba_open_bank_page(aba_kyc(name))
  expect(page).to have_no_field("individual_kyc_aba_routing_number")
  expect(page).to have_no_text("ABA Routing Number")
end

Then("the KYC page of {string} has no ABA routing number") do |name|
  kyc = aba_kyc(name)
  visit(investor_kyc_path(kyc))
  # The bank details have rendered (IFSC/SWIFT is shown on every deployment) before checking what is missing
  expect(page).to have_text(kyc.ifsc_code)
  expect(page).to have_no_css("#kyc_aba_routing_number")
end

Then("the KYC {string} is not verified any more") do |name|
  kyc = aba_kyc(name)
  expect([kyc.verified, kyc.submission_status]).to eq([false, "completed"])
end

Then("the latest bank change of the KYC {string} says {string}") do |name, line|
  change = BankDetailChange.where(investor_kyc_id: aba_kyc(name).id).order(:id).last
  expect(change).to be_present, "no bank change recorded for #{name}"
  expect(change.change_lines).to include(line)
end

Then("the KYC {string} has no custom field {string}") do |name, key|
  expect((aba_kyc(name).json_fields || {}).keys).not_to include(key)
end
