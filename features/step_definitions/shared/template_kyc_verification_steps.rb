# Steps for features/kyc/template_kyc_verification.feature and
# features/funds/capital_calls/capital_call_journey_kyc_template.feature
# (openspec/changes/archive/2026-11-28-template-kyc-verification-toggle/design.md#worked-examples)

# A template document on the owner (the fund by default), filled from one of public/sample_uploads' .docx files
def tkv_template(name, owner_tag:, file:, owner: @fund, template: true)
  Document.create!(entity: owner.entity, name:, text: name, user: @user, owner:, owner_tag:, template:,
                   folder: owner.document_folder, file: File.new("public/sample_uploads/#{file}.docx", "r"))
end

def tkv_document(name)
  Document.find_by!(name:)
end

Given("the fund has a non-template document {string} from {string}") do |name, file|
  tkv_template(name, owner_tag: nil, file:, template: false)
end

Given("the template {string} is set to generate without verified KYC") do |name|
  tkv_document(name).update!(require_kyc_verified: false)
end

When("I open the edit form of the document {string}") do |name|
  visit(edit_document_path(tkv_document(name)))
  expect(page).to have_button("Save", wait: 15)
end

Then("the KYC verification toggle is ticked") do
  expect(find("#document_require_kyc_verified", visible: :all)).to be_checked
end

Then("the KYC verification toggle is not shown") do
  expect(page).to have_css("#require_kyc_verified_div", visible: :hidden)
end

When("I untick the KYC verification toggle and save the document") do
  box = find("#document_require_kyc_verified", visible: :all)
  find("label.ios-toggle:has(#document_require_kyc_verified)").click if box.checked?
  click_on("Save")
  expect(page).to have_content("successfully", wait: 15)
end

# ── Generation (phase 2) ─────────────────────────────────────────────────────

# A commitment from a new investor named `name` (the investor entity's name), with a KYC of that full name that is
# "verified" or "not verified", or no KYC at all ("missing")
Given("the fund has a commitment from {string} whose KYC is {string}") do |name, state|
  steps %(Given there is an existing investor "name=#{name};entity_type=Family Office")
  commitment = FactoryBot.create(:capital_commitment, fund: @fund, investor: @investor)
  unless state == "missing"
    kyc = FactoryBot.build(:investor_kyc, entity: @fund.entity, investor: @investor, full_name: name)
    kyc.save(validate: false)
    verified = state == "verified"
    kyc.update_columns(verified:, completed_by_investor: true, submission_status: verified ? "verified" : "completed")
    commitment.update_column(:investor_kyc_id, kyc.id)
  end
  (@tkv_commitments ||= {})[name] = commitment.reload
end

def tkv_commitment(name)
  @tkv_commitments.fetch(name).reload
end

# Runs a doc-gen job in the test thread and keeps the messages it reported (the alerts / error email lines)
def tkv_run(job_class, *, **)
  job = job_class.new
  job.perform(*, **)
  @tkv_errors = Array(job.instance_variable_get(:@error_msg)).map { |e| e[:msg].to_s }
end

def tkv_generated(owner, template_name)
  Document.not_templates.where(owner:, owner_tag: "Generated", from_template_id: tkv_document(template_name).id)
end

When("documents are generated from {string} for {string}'s commitment") do |template_name, name|
  commitment = tkv_commitment(name)
  tkv_run(CapitalCommitmentDocJob, @fund.id, commitment.id, @user.id, template_id: tkv_document(template_name).id)
end

When("all documents are generated for {string}'s commitment") do |name|
  tkv_run(CapitalCommitmentDocJob, @fund.id, tkv_commitment(name).id, @user.id)
end

When("the statement {string} is generated for {string}'s commitment") do |template_name, name|
  tkv_run(CapitalCommitmentSoaJob, @fund.id, tkv_commitment(name).id, "2020-01-01", "2021-01-01", @user.id,
          template_id: tkv_document(template_name).id)
end

When("the KYC template {string} is generated for {string}'s KYC") do |template_name, name|
  kyc = tkv_commitment(name).investor_kyc
  tkv_run(KycDocGenJob, kyc.id, [tkv_document(template_name).id], "2020-01-01", "2021-01-01", @user.id,
          entity_id: kyc.entity_id)
end

When("investing-entity statements are generated from {string} for {string}'s commitment") do |template_name, name|
  KycLevelSoaGenJob.perform_now(commitment_ids: [tkv_commitment(name).id], template_id: tkv_document(template_name).id,
                                start_date: "2020-01-01", end_date: "2021-01-01", user_id: @user.id)
end

Then("{string}'s commitment has a document from {string}") do |name, template_name|
  expect(tkv_generated(tkv_commitment(name), template_name).count).to eq(1)
end

Then("{string}'s commitment has no document from {string}") do |name, template_name|
  expect(tkv_generated(tkv_commitment(name), template_name).count).to eq(0)
end

Then("{string}'s KYC has a document from {string}") do |name, template_name|
  expect(tkv_generated(tkv_commitment(name).investor_kyc, template_name).count).to eq(1)
end

Then("the generation reported {string}") do |message|
  expect(@tkv_errors).to include(message)
end

Given("{string}'s commitment has its own {string} template {string} from {string}") do |name, owner_tag, template_name, file|
  commitment = tkv_commitment(name)
  @tkv_override = Document.create!(name: template_name, owner_tag:, template: true, owner: commitment,
                                   entity_id: commitment.entity_id, user: @user,
                                   file: File.new("public/sample_uploads/#{file}", "r"))
