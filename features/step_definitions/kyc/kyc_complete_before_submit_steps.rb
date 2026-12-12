# Steps for: features/kyc/kyc_complete_before_submit.feature (D-K — no Submitted / Verified KYC with required details
# missing). KYC setup comes from investor_kyc_send_workflow_steps.rb; the document check and the Send To Fund button
# checks from kyc_send_to_fund_steps.rb; "the KYC import row fails with / succeeds" from kyc_type_switch_custom_fields_steps.rb.

module KycCompleteBeforeSubmitWorld
  # Submits a form the page would not offer, from the browser (with the page's CSRF token), the way a hand-enabled
  # button would: proves the server refuses on its own, not just the greyed-out button
  def post_from_browser(path, method:, fields: {})
    mark_page_before_submit
    page.execute_script(<<~JS, path, method, fields)
      const [path, method, fields] = arguments;
      const form = document.createElement("form");
      form.method = "post";
      form.action = path;
      const add = (name, value) => {
        const input = document.createElement("input");
        input.type = "hidden"; input.name = name; input.value = value;
        form.appendChild(input);
      };
      // Tests run without forgery protection, so the page may carry no token
      const token = document.querySelector("meta[name='csrf-token']");
      if (token) add("authenticity_token", token.content);
      if (method !== "post") add("_method", method);
      Object.entries(fields).forEach(([name, value]) => add(name, value));
      document.body.appendChild(form);
      form.submit();
    JS
    eventually { expect(page_replaced?).to be(true) }
  end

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

# DK-1 — Mark as Submitted (Send To Fund) posted with the tick and the typed word, as the popup would
When("in the browser I post Mark as Submitted for the KYC anyway") do
  post_from_browser(send_to_fund_investor_kyc_path(@investor_kyc), method: "post",
                                                                   fields: { confirm_details: "1", typed_confirm: "confirm" })
end

# DK-2 — the Verify button's PUT, as the enabled button would send it
When("in the browser I post Verify for the KYC anyway") do
  post_from_browser(toggle_verified_investor_kyc_path(@investor_kyc), method: "put")
end

Then("the Verify button is disabled with the reason {string}") do |reason|
  expect(page).to have_css("#investor_kyc_toggle_verified_btn[disabled]")
  # Bootstrap moves title into data-bs-original-title once the tooltip is set up
  holder = find("#investor_kyc_verify_incomplete [data-bs-toggle='tooltip']", visible: :all)
  expect(holder["data-bs-original-title"].presence || holder["title"]).to include(reason)
end

# The KYC page's Verify / UnVerify button (by id: other "Verify" labels share the page)
When("I press the KYC's {string} button") do |label|
  button = find("#investor_kyc_toggle_verified_btn", text: label)
  mark_page_before_submit
  button.click
  eventually { expect(page_replaced?).to be(true) }
end

# The details the "no mandatory fields filled in" KYC lacks, as a fund user would type them in (fixture setup)
Given("the KYC's required details are filled in") do
  @investor_kyc.update_columns(full_name: "Complete Entity", PAN: "ABCDE1234F", birth_date: Date.new(1980, 1, 1),
                               address: "1 Main Street", bank_name: "HDFC", bank_branch: "Fort",
                               bank_account_type: "Savings", bank_account_number: "1234567890", ifsc_code: "HDFC0000001")
end

# DK-3 — the first KYC (complete) verified; the second (no mandatory fields) left as it was
Then("the complete KYC is verified and the incomplete one is still {string}") do |status|
  complete, incomplete = InvestorKyc.where(investor: @investor).order(:id).to_a
  eventually { expect(complete.reload.submission_status).to eq("verified") }
  expect(incomplete.reload.submission_status).to eq(status)
end

# DK-4 — a new KYC for the investor, Verified = Yes, every bank cell blank
When("I import a new KYC row for the investor with Verified {string} and no bank details") do |verified|
  import_kyc_row("Stakeholder" => @investor.investor_name, "Investing Entity" => "Imported Entity",
                 "Pan/Tax Id" => "IMPRT1234K", "Address" => "2 Import Road", "Kyc Type" => "Individual",
                 "Date Of Birth" => "1975-05-05", "Verified" => verified, "Update Only" => "No", "Send Kyc Form To User" => "No")
end

Then("the KYC import row is saved with the warning {string}") do |warning|
  expect(@kyc_import_upload.failed_row_count.to_i).to eq(0), [@kyc_import_upload.error_text, @kyc_import_upload.row_errors].inspect
  expect(import_result_rows(@kyc_import_upload).join(" ")).to include(warning)
end

Then("the imported KYC is not verified") do
  kyc = InvestorKyc.find_by!(investor: @investor, full_name: "Imported Entity")
  expect(kyc.verified).to be(false)
  expect(kyc.submission_status).to eq("not_sent")
end

# DK-6 — an Update Only row with every cell as saved, except the one named, left blank
When("I import an Update Only row for the KYC with the {string} cell blank") do |header|
  kyc = InvestorKyc.find(@investor_kyc.id)
  import_kyc_row(kyc_row_values(kyc).merge("Update Only" => "Yes", header => nil))
end

Then("the KYC still has its bank name") do
  expect(@investor_kyc.reload.bank_name).to be_present
  expect(@investor_kyc.submission_status).to eq("verified")
end
