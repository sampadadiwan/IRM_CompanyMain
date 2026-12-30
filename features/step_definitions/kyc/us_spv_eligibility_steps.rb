# frozen_string_literal: true

# Steps for features/kyc/us_eligibility.feature, features/kyc/us_tax_forms.feature,
# features/funds/spv_countersignature_gate.feature, features/funds/spv_member_limits.feature and
# features/security/us_spv_eligibility.feature (openspec/changes/us-spv-investor-onboarding). Shared setup as in
# business-rules.md. "Given" steps set history up through the models; "When" steps drive the real screens.
# @us_site: support/us_site.rb; sr_sign_in: security_c4_c7_h16_l10_steps.rb; browser_submit: support/browser_request_helpers.rb.
module UsSpvEligibilityWorld
  EVIDENCE = "Offer_1_SPA.pdf"

  # name => the investor's KYC, the login of its investor, and named documents
  def us_kycs = (@us_kycs ||= {})
  def us_logins = (@us_logins ||= {})
  def us_documents = (@us_documents ||= {})

  def us_kyc(name)
    us_kycs.fetch(name).class.find(us_kycs.fetch(name).id)
  end

  def us_fund(name = "Northstar SPV I")
    Fund.find_by!(entity_id: @entity.id, name:)
  end

  # An investor of the firm with its own login and one KYC
  def us_member(name, kyc_type: "individual", **attributes)
    lp_entity = FactoryBot.create(:entity, name:, entity_type: "Investor")
    lp_entity.permissions.set(:enable_kycs)
    lp_entity.permissions.set(:enable_documents)
    lp_entity.save!
    investor = FactoryBot.create(:investor, entity_id: @entity.id, investor_entity_id: lp_entity.id, investor_name: name, category: "LP")
    user = FactoryBot.create(:user, entity: lp_entity)
    user.update_columns(curr_role: "investor")
    InvestorAccess.create!(investor:, user:, entity_id: @entity.id, email: user.email, first_name: user.first_name,
                           last_name: user.last_name, approved: true)
    form_type = FormType.find_by(entity_id: @entity.id, name: kyc_type == "individual" ? "IndividualKyc" : "NonIndividualKyc")
    kyc = FactoryBot.build(:investor_kyc, entity: @entity, investor:, kyc_type:, full_name: name, form_type:, esign_emails: nil,
                                          completed_by_investor: true, submission_status: "completed", **attributes)
    kyc.type = kyc.type_from_kyc_type
    kyc.save!(validate: false)
    us_logins[name] = user.reload
    us_kycs[name] = kyc
  end

  def us_declare(name, status: "accepted", valid_until: 6.months.from_now.to_date, basis: nil, **attributes)
    kyc = us_kyc(name)
    basis ||= kyc.individual? ? "income" : "entity_assets"
    InvestorEligibilityDeclaration.create!(investor_kyc: kyc, declared_by: @user, accredited_basis: basis, status:,
                                           valid_until: (valid_until if status == "accepted"),
                                           reviewed_by: (@user unless status == "pending_review"),
                                           review_note: ("Letter is unsigned" if status == "rejected"), **attributes)
  end

  def us_commit(name, amount = 100_000, fund: us_fund)
    kyc = us_kyc(name)
    commitment = FactoryBot.build(:capital_commitment, fund:, entity: @entity, investor: kyc.investor, investor_kyc: kyc,
                                                       orig_folio_committed_amount_cents: amount * 100, folio_currency: fund.currency)
    expect(CapitalCommitmentCreate.call(capital_commitment: commitment)).to be_success
    commitment
  end

  # An approved agreement with one signer, owned by the member's commitment
  def us_agreement(name, commitment)
    document = Document.create!(entity: @entity, user: @user, owner: commitment, folder: commitment.document_folder, approved: true,
                                name: "#{name} agreement", owner_tag: "Generated",
                                file: Rails.public_path.join("sample_uploads/#{EVIDENCE}").open)
    FactoryBot.create(:e_signature, document:, entity: @entity, email: "signer@example.com", position: 1, signature_type: nil)
    us_documents[name] = document
  end

  # The agreements that reached the e-sign provider, by name
  def us_sent
    @us_sent ||= []
  end

  def us_open_members(name = "Northstar SPV I")
    visit(fund_path(us_fund(name)))
    click_on("Members eligibility")
    expect(page).to have_css("#spv_limits", wait: 20)
  end

  def us_member_row(name)
    find("#spv_members tr", text: name)
  end

  # The fingerprint of CapHive's standard wording for a person, which the declaration form posts with the answers
  def us_standard_digest = DeclarationWording.default.digest_for("individual")

  # What a user was told by the bell
  def us_bell(user)
    Noticed::Notification.where(recipient: user, type: "SpvEligibilityNotifier::Notification").order(:id).map(&:message)
  end
end
World(UsSpvEligibilityWorld)

# ── setup ─────────────────────────────────────────────────────────────────────

Given("Juniper Ventures runs the US SPV {string}") do |name|
  step 'Im logged in as a user "first_name=Priya" for an entity "name=Juniper Ventures;entity_type=Investment Fund;currency=USD;enable_funds=true;enable_kycs=true;enable_documents=true"'
  step 'the user has role "company_admin"'
  step %(there is the US SPV "#{name}")
