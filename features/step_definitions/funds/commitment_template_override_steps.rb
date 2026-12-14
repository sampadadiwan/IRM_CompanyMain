# Steps for features/funds/commitments/commitment_template_override.feature - a commitment's own template with the same
# name as a fund template replaces it for that commitment, on every generation path (docs/commitment_template_overrides.md).
# Commitments come from "the fund has a commitment from {string} whose KYC is {string}" (template_kyc_verification_steps.rb).

# A fund template, uploaded as a real .docx so the generator can render it
def co_fund_template(name)
  @fund.documents.templates.find_by!(name:)
end

# A commitment's own (override) template
def co_own_template(commitment, name)
  commitment.documents.templates.find_by!(name:)
end

# "Quarterly Statement (own), Annual Statement (fund)" - one label per generated document on the owner (a commitment,
# or a remittance / distribution payment of it), naming the template it was rendered from and whose template that
# was: the fund's, the folio's own, the folio's KYC's own, or someone else's; "none" when nothing was generated
def co_generated_labels(owner, commitment = owner)
  Document.not_templates.where(owner:, owner_tag: "Generated").includes(:from_template).map do |doc|
    template = doc.from_template
    whose = case [template.owner_type, template.owner_id]
            when ["Fund", commitment.fund_id] then "fund"
            when ["CapitalCommitment", commitment.id] then "own"
            when ["InvestorKyc", commitment.investor_kyc_id] then "KYC's own"
            else "someone else's"
            end
    "#{template.name} (#{whose})"
  end.sort
end

def co_expected_labels(list)
  list == "none" ? [] : list.split(",").map(&:strip).sort
end

Given("the fund has a {string} template {string} from sample {string}") do |owner_tag, name, file|
  Document.create!(entity: @fund.entity, name:, text: name, user: @user, owner: @fund, owner_tag:, template: true,
                   folder: @fund.document_folder, file: File.new("public/sample_uploads/#{file}", "r"))
end

# A template on the commitment - an override only when its name is a fund template's name (CO-E5 uses one that is not)
Given("{string}'s commitment overrides {string} with its own template from sample {string}") do |investor, name, file|
  co_commitment_template(tkv_commitment(investor), name, file)
end

Given("{string}'s commitment has its own template {string} from sample {string}") do |investor, name, file|
  co_commitment_template(tkv_commitment(investor), name, file)
end

def co_commitment_template(commitment, name, file)
  # Uploaded on the commitment under the fund template's exact name - that name match is the whole override rule.
  # Tag left blank on purpose: an override is matched by name only, whatever its tag
  Document.create!(entity_id: commitment.entity_id, name:, text: name, user: @user, owner: commitment, owner_tag: nil,
                   template: true, folder: commitment.document_folder, file: File.new("public/sample_uploads/#{file}", "r"))
end

# ── Commitment page: Actions -> Generate Investor Statement (CapitalCommitmentSoaJob for one commitment) ──

When("I generate the statement {string} from {string}'s commitment page") do |template_name, investor|
  visit(capital_commitment_path(tkv_commitment(investor)))
  find("#commitment_actions", wait: 15).click
  click_on("Generate Investor Statement")
  expect(page).to have_content("Generate Investor Statement For", wait: 15)
  # The option is the commitment's own template where it overrides one (that is what the form lists)
  select(template_name, from: "capital_commitment_template_name")
  fill_in("capital_commitment_start_date", with: Date.local_parse("01/01/2020"))
  fill_in("capital_commitment_end_date", with: Date.local_parse("31/12/2020"))
  click_on("Generate Investor Statement")
  # Jobs run inline in Cucumber: the redirect lands once generation is done
  expect(page).to have_content(/generation/i, wait: 45)
end

# CO-X1: what a crafted request does - the statement action with a template id the form never offers
When("a request generates a statement from another firm's template {string} for {string}'s commitment") do |template_name, investor|
  commitment = tkv_commitment(investor)
  foreign = Document.templates.where.not(entity_id: @fund.entity_id).find_by!(name: template_name)
  visit(capital_commitment_path(commitment))
  fields = { "_method" => "patch", "template_id" => foreign.id, "start_date" => "2020-01-01", "end_date" => "2020-12-31",
             "for" => "Commitment" }
  page.execute_script(<<~JS, generate_soa_capital_commitment_path(commitment), fields)
    const form = document.createElement("form");
    form.method = "post";
    form.action = arguments[0];
    form.setAttribute("data-turbo", "false");
    const token = document.querySelector("meta[name='csrf-token']")?.content || "";
    for (const [n, v] of Object.entries({ ...arguments[1], authenticity_token: token })) {
      const input = document.createElement("input");
      input.type = "hidden"; input.name = n; input.value = v;
      form.appendChild(input);
    }
    document.body.appendChild(form);
    form.submit();
  JS
  expect(page).to have_content(/generation/i, wait: 45)