end

Then("{string}'s commitment has no document from its own {string}") do |name, _template_name|
  expect(Document.not_templates.where(owner: tkv_commitment(name), owner_tag: "Generated",
                                      from_template_id: @tkv_override.id).count).to eq(0)
end

# A template of another firm, unticked, for the tenant guard (X3)
Given("another firm has an unticked statement template {string}") do |template_name|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund")
  other_fund = FactoryBot.create(:fund, entity: other)
  Document.create!(name: template_name, owner_tag: "Investor Statement Template", template: true, owner: other_fund,
                   entity_id: other.id, user: @user, require_kyc_verified: false,
                   file: File.new("public/sample_uploads/Commitment level Investor Statement.docx", "r"))
end

When("investing-entity statements are generated from the other firm's {string} for {string}'s commitment") do |template_name, name|
  other_template = Document.where.not(entity_id: @fund.entity_id).find_by!(name: template_name)
  KycLevelSoaGenJob.perform_now(commitment_ids: [tkv_commitment(name).id], template_id: other_template.id,
                                start_date: "2020-01-01", end_date: "2021-01-01", user_id: @user.id)
end

Then("{string}'s KYC and commitment have no generated documents") do |name|
  commitment = tkv_commitment(name)
  [commitment, commitment.investor_kyc].each do |owner|
    expect(Document.not_templates.where(owner:, owner_tag: "Generated").count).to eq(0)
  end
end

# ── Commitment Actions menu and statement form (phase 3) ────────────────────

When("I open {string}'s commitment Actions menu") do |name|
  visit(capital_commitment_path(tkv_commitment(name)))
  find("#commitment_actions", wait: 15).click
end

Then("the Actions menu shows {string}") do |entry|
  expect(page).to have_css(".dropdown-item", exact_text: entry, wait: 10)
end

Then("the Actions menu does not show {string}") do |entry|
  expect(page).to have_no_css(".dropdown-item", exact_text: entry)
end

Then("the Actions menu shows no generate entries") do
  expect(page).to have_css(".dropdown-item", text: "Add Investor Advisor", wait: 10) # menu is open
  expect(page).to have_no_css(".dropdown-item", text: /\AGenerate /)
end

When("I click Generate All Documents on {string}'s commitment") do |name|
  steps %(When I open "#{name}"'s commitment Actions menu)
  click_on("Generate All Documents")
  click_on("Proceed")
  expect(page).to have_content(/generation/i, wait: 15)
end

Then("the statement form for {string}'s commitment lists only {string}") do |name, template_name|
  visit(generate_soa_form_capital_commitment_path(tkv_commitment(name)))
  options = find("select[name='template_id']", wait: 15).all("option", visible: :all).map(&:text)
  expect(options).to eq([template_name])
end

# X2: what a crafted request does - the generate action with a template id the menu does not offer
When("a request generates {string} for {string}'s commitment, bypassing the menu") do |template_name, name|
  commitment = tkv_commitment(name)
  visit(capital_commitment_path(commitment))
  path = generate_documentation_capital_commitment_path(commitment, template_id: tkv_document(template_name).id)
  page.execute_script(<<~JS, path)
    const form = document.createElement("form");
    form.method = "post";
    form.action = arguments[0];
    form.setAttribute("data-turbo", "false");
    // No csrf meta tag in the test env (forgery protection is off there)
    const token = document.querySelector("meta[name='csrf-token']")?.content || "";
    for (const [n, v] of [["_method", "patch"], ["authenticity_token", token]]) {
      const input = document.createElement("input");
      input.type = "hidden"; input.name = n; input.value = v;
      form.appendChild(input);
    }
    document.body.appendChild(form);
    form.submit();
  JS
  # The job's error email ("we get the email with error") is what the scenario waits on; no flash is asserted here
end

# ── Capital call / distribution notices (features/funds/capital_calls/capital_call_journey_kyc_template.feature) ──

When("the call's notice job runs") do
  tkv_run(CapitalRemittanceDocJob, @capital_call.id, nil, @user.id)
end

Then("every remittance on the call has a generated notice") do
  @capital_call.capital_remittances.each do |remittance|
    expect(Document.not_templates.where(owner: remittance, owner_tag: "Generated").count).to eq(1), remittance.to_s
  end
end

When("the distribution's notice job runs") do
  tkv_run(CapitalDistributionPaymentDocJob, @capital_distribution.id, nil, @user.id)
end

Then("the payment of the investor with unverified KYC has no notice, and the others have one") do
  @capital_distribution.capital_distribution_payments.includes(capital_commitment: :investor_kyc).find_each do |payment|
    expected = payment.capital_commitment.investor_kyc.verified ? 1 : 0
    expect(Document.not_templates.where(owner: payment, owner_tag: "Generated").count).to eq(expected), payment.to_s
  end
end

Then("the document {string} shows KYC verification required {string}") do |name, value|
  visit(document_path(tkv_document(name)))
  within("#document_require_kyc_verified") do
    expect(page).to have_content(/KYC verification required/i, wait: 10) # label is CSS upper-cased
    expect(page).to have_content(value)
  end
  expect(tkv_document(name).require_kyc_verified).to eq(value == "Yes")
end

# Evergreen folio statements X12
Given("folio {string} has an unverified KYC") do |folio|
  @fund.capital_commitments.find_by!(folio_id: folio).investor_kyc.update_columns(verified: false)
end

Then("the statement form offers only the template {string}") do |template_name|
  expect(page).to have_select("statement_template", options: [template_name], visible: :all)
end