end

Given("there is the US SPV {string}") do |name|
  # Declarations, tax forms and the checks follow the firm's SPV switch, on every site
  @entity.permissions.set(:enable_spv)
  @entity.save!
  fund = FactoryBot.create(:fund, entity: @entity, name:, currency: "USD", vehicle_type: "spv", market: "us", unit_types: "Member")
  SpvSetting.create!(entity: @entity, fund:, target_company: "Northstar Robotics", structure: "llc", formation_state: "DE",
                     exemption: "506b", ic_exemption: "3c1", max_investors: 100, default_unit_type: "Member",
                     fund_close_name: "First Close")
end

Given("the SPV {string} is under 3\\(c)\\(7)") do |name|
  us_fund(name).spv_setting.update!(ic_exemption: "3c7")
end

Given("{string} is an individual investor with a KYC") do |name|
  us_member(name)
end

Given("{string} is an individual investor of {string} with the tax ID {string}") do |name, country, tax_id|
  state = "NY" if country == "US"
  us_member(name, PAN: tax_id, country_code: country, us_state_code: state)
end

Given("{string} is a company investor with a KYC") do |name|
  us_member(name, kyc_type: "non_individual")
end

Given("the investor {string} has an accepted declaration") do |name|
  us_declare(name)
end

Given("the investor {string} has an accepted declaration valid until {int} day(s) from today") do |name, days|
  us_declare(name, valid_until: Date.current + days)
end

Given("the investor {string} has an accepted declaration with the basis {string}") do |name, basis|
  us_declare(name, basis:)
end

Given("the investor {string} has a declaration waiting for review") do |name|
  us_declare(name, status: "pending_review")
end

Given("the investor {string} has a newer declaration disclosing a disqualifying event") do |name|
  us_declare(name, status: "pending_review", disqualifying_event: true)
end

Given("the investor {string} has an accepted declaration of retirement-plan money") do |name|
  us_declare(name, benefit_plan: true)
end

Given("the investor {string} has an accepted declaration as the manager's affiliate") do |name|
  us_declare(name, gp_affiliate: true)
end

Given("the investor {string} has an accepted declaration counting {int} owners") do |name, count|
  us_declare(name, look_through_count: count)
end

Given("{string} has committed ${int} to {string}") do |name, amount, fund|
  us_commit(name, amount, fund: us_fund(fund))
end

Given("{int} more eligible investors have committed to {string}") do |count, fund|
  count.times do |index|
    name = "Eligible LP #{index + 1}"
    us_member(name)
    us_declare(name)
    us_commit(name, 1000, fund: us_fund(fund))
  end
end

Given("{string} has an approved agreement to sign for {string}") do |name, fund|
  us_agreement(name, us_commit(name, fund: us_fund(fund)))
end

Given("Dana is tagged Compliance at the firm") do
  @dana = FactoryBot.create(:user, entity: @entity, first_name: "Dana")
  @dana.add_role(:employee)
  @dana.update_columns(curr_role: "employee")
  @dana.tag_list = "Compliance"
  @dana.save!
end

# ── declarations ──────────────────────────────────────────────────────────────

When("the investor {string} sends a declaration from {string}, {string}") do |name, country, state|
  sr_sign_in(us_logins.fetch(name))
  visit(investor_kyc_path(us_kyc(name)))
  click_on("Complete declaration")
  select(country, from: "investor_eligibility_declaration_country_code")
  select(state, from: "investor_eligibility_declaration_us_state_code")
  choose("investor_eligibility_declaration_accredited_basis_income")
  attach_file("files[]", Rails.public_path.join("sample_uploads/#{UsSpvEligibilityWorld::EVIDENCE}").to_s, make_visible: true)
  wait_for_upload(UsSpvEligibilityWorld::EVIDENCE)
  click_on("Save")
  expect(page).to have_css("#eligibility_card")
end

Then("the declaration of {string} is waiting for review with its evidence") do |name|
  expect(page).to have_css("#eligibility_card", text: "Sent to the fund for review")
  declaration = us_kyc(name).investor_eligibility_declarations.last
  expect(declaration.status).to eq("pending_review")
  expect(declaration.documents.count).to eq(1)
  expect(us_kyc(name).documents.count).to eq(0)
end

Then("the reviewer's bell says {string}") do |message|
  eventually { expect(us_bell(@user)).to include(message) }
end

When("I set the residence of {string} to {string}, {string} on the KYC form") do |name, country, state|
  visit(edit_investor_kyc_path(us_kyc(name)))
  prefix = us_kyc(name).individual? ? "individual_kyc" : "non_individual_kyc"
  select(country, from: "#{prefix}_country_code")
  select(state, from: "#{prefix}_us_state_code") if state.present?
  fill_in("#{prefix}_tax_id", with: "123-45-6789") if find_field("#{prefix}_tax_id").value.blank?
  click_on("Next")
  click_on("Next")
  click_on("Save")
  expect(page).to have_content(KYC_SAVE_RESULT)
end

Then("the members tab shows {string} in {string}") do |name, place|
  us_open_members
  expect(us_member_row(name)).to have_content(place)
end

Then("the KYC of {string} has the residence {string}") do |name, codes|
  eventually { expect([us_kyc(name).country_code, us_kyc(name).us_state_code].compact.join("-")).to eq(codes) }