end

Given("another firm has a statement template {string}") do |template_name|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund")
  other_fund = FactoryBot.create(:fund, entity: other)
  Document.create!(name: template_name, owner_tag: "Investor Statement Template", template: true, owner: other_fund,
                   entity_id: other.id, user: @user,
                   file: File.new("public/sample_uploads/Commitment level Investor Statement.docx", "r"))
end

# ── Fund page: Generate -> Generate Investor Statement (allocate screen, CapitalCommitmentSoaJob for every folio) ──

When("I open the fund's Generate Investor Statement screen") do
  visit(fund_path(@fund))
  expect(page).to have_content("New Commitment", wait: 15)
  click_on("Generate")
  find("a", text: "Generate Investor Statement", visible: true, wait: 5).click
  expect(page).to have_content("Generate Investor Statements For : #{@fund.name}", wait: 15)
end

Then("the statement template list offers the fund's {string}") do |names|
  expected = names.split(",").map(&:strip)
  options = find("#fund_template_name", visible: :all).all("option", visible: :all)
  expect(options.map(&:text)).to eq(expected)
  # Each option is the FUND's template - never the first folio's override of it
  options.each { |option| expect(option.value.to_i).to eq(co_fund_template(option.text).id), option.text }
end

When("I generate commitment statements from {string} for the whole fund") do |template_name|
  steps %(When I open the fund's Generate Investor Statement screen)
  expect(page).to have_css("form[action*='allocate'] input[name='start_date']", visible: :all)
  # Hidden ISO inputs behind the locale date fields (see "we Generate Investor Statements from commitments index page")
  page.execute_script("document.querySelector(\"form[action*='allocate'] input[name='start_date']\").value = '2020-01-01'")
  page.execute_script("document.querySelector(\"form[action*='allocate'] input[name='end_date']\").value = '2020-12-31'")
  select("Commitment", from: "fund_statement_for")
  select(template_name, from: "fund_template_name")
  click_on("Submit")
  # Inline jobs: allocation + statement generation finish inside the request, before the notice
  expect(page).to have_selector("#notice", text: "Allocation of fund account entries has started", visible: :all, wait: 90)
end

# ── Fund page: Generate -> <Commitment Template> (CapitalCommitmentDocJob for every folio) ──

When("I generate {string} for every folio from the fund page") do |template_name|
  visit(fund_path(@fund))
  expect(page).to have_content("New Commitment", wait: 15)
  click_on("Generate")
  item = find(".dropdown-menu form[action*='generate_documentation'] button", text: template_name, visible: true, wait: 5)
  # The menu item is a button_to whose own <form class="deleteButton"> wrapper sits over it, so Playwright's
  # pointer click is refused ("<form> intercepts pointer events"). A DOM click still fires its
  # click->confirm#popup action, which opens the same confirm dialog a user sees
  page.execute_script("arguments[0].click()", item)
  click_on("Proceed")
  expect(page).to have_content(/generation/i, wait: 45)
end

# ── Commitment page: Actions -> Generate <Commitment Template> (CapitalCommitmentDocJob for one commitment) ──

When("I generate {string} from {string}'s commitment page") do |template_name, investor|
  steps %(When I open "#{investor}"'s commitment Actions menu)
  find(".dropdown-item", exact_text: "Generate #{template_name}", wait: 10).click
  click_on("Proceed")
  expect(page).to have_content(/generation/i, wait: 45)
end

# ── KYC-level templates (KycDocGenJob: investing-entity statements) ──

# A template on the folio's investor KYC, untagged - matched by name only
Given("{string}'s KYC has its own template {string} from sample {string}") do |investor, name, file|
  kyc = tkv_commitment(investor).investor_kyc
  Document.create!(entity_id: kyc.entity_id, name:, text: name, user: @user, owner: kyc, owner_tag: nil, template: true,
                   folder: kyc.document_folder, file: File.new("public/sample_uploads/#{file}", "r"))
end

Given("{string}'s KYC template {string} is set to generate without verified KYC") do |investor, name|
  tkv_commitment(investor).investor_kyc.documents.templates.find_by!(name:).update!(require_kyc_verified: false)
end

Given("{string}'s KYC is not verified") do |investor|
  tkv_commitment(investor).investor_kyc.update_columns(verified: false, submission_status: "completed")
end

When("I generate the investing-entity statement {string} from {string}'s commitment page") do |template_name, investor|
  visit(capital_commitment_path(tkv_commitment(investor)))
  find("#commitment_actions", wait: 15).click
  click_on("Generate Investor Statement")
  expect(page).to have_content("Generate Investor Statement For", wait: 15)
  select(template_name, from: "capital_commitment_template_name")
  fill_in("capital_commitment_start_date", with: Date.local_parse("01/01/2020"))
  fill_in("capital_commitment_end_date", with: Date.local_parse("31/12/2020"))
  select("Investing Entity", from: "capital_commitment_for")
  click_on("Generate Investor Statement")
  expect(page).to have_content(/generation/i, wait: 45)
end

When("I generate investing-entity statements from {string} for the whole fund") do |template_name|
  steps %(When I open the fund's Generate Investor Statement screen)
  expect(page).to have_css("form[action*='allocate'] input[name='start_date']", visible: :all)
  page.execute_script("document.querySelector(\"form[action*='allocate'] input[name='start_date']\").value = '2020-01-01'")
  page.execute_script("document.querySelector(\"form[action*='allocate'] input[name='end_date']\").value = '2020-12-31'")
  select("Investing Entity", from: "fund_statement_for")
  select(template_name, from: "fund_template_name")
  click_on("Submit")
  expect(page).to have_selector("#notice", text: "Allocation of fund account entries has started", visible: :all, wait: 90)
end

# ── Call / distribution notices ──

Given("the fund has an unapproved capital call for every folio") do
  steps %(Given there is a capital call "percentage_called=10;approved=false")
  expect(@capital_call.reload.capital_remittances.count).to eq(@fund.capital_commitments.count)
end

Given("the fund has an unapproved distribution for every folio") do
  steps %(Given there is a capital distribution "title=Q3 2026 Exit Proceeds;income_cents=300000000;approved=false")
  expect(@capital_distribution.reload.capital_distribution_payments.count).to eq(@fund.capital_commitments.count)
end

When("I generate the call notices from the capital call page") do
  visit(capital_call_path(@capital_call))
  find("button.dropdown-toggle", text: "Actions", match: :first, wait: 15).click
  item = find("#capital_call_generate_docs_btn", visible: true, wait: 5)
  # button_to inside its own <form class="deleteButton">: a DOM click fires click->confirm#popup (see the fund page step)
  page.execute_script("arguments[0].click()", item)
  click_on("Proceed")
  expect(page).to have_content(/generation/i, wait: 45)
end

# CO-H5: no screen sends a picked template to the notice jobs today (the call / distribution pages generate from every
# notice template), so the picked-id branch is driven at the job, as the screens would call it
When("the call notices are generated from the picked fund template {string}") do |name|
  tkv_run(CapitalRemittanceDocJob, @capital_call.id, nil, @user.id, template_id: co_fund_template(name).id)
end

When("the distribution notices are generated from the picked fund template {string}") do |name|
  tkv_run(CapitalDistributionPaymentDocJob, @capital_distribution.id, nil, @user.id, template_id: co_fund_template(name).id)
end

When("the call notices are generated from another firm's template {string}") do |name|
  foreign = Document.templates.where.not(entity_id: @fund.entity_id).find_by!(name:)
  tkv_run(CapitalRemittanceDocJob, @capital_call.id, nil, @user.id, template_id: foreign.id)
end

Given("another firm has a call template {string}") do |name|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund")
  other_fund = FactoryBot.create(:fund, entity: other)
  Document.create!(name:, owner_tag: "Call Template", template: true, owner: other_fund, entity_id: other.id, user: @user,
                   file: File.new("public/sample_uploads/Drawdown notice format.docx", "r"))
end

Then("{string}'s call notice comes from {string}") do |investor, list|
  commitment = tkv_commitment(investor)
  remittance = @capital_call.capital_remittances.find_by!(capital_commitment_id: commitment.id)
  eventually(timeout: 20) { expect(co_generated_labels(remittance, commitment)).to eq(co_expected_labels(list)) }
end

Then("{string}'s distribution notice comes from {string}") do |investor, list|
  commitment = tkv_commitment(investor)
  payment = @capital_distribution.capital_distribution_payments.find_by!(capital_commitment_id: commitment.id)
  eventually(timeout: 20) { expect(co_generated_labels(payment, commitment)).to eq(co_expected_labels(list)) }
end

# ── Assertions ──

Then("{string}'s commitment has generated documents from {string}") do |investor, list|
  commitment = tkv_commitment(investor)
  eventually(timeout: 20) do
    expect(co_generated_labels(commitment)).to eq(co_expected_labels(list))
  end
end

# An untagged KYC template standing in for a statement template is still generated as a statement (Document#stands_in_for):
# dated as of the period end. A non-statement upload would have no as_of
Then("{string}'s generated statement is filed as a statement as of {string}") do |investor, date|
  doc = Document.not_templates.where(owner: tkv_commitment(investor), owner_tag: "Generated").sole
  expect(doc.as_of).to eq(Date.parse(date))
end

Then("{string}'s commitment has no generated documents") do |investor|
  expect(co_generated_labels(tkv_commitment(investor))).to eq([])
end
