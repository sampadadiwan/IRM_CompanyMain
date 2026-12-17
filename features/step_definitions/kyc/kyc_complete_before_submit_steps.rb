# Steps for: features/kyc/kyc_complete_before_submit.feature (fund staff can Submit / Verify a KYC with required details
# missing). KYC setup comes from investor_kyc_send_workflow_steps.rb; the document check and the Send To Fund button
# checks from kyc_send_to_fund_steps.rb; "the KYC import row fails with / succeeds" from kyc_type_switch_custom_fields_steps.rb.

module KycCompleteBeforeSubmitWorld
  # A one-row KYC sheet uploaded on the Upload KYC Details screen, then the import job; the upload is kept in
  # @kyc_import_upload for the row checks. values: the row's cells by header
  def import_kyc_row(values)
    path = Rails.root.join("tmp", "kyc_complete_#{SecureRandom.hex(4)}.xlsx")
    package = Axlsx::Package.new
    package.workbook.add_worksheet(name: "KYCs") do |sheet|
      headers = ImportInvestorKyc::STANDARD_HEADERS
      sheet.add_row(headers)
      sheet.add_row(headers.map { |header| values[header] })
    end
    package.serialize(path.to_s)

    uploads_before = ImportUpload.count
    visit(new_import_upload_path("import_upload[import_type]" => "InvestorKyc", sample_upload: "INVESTOR_KYCS_SAMPLE"))
    fill_in("import_upload_name", with: "Complete before submit")
    attach_file("files[]", path.to_s, make_visible: true)
    wait_for_upload(path.to_s)
    click_on("Save")
    eventually { expect(ImportUpload.count).to be > uploads_before }
    ImportUploadJob.perform_now(ImportUpload.last.id)
    @kyc_import_upload = ImportUpload.last.reload
  ensure
    FileUtils.rm_f(path) if path
  end

  # The row's cells for an existing KYC, every column as saved (so only the overridden cells change anything)
  def kyc_row_values(kyc)
    { "Stakeholder" => kyc.investor.investor_name, "Investing Entity" => kyc.full_name, "Pan/Tax Id" => kyc.PAN,
      "Address" => kyc.address, "Correspondence Address" => kyc.corr_address, "Kyc Type" => "Individual",
      "Date Of Birth" => kyc.birth_date.to_s, "Bank Name" => kyc.bank_name, "Branch Name" => kyc.bank_branch,
      "Bank Account Number" => kyc.bank_account_number.to_s, "Account Type" => kyc.bank_account_type,
      "Ifsc Code" => kyc.ifsc_code, "Send Kyc Form To User" => "No" }
  end
end
World(KycCompleteBeforeSubmitWorld)

# DK-1 — the bar's send button is live (the blocked wrapper is gone)
Then("the Send To Fund button is enabled") do
  expect(page).to have_css("#kyc_send_to_fund_btn:not([disabled])")
  expect(page).to have_no_css("#kyc_send_to_fund_blocked")
end

# DK-1 — the standard or the acknowledge popup, whichever the document check state calls for
Then("a {string} popup is open") do |label|
  expect(open_popup).to have_css(".modal-title", text: /\A#{Regexp.escape(label)}( anyway)?\?/)
end

# The KYC page's Verify / UnVerify button (by id: other "Verify" labels share the page)
When("I press the KYC's {string} button") do |label|
  button = find("#investor_kyc_toggle_verified_btn", text: label)
  mark_page_before_submit
  button.click
  eventually { expect(page_replaced?).to be(true) }
end

# DK-3 — every KYC of the investor (complete or not) verified by the bulk action
Then("every KYC of the investor is {string}") do |status|
  eventually { expect(InvestorKyc.where(investor: @investor).pluck(:submission_status).uniq).to eq([status]) }
end

# DK-4 — a new KYC for the investor, Verified = Yes, every bank cell blank
When("I import a new KYC row for the investor with Verified {string} and no bank details") do |verified|
  import_kyc_row("Stakeholder" => @investor.investor_name, "Investing Entity" => "Imported Entity",
                 "Pan/Tax Id" => "IMPRT1234K", "Address" => "2 Import Road", "Kyc Type" => "Individual",
                 "Date Of Birth" => "1975-05-05", "Verified" => verified, "Update Only" => "No", "Send Kyc Form To User" => "No")
end

Then("the imported KYC is verified") do
  kyc = InvestorKyc.find_by!(investor: @investor, full_name: "Imported Entity")
  expect(kyc.verified).to be(true)
  expect(kyc.submission_status).to eq("verified")
end

# DK-6 — an Update Only row with every cell as saved, except the one named, left blank
When("I import an Update Only row for the KYC with the {string} cell blank") do |header|
  kyc = InvestorKyc.find(@investor_kyc.id)
  import_kyc_row(kyc_row_values(kyc).merge("Update Only" => "Yes", header => nil))
end

Then("the KYC is still verified") do
  expect(@investor_kyc.reload.submission_status).to eq("verified")
end