end

def us_accept_declaration
  click_on("Accept")
  within(find(".modal.show", visible: true)) { click_button("Accept") }
end

When("I accept the declaration of {string}") do |name|
  visit(investor_kyc_path(us_kyc(name)))
  us_accept_declaration
end

When("I reject the declaration of {string} with {string}") do |name, reason|
  visit(investor_kyc_path(us_kyc(name)))
  click_on("Reject")
  within(find(".modal.show", visible: true)) do
    fill_in("review_note", with: reason)
    click_button("Reject")
  end
end

Then("the declaration of {string} is accepted for 12 months") do |name|
  expect(page).to have_content("Declaration accepted.")
  expect(page).to have_css("#eligibility_card", text: "Valid until #{I18n.l(12.months.from_now.to_date)}")
  expect(us_kyc(name).investor_eligibility_declarations.last.reviewed_by_id).to eq(@user.id)
end

When("I record and accept a declaration for the company {string}") do |name|
  visit(investor_kyc_path(us_kyc(name)))
  click_on("Complete declaration")
  select("United States", from: "investor_eligibility_declaration_country_code")
  select("California", from: "investor_eligibility_declaration_us_state_code")
  choose("investor_eligibility_declaration_accredited_basis_entity_assets")
  click_on("Save")
  expect(page).to have_content("Declaration recorded.")
  us_accept_declaration
end

Then("the card says it was entered by and accepted by {string}") do |name|
  expect(page).to have_css("#eligibility_declarations", text: /Entered by #{name}/)
  expect(page).to have_css("#eligibility_declarations", text: /Accepted by #{name}/)
end

Then("the member {string} of {string} is {string}") do |name, fund, status|
  us_open_members(fund)
  expect(us_member_row(name)).to have_content(status)
end

Then("the member {string} of {string} is {string} because {string}") do |name, fund, status, reason|
  us_open_members(fund)
  expect(us_member_row(name)).to have_content(status)
  expect(us_member_row(name)).to have_content(reason)
end

Then("the member {string} of {string} is {string} with yesterday's expiry") do |name, fund, status|
  step %(the member "#{name}" of "#{fund}" is "#{status}" because "Eligibility evidence expired on #{I18n.l(Date.yesterday)}")
end

When("the investor {string} posts an acceptance of their own declaration") do |name|
  declaration = us_kyc(name).investor_eligibility_declarations.last
  sr_sign_in(us_logins.fetch(name))
  browser_submit(:patch, accept_investor_kyc_eligibility_declaration_path(us_kyc(name), declaration))
end

When("I post a declaration for {string} with the state {string}") do |name, state|
  browser_submit(:post, investor_kyc_eligibility_declarations_path(us_kyc(name)), wording_digest: us_standard_digest,
                                                                                  investor_eligibility_declaration: { accredited_basis: "income", country_code: "US", us_state_code: state })
end

Then("the declaration of {string} is still waiting for review") do |name|
  expect(us_kyc(name).investor_eligibility_declarations.last.status).to eq("pending_review")
end

Then("{string} has no declaration and no residence") do |name|
  expect(us_kyc(name).investor_eligibility_declarations.count).to eq(0)
  expect(us_kyc(name).country_code).to be_nil
end

Given("a user of another firm on the US site") do
  other = FactoryBot.create(:entity, name: "Rival Capital", entity_type: "Investment Fund")
  other.permissions.set(:enable_kycs)
  other.save!
  @other_firm_user = FactoryBot.create(:user, entity: other)
  @other_firm_user.add_role(:company_admin)
  @other_firm_user.update_columns(curr_role: "employee")
end

When("the user of another firm opens the declaration form of {string}") do |name|
  sr_sign_in(@other_firm_user)
  visit(new_investor_kyc_eligibility_declaration_path(us_kyc(name)))
end

When("the user of another firm posts an acceptance for {string}") do |name|
  declaration = us_kyc(name).investor_eligibility_declarations.last
  browser_submit(:patch, accept_investor_kyc_eligibility_declaration_path(us_kyc(name), declaration))
end

Then("the page does not show the KYC of {string}") do |name|
  expect(page).to have_no_content("Eligibility declaration : #{name}")
  expect(page).to have_no_css("form#new_investor_eligibility_declaration")
end

# ── nightly job ───────────────────────────────────────────────────────────────

When("the nightly SPV compliance job runs") do
  SpvComplianceNightlyJob.perform_now
end

Then("Dana has {int} notice(s) saying {string}") do |count, text|
  expect(us_bell(@dana).count { |message| message.include?(text) }).to eq(count), us_bell(@dana).inspect
end

Then("Dana sees the notice {string} in her notifications") do |text|
  sr_sign_in(@dana)
  visit(notifications_path)
  expect(page).to have_content(text)
end

# ── tax ID and tax forms ──────────────────────────────────────────────────────

When("I add a {string} to {string} signed on {string} with the tax ID type {string}") do |kind, name, signed, type|
  visit(investor_kyc_path(us_kyc(name)))
  click_on("Add tax form")
  select(kind, from: "investor_tax_form_form_kind")
  us_fill_date("investor_tax_form_signed_on", Date.parse(signed))
  select(type, from: "investor_tax_form_tin_type")
  attach_file("files[]", Rails.public_path.join("sample_uploads/#{UsSpvEligibilityWorld::EVIDENCE}").to_s, make_visible: true)
  wait_for_upload(UsSpvEligibilityWorld::EVIDENCE)
  click_on("Save")
end

def us_fill_date(field, date)
  # The visible field takes the screen's format; the hidden one beside it posts ISO (LocaleDateFormBuilder)
  fill_in(field, with: I18n.l(date))
  find_field(field).send_keys(:tab)
end

Then("the eligibility card shows the tax form {string}") do |text|
  expect(page).to have_css("#tax_form_summary", text:)
end

Then("the tax form of {string} expires on {string}") do |name, date|
  expect(page).to have_css("#tax_form_summary")
  expect(us_kyc(name).investor_tax_forms.last.expires_on).to eq(Date.parse(date))
end

When("I open the KYC form of {string}") do |name|
  visit(edit_investor_kyc_path(us_kyc(name)))
end

Then("the KYC form has the field {string} and no PAN field") do |label|
  expect(page).to have_field(label)
  expect(page).to have_no_css("input[name*='[PAN]']")
end

When("I save the tax ID {string} on the KYC form of {string}") do |tax_id, name|
  visit(edit_investor_kyc_path(us_kyc(name)))
  fill_in("individual_kyc_tax_id", with: tax_id)
  click_on("Next")
  click_on("Next")
  click_on("Save")
  expect(page).to have_content(KYC_SAVE_RESULT)
end

Then("the KYC page of {string} shows the tax ID {string}") do |name, tax_id|
  visit(investor_kyc_path(us_kyc(name)))
  expect(page).to have_text(%r{SSN / EIN / Tax ID}i)
  expect(page).to have_content(tax_id)
end

Then("the tax form page of {string} shows {string} and never {string}") do |name, masked, full|
  expect(find("#eligibility_card")).to have_no_content(full)
  visit(investor_tax_form_path(us_kyc(name).investor_tax_forms.last))
  expect(page).to have_content(masked)
  expect(page.html).not_to include(full)
end

Then("the JSON of {string} has the PAN {string}") do |name, number|
  kyc = us_kyc(name)
  expect(kyc.tax_id).to eq(number)
  visit(investor_kyc_path(kyc, format: :json))
  expect(page.html).to include(kyc.full_name)
  expect(page.html).to match(/"PAN":\s*"#{Regexp.escape(number)}"/)
  expect(kyc.as_json).to include("PAN" => number)
end

When("I upload a KYC sheet for {string} with the tax ID {string}, country {string} and state {string}") do |name, tax_id, country, state|
  path = Rails.root.join("tmp", "us_kycs_#{SecureRandom.hex(4)}.xlsx")
  package = Axlsx::Package.new
  package.workbook.add_worksheet(name: "KYCs") do |sheet|
    values = { "Stakeholder" => name, "Investing Entity" => "#{name} Trust", "Pan/Tax Id" => tax_id,
               "Residence Country" => country, "Residence State" => state, "Address" => "1 Main St", "Kyc Type" => "Individual",
               "Correspondence Address" => "1 Main St", "Date Of Birth" => "1980-01-31", "Bank Name" => "First Bank",
               "Branch Name" => "Main", "Bank Account Number" => "12345678", "Account Type" => "Savings", "Ifsc Code" => "FIRSUS33",
               "Verified" => "No", "Update Only" => "No", "Send Kyc Form To User" => "No" }
    # The columns of the sheet a US firm downloads
    headers = ImportInvestorKyc.template_headers(@entity.id)
    sheet.add_row(headers)
    sheet.add_row(headers.map { |header| values[header] }, types: Array.new(headers.size, :string))
  end
  package.serialize(path.to_s)
  before = ImportUpload.count
  visit(new_import_upload_path("import_upload[import_type]" => "InvestorKyc", sample_upload: "INVESTOR_KYCS_SAMPLE"))
  fill_in("import_upload_name", with: "US KYCs")
  attach_file("files[]", path.to_s, make_visible: true)
  wait_for_upload(path.to_s)
  click_on("Save")
  eventually { expect(ImportUpload.count).to be > before }
  ImportUploadJob.perform_now(ImportUpload.last.id)
  upload = ImportUpload.last.reload
  expect(upload.failed_row_count.to_i).to eq(0), [upload.error_text, upload.row_errors].inspect
ensure
  FileUtils.rm_f(path) if path
end

Then("the imported KYC {string} has the tax ID {string}, country {string} and state {string}") do |name, tax_id, country, state|
  kyc = InvestorKyc.find_by!(entity_id: @entity.id, full_name: name)
  expect([kyc.tax_id, kyc.country_code, kyc.us_state_code, kyc.PAN]).to eq([tax_id, country, state, tax_id])
end

Given("the KYC of {string} was saved with {string} in PAN before this release") do |name, number|
  us_kyc(name).update_columns(PAN: number)
end

When("the investor {string} opens the tax form of {string}") do |other, name|
  sr_sign_in(us_logins.fetch(other))
  visit(investor_tax_form_path(us_kyc(name).investor_tax_forms.last))
end

Given("the investor {string} has a W-9") do |name|
  InvestorTaxForm.create!(investor_kyc: us_kyc(name), created_by: @user, form_kind: "w9", tin_type: "SSN", signed_on: Date.current)
end

Then("the tax form is not shown") do
  expect(page).to have_css("body")
  expect(page).to have_no_css("#tax_form")
  expect(page.html).not_to include("6789")
end

Then("the tax form is refused with {string}") do |message|
  expect(page).to have_css(".alert-danger", text: message)
  expect(InvestorTaxForm.count).to eq(0)
end

Then("the India KYC form, page and Excel of {string} have PAN and nothing of the US tax ID") do |name|
  kyc = us_kyc(name)
  us_words = [/\bSSN\b/, /\bEIN\b/, "Country of residence"]
  visit(edit_investor_kyc_path(kyc))
  expect(page).to have_css("#individual_kyc_PAN", visible: :all)
  expect(page).to have_no_css("[name*='[tax_id]'], [name*='country_code'], [name*='us_state_code']", visible: :all)
  us_words.each { |word| expect(page).to have_no_content(word) }
  visit(investor_kyc_path(kyc))
  expect(page).to have_content(kyc.PAN)
  us_words.each { |word| expect(page).to have_no_content(word) }
  # The Excel, through its own signed-in session
  step 'I download the "IndividualKyc" xlsx export'
  headers = @export_sheet.row(1).map(&:to_s)
  expect(headers).to include("PAN")
  expect(headers.grep(/SSN|EIN|Tax ID|Residence|residence/)).to be_empty
end

Then("the KYC form of {string} saves with no US fields") do |name|
  kyc = us_kyc(name)
  visit(edit_investor_kyc_path(kyc))
  expect(page).to have_no_css("[name*='country_code'], [name*='us_state_code'], [name*='[tax_id]']", visible: :all)
  click_on("Next")
  click_on("Next")
  click_on("Save")
  expect(page).to have_content(KYC_SAVE_RESULT)
  expect(kyc.reload.PAN).to be_present
end

# ── e-signature gate ──────────────────────────────────────────────────────────

Given("the e-sign provider accepts documents") do
  sent = us_sent
  # EsignJob calls it once per document that passed the gate; the provider's own calls are tested elsewhere
  allow_any_instance_of(EsignHelper).to receive(:sign) do |helper|
    sent << helper.doc.name
    instance_double(Trailblazer::Operation::Result, success?: true, :[] => "Document sent")
  end
end

When("I send the agreement of {string} for signature") do |name|
  visit(document_path(us_documents.fetch(name), tab: "signatures-tab"))
  click_on("Send For eSignatures")
  expect(page).to have_content("was queued for eSignature")
end

When("I open the agreement of {string}") do |name|
  visit(document_path(us_documents.fetch(name), tab: "signatures-tab"))
end

Then("the agreement of {string} was sent") do |name|
  eventually { expect(us_sent).to include("#{name} agreement") }
end

Then("the agreement of {string} was not sent") do |name|
  expect(us_sent).not_to include("#{name} agreement")
end

Then("there is no send button and the page says {string}") do |reason|
  expect(page).to have_css("#esign_refusal", text: reason)
  expect(page).to have_no_button("Send For eSignatures", visible: :all)
end

Then("the send button is offered") do
  expect(page).to have_button("Send For eSignatures", visible: :all)
  expect(page).to have_no_css("#esign_refusal")
end

When("I post send, resend and force-send for the agreement of {string}") do |name|
  document = us_documents.fetch(name)
  browser_submit(:patch, send_for_esign_document_path(document))
  # Resend and force-send are for a document already out
  document.update_columns(sent_for_esign: true, esign_status: "failed")
  browser_submit(:patch, resend_for_esign_document_path(document))
  browser_submit(:patch, force_send_for_esign_document_path(document), force: true)
end

When("I send the whole folder of the SPV {string} for signature") do |name|
  folder = us_fund(name).document_folder
  Document.where(id: us_documents.values.map(&:id)).find_each { |document| document.update!(folder:) }
  browser_submit(:patch, send_all_for_esign_documents_path, folder_id: folder.id)
end

Then("the person sending is told {string}") do |text|
  eventually { expect(UserAlertSpy.sent.pluck(:message).join("\n")).to include(ERB::Util.html_escape(text)) }
end

Given("the agreement of {string} is out for signature") do |name|
  us_documents.fetch(name).update_columns(sent_for_esign: true, esign_status: "requested")
end

When("the declaration of {string} runs out") do |name|
  us_kyc(name).investor_eligibility_declarations.update_all(valid_until: Date.yesterday)
end

Then("the agreement of {string} is still out for signature") do |name|
  visit(document_path(us_documents.fetch(name), tab: "signatures-tab"))
  expect(page).to have_css("#document_header")
  expect(us_documents.fetch(name).reload.esign_status).to eq("requested")
end

Given("the AML status of {string} is {string}") do |name, status|
  us_kyc(name).update_columns(aml_status: status)
end

Given("the firm screens its investors for AML") do
  @entity.entity_setting.update!(aml_enabled: true)
  @aml_requests = []
  requests = @aml_requests
  # The provider takes the request; its answer is not fetched. Nothing leaves the test
  allow_any_instance_of(AmlApiResponseService).to receive(:get_async_response) do |_service, body|
    requests << JSON.parse(body.is_a?(String) ? body : body.to_json)
    Struct.new(:read_body).new({ request_id: "aml-1" }.to_json)
  end
  allow_any_instance_of(AmlReportAsyncDownloadJob).to receive(:perform)
end

Given("the provider's company type is set to {string}") do |value|
  allow(Rails.application.credentials).to receive(:[]).and_call_original
  allow(Rails.application.credentials).to receive(:[]).with(:IDFY_AML_COMPANY_ENTITY_TYPE).and_return(value)
end

When("I screen {string} for AML") do |name|
  kyc = us_kyc(name)
  visit(investor_kyc_path(kyc))
  click_on("KYC Actions") if page.has_button?("KYC Actions", wait: 2)
  click_and_confirm_if_asked(find_by_id("investor_kyc_generate_new_aml_report_btn", visible: :all))
  eventually { expect(@aml_requests).not_to be_empty }
end

Then("the AML request names a(n) {string}") do |type|
  expect(@aml_requests.last.dig("data", "filters", "entity_type")).to eq(type)
end

Then("the AML request of {string} is the one sent today") do |name|
  filters = @aml_requests.last.dig("data", "filters")
  expect(@aml_requests.last.dig("data", "search_term")).to eq(name)
  expect(filters).to eq("name_fuzziness" => "2", "types" => %w[sanctions pep warnings adverse_media], "entity_type" => "individual",
                        "pan_number" => us_kyc(name).PAN, "birth_year" => us_kyc(name).birth_date.year.to_s, "birth_year_fuzziness" => "2")
end

When("I record {string} for {string} with the reason {string}") do |status, name, reason|
  visit(investor_kyc_path(us_kyc(name)))
  page.execute_script("bootstrap.Modal.getOrCreateInstance(document.getElementById('overrideAmlStatusModal-#{us_kyc(name).id}')).show()")
  within("#overrideAmlStatusModal-#{us_kyc(name).id}") do
    select(status, from: "aml_status")
    fill_in("aml_override_reason", with: reason)
    click_on("Save Override")
  end
  eventually { expect(us_kyc(name).aml_manual_override).to be(true) }
end

# ── members and limits ────────────────────────────────────────────────────────

When("I open the members tab of {string}") do |name|
  us_open_members(name)
end

Then("the member cards show {int} eligible, {int} to review and {int} blocked") do |eligible, review, blocked|
  cards = find("#spv_member_counts").text.gsub(/\s+/, " ")
  { "Eligible" => eligible, "Need review" => review, "Blocked" => blocked }.each do |label, count|
    expect(cards).to match(/(#{label} #{count}\b)|(\b#{count} #{label})/i)
  end
  expect(page).to have_css("#spv_members tbody tr", count: eligible + review + blocked)
end

When("I filter the members by {string}") do |status|
  select(status, from: "status")
end

Then("{int} member(s) is/are listed") do |count|
  expect(page).to have_css("#spv_members tbody tr", count:)
end

Then("the SPV counts {int} of {int} investors, {string}") do |count, limit, badge|
  expect(find("#investor_count_limit")).to have_content("Investors counted #{count} of #{limit}")
  badge == "no warning" ? expect(find("#investor_count_limit")).to(have_no_css(".badge")) : expect(find("#investor_count_limit")).to(have_content(badge))
end

Then("the retirement-plan share is {string}, {string}") do |share, badge|
  expect(find("#erisa_limit")).to have_content(share)
  badge == "no warning" ? expect(find("#erisa_limit")).to(have_no_css(".badge")) : expect(find("#erisa_limit")).to(have_content(badge))
end

Then("the members tab of {string} takes at most {int} queries") do |name, limit|
  fund = us_fund(name)
  queries = 0
  counter = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
    queries += 1 unless payload[:cached] || payload[:name] == "SCHEMA"
  end
  commitments = fund.capital_commitments.includes(:investor, :investor_kyc).to_a
  SpvEligibility.for(commitments)
  SpvLimits.for(fund)
  expect(queries).to be <= limit
ensure
  ActiveSupport::Notifications.unsubscribe(counter)
end

# ── who may see and decide ────────────────────────────────────────────────────

When("an employee without KYC approval posts an acceptance for {string}") do |name|
  employee = FactoryBot.create(:user, entity: @entity)
  employee.add_role(:employee)
  employee.update_columns(curr_role: "employee")
  declaration = us_kyc(name).investor_eligibility_declarations.last
  sr_sign_in(employee)
  browser_submit(:patch, accept_investor_kyc_eligibility_declaration_path(us_kyc(name), declaration))
end

When("the investor {string} opens the members eligibility of {string}") do |name, fund|
  # The commitment has already given them access to the fund
  expect(AccessRight.where(owner: us_fund(fund), access_to_investor_id: us_kyc(name).investor_id)).to exist
  sr_sign_in(us_logins.fetch(name))
  visit(fund_spv_members_path(us_fund(fund)))
end

Then("no member is shown") do
  expect(page).to have_css("body")
  expect(page).to have_no_css("#spv_members")
  expect(page).to have_no_css("#spv_limits")
end

Given("the declaration of {string} has the evidence {string}") do |name, file|
  declaration = us_kyc(name).investor_eligibility_declarations.last
  us_documents["evidence"] = Document.create!(entity: @entity, user: @user, owner: declaration, folder: declaration.document_folder, orignal: true,
                                              name: file, file: Rails.public_path.join("sample_uploads/#{UsSpvEligibilityWorld::EVIDENCE}").open)
end

When("the investor {string} opens that evidence") do |name|
  sr_sign_in(us_logins.fetch(name))
  visit(document_path(us_documents.fetch("evidence")))
end

Then("the evidence is shown") do
  expect(page).to have_css("#document_header")
end

Then("the evidence is not shown") do
  expect(page).to have_css("body")
  expect(page).to have_no_css("#document_header")
end

Then("the security log has {string}") do |event|
  expect(SecurityEvent.where(kind: event, entity_id: @entity.id).count).to eq(1)
end

When("I post a declaration for {string} that says it is already accepted") do |name|
  browser_submit(:post, investor_kyc_eligibility_declarations_path(us_kyc(name)), wording_digest: us_standard_digest,
                                                                                  investor_eligibility_declaration: { accredited_basis: "income", country_code: "US", us_state_code: "NY", status: "accepted",
                                                                                                                      valid_until: "2099-01-01", excluded_from_headcount: "1", gp_affiliate: "1" })
end

Then("the declaration of {string} has no expiry and no exclusions") do |name|
  declaration = us_kyc(name).investor_eligibility_declarations.last
  expect([declaration.valid_until, declaration.excluded_from_headcount, declaration.gp_affiliate]).to eq([nil, false, false])
end

Given("the KYC of {string} has the PAN {string}") do |name, pan|
  us_kyc(name).update_columns(PAN: pan)
end

When("the KYC folder of {string} is shared with {string}") do |name, other|
  AccessRight.create!(owner: us_kyc(name).document_folder, access_to_investor_id: us_kyc(other).investor_id, entity_id: @entity.id, notify: false)
end

# ── capital calls and Blocked members (features/funds/spv_blocked_calls.feature) ──

module UsSpvCallWorld
  def us_call(fund, names, **attributes)
    names.each { |name| us_commit(name, fund: us_fund(fund)) }
    @call = FactoryBot.create(:capital_call, fund: us_fund(fund), entity: @entity, call_basis: "Percentage of Commitment", percentage_called: 10,
                                             fund_closes: ["First Close"], close_percentages: { "First Close" => 10 }, **attributes)
    CapitalCallJob.perform_now(@call.id, "Generate") if CapitalRemittance.where(capital_call_id: @call.id).none?
    @call.update_columns(approved: true, send_call_notice_flag: true, manual_generation: false)
  end

  def us_remittance(name)
    CapitalRemittance.find_by!(capital_call_id: @call.id, investor_id: us_kyc(name).investor_id)
  end

  def us_send_notices
    UserAlertSpy.sent.clear
    visit(capital_call_path(@call))
    within("#capital_call_#{@call.id}_actions") { click_on("Actions") }
    click_on("Send Notification")
    expect(page).to have_css("#ruleValidationModal.show")
    within("#ruleValidationModal.show") do
      yield if block_given?
      click_on("Confirm & Save")
    end
    expect(page).to have_no_css("#ruleValidationModal.show")
  end
end
World(UsSpvCallWorld)

Given("an approved call of {string} with {string}, {string} and {string}") do |fund, *names|
  us_call(fund, names)
end

Given("a call of {string} created as paid with {string}, {string} and {string}") do |fund, *names|
  us_call(fund, names, generate_remittances_verified: true)
end

When("I send the notices of the call, warned that {string} is Blocked") do |name|
  us_send_notices { expect(page).to have_content("#{name} will NOT be notified: Blocked for this SPV") }
end

When("I send the notices of the call") do
  us_send_notices { expect(page).to have_no_content("Blocked for this SPV") }
end

When("the call's reminder is sent") do
  # The button posts here; its confirm popup is not what is under test
  browser_submit(:post, reminder_capital_call_path(@call))
  expect(page).to have_content("Reminder sent for capital call")
end

Then("the call notice went to {string}") do |names|
  wanted = names.split(", ")
  eventually do
    told = Noticed::Notification.where(type: "CapitalRemittanceNotifier::Notification").map(&:recipient_id).uniq
    expect(told).to match_array(wanted.map { |name| us_logins.fetch(name).id })
    # Marked just after the notice is made
    expect(us_kycs.keys.select { |name| us_remittance(name).notification_sent }).to match_array(wanted)
  end
end

Then("the remittance of {string} says it cannot be sent because the investor is Blocked") do |name|
  visit(capital_remittance_path(us_remittance(name)))
  click_on("Actions")
  reason = find(".dropdown-item.disabled", text: "Send Call Notification")["data-bs-title"]
  reason ||= find(".dropdown-item.disabled", text: "Send Call Notification")["data-bs-original-title"]
  expect(reason).to include("the investor is Blocked for this SPV")
end

When("I record a payment from {string}") do |name|
  visit(capital_remittance_path(us_remittance(name)))
  click_on("New Payment")
  fill_in("capital_remittance_payment_folio_amount", with: 10_000)
  click_on("Save")
end

Then("the payment is refused because {string}") do |reason|
  expect(page).to have_content("Payment not recorded: #{reason}")
  expect(CapitalRemittancePayment.count).to eq(0)
end

Then("the payment from {string} is recorded") do |name|
  expect(page).to have_content("Capital remittance payment was successfully")
  expect(CapitalRemittancePayment.where(capital_remittance_id: us_remittance(name).id).count).to eq(1)
end

Then("{string} and {string} are paid and {string} is pending with no payment") do |first, second, blocked|
  rows = [first, second, blocked].map { |name| us_remittance(name) }
  expect(rows.map(&:status)).to eq(%w[Paid Paid Pending])
  expect(rows.map { |row| row.capital_remittance_payments.count }).to eq([1, 1, 0])
  expect(rows.last.verified).to be(false)
end

# ── India-site members and firms without SPVs (E26, E27) ──

Given("the firm has the SPV feature") do
  @entity.permissions.set(:enable_spv)
  @entity.save!
end

Given("the firm's SPV feature is switched off") do
  @entity.permissions.unset(:enable_spv)
  @entity.save!
end

When("I set the residence of {string} to {string}, {string} on the India KYC form") do |name, country, state|
  visit(edit_investor_kyc_path(us_kyc(name)))
  expect(page).to have_css("#individual_kyc_PAN", visible: :all)
  expect(page).to have_no_css("[name*='[tax_id]']", visible: :all)
  select(country, from: "individual_kyc_country_code")
  select(state, from: "individual_kyc_us_state_code")
  click_on("Next")
  click_on("Next")
  click_on("Save")
  expect(page).to have_content(KYC_SAVE_RESULT)
end

Then("the India KYC page of {string} shows {string}, the eligibility card and no US tax ID") do |name, state|
  visit(investor_kyc_path(us_kyc(name)))
  expect(find("#kyc_residence")).to have_content("United States")
  expect(page).to have_content(state)
  expect(page).to have_content(us_kyc(name).PAN)
  [/\bSSN\b/, /\bEIN\b/].each { |word| expect(page).to have_no_content(word) }
  expect(page).to have_css("#eligibility_card")
end

# E41 — the field name every KYC save used before the US SPV work
When("the KYC of {string} is saved with the PAN {string}") do |name, number|
  browser_submit(:patch, investor_kyc_path(us_kyc(name)), individual_kyc: { PAN: number })
  eventually { expect(us_kyc(name).PAN).to eq(number) }
end

# E40 — a US investor who is only in ordinary funds: the tax ID, and no country or state anywhere
Then("the US KYC form and page of {string} have the tax ID and no country or state") do |name|
  kyc = us_kyc(name)
  visit(edit_investor_kyc_path(kyc))
  expect(page).to have_css("#individual_kyc_tax_id", visible: :all)
  expect(page).to have_no_css("[name*='country_code'], [name*='us_state_code']", visible: :all)
  click_on("Next")
  click_on("Next")
  click_on("Save")
  expect(page).to have_content(KYC_SAVE_RESULT)
  visit(investor_kyc_path(kyc))
  expect(page).to have_content(kyc.PAN)
  expect(page).to have_no_css("#kyc_residence")
end

Given("{string} has committed ${int} to the ordinary fund {string}") do |name, amount, fund_name|
  fund = FactoryBot.create(:fund, entity: @entity, name: fund_name, currency: "USD", unit_types: "Member")
  us_commit(name, amount, fund:)
end

When("the investor {string} opens their KYC form") do |name|
  # Still being filled in: a submitted KYC is locked for the investor
  us_kyc(name).update_columns(submission_status: "draft_saved", completed_by_investor: false)
  sr_sign_in(us_logins.fetch(name))
  visit(edit_investor_kyc_path(us_kyc(name)))
end

Then("the KYC form asks for the tax ID and not for a country or state") do
  expect(page).to have_css("#individual_kyc_tax_id", visible: :all)
  expect(page).to have_no_css("[name*='country_code'], [name*='us_state_code']", visible: :all)
end

Then("the KYC form asks for the tax ID, and the country is compulsory") do
  expect(page).to have_css("#individual_kyc_tax_id", visible: :all)
  expect(page).to have_css("select[name*='country_code'][required]", visible: :all)
end

# The headings of the KYC Excel and of the blank KYC sheet
Then("the KYC Excel and blank sheet {word} country and state columns") do |have|
  step 'I download the "IndividualKyc" xlsx export'
  columns = @export_sheet.row(1).map(&:to_s).grep(/Residence/)
  blank = ImportInvestorKyc.template_headers(@entity.id).grep(/Residence/)
  expected = have == "have" ? ImportInvestorKyc::RESIDENCY_HEADERS : []
  expect([columns, blank]).to eq([expected, expected])
end

When("the firm has no SPV") do
  Fund.where(entity_id: @entity.id).update_all(vehicle_type: nil, market: nil)
end

Then("the KYC page of {string} has the eligibility card") do |name|
  visit(investor_kyc_path(us_kyc(name)))
  expect(page).to have_css("#eligibility_card")
end

Then("the KYC page of {string} has no eligibility card") do |name|
  visit(investor_kyc_path(us_kyc(name)))
  expect(page).to have_content(name)
  expect(page).to have_no_css("#eligibility_card")
end
