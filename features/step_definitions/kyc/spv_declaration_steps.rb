# frozen_string_literal: true

# Steps for features/kyc/spv_declaration_settings.feature and the declaration scenarios of
# features/security/us_spv_eligibility.feature (openspec/changes/us-spv-investor-onboarding, business-rules section 5).
# us_*: us_spv_eligibility_steps.rb; sr_sign_in: security_c4_c7_h16_l10_steps.rb; browser_submit: support/browser_request_helpers.rb.
module SpvDeclarationWorld
  # The standard settings as the editor form posts them, for requests the screen would not make
  def sd_form(months: 12)
    wording = DeclarationWording.default
    { intro: "Posted words", valid_months: months, reuse: "1",
      questions: DeclarationWording::QUESTIONS.index_with { |key| wording.question(key) },
      choices: DeclarationWording::LISTS.keys.index_with do |list|
        wording.choices(list).each_with_index.to_h { |choice, index| [index.to_s, { text: choice["text"], meaning: choice["meaning"], offered: "1" }] }
      end }
  end

  # Settings already in place before the story starts
  def sd_seed(fund, intro: "", checkboxes: [], hide: nil)
    form = sd_form.merge(intro:)
    form[:choices]["individual"].each_value { |row| row[:offered] = "0" if row[:meaning] == hide }
    form[:checkboxes] = checkboxes.each_with_index.to_h { |text, index| [index.to_s, { text:, required: "1" }] }
    us_fund(fund).spv_setting.update!(declaration_terms: DeclarationWording.from_form(form))
  end

  def sd_open_settings(name)
    visit(fund_path(us_fund(name)))
    spv_open_fund_details
    within("#spv_details") { click_on("Edit declaration") }
    expect(page).to have_css("#declaration_terms_form")
  end

  def sd_save
    click_on("Save")
    within("#declarationTermsModal.show") { click_on("Save changes") }
  end

  def sd_settings(name)
    sd_open_settings(name)
    yield
    sd_save
    expect(page).to have_content("Declaration settings were successfully updated.")
  end

  def sd_add_statement(text, required:)
    click_on("Add a statement")
    row = all("#declaration_checkboxes .checkbox-row").last
    row.find("textarea").set(text)
    row.find("select").select(required ? "Required: holds signing and calls until ticked" : "Optional: holds nothing")
  end

  def sd_row(fund)
    find("#kyc_spvs tr", text: fund)
  end

  def sd_open_statements(name, fund)
    visit(investor_kyc_path(us_kyc(name)))
    within(sd_row(fund)) { find("a", text: /(Tick|View) statements/).click }
    expect(page).to have_content("Statements for #{fund}")
  end
end
World(SpvDeclarationWorld)

# ── settings already there ────────────────────────────────────────────────────

Given("the SPV {string} has the statement {string}") do |fund, text|
  sd_seed(fund, intro: text)
end

Given("the SPV {string} has the required checkbox {string}") do |fund, text|
  sd_seed(fund, checkboxes: [text])
end

Given("the SPV {string} hides the choice {string}") do |fund, meaning|
  sd_seed(fund, hide: meaning)
end

Given("both {string} and {string} have the statement {string} and the required checkbox {string}") do |first, second, statement, box|
  [first, second].each { |fund| sd_seed(fund, intro: statement, checkboxes: [box]) }
end

Given("the SPV {string} has the required checkbox {string} already ticked by {string}") do |fund, text, name|
  sd_seed(fund, checkboxes: [text])
  SpvAcknowledgement.answer(fund: us_fund(fund), investor_kyc: us_kyc(name), user: us_logins.fetch(name),
                            checkboxes: us_fund(fund).spv_setting.declaration_wording.checkboxes, ticked: [DeclarationWording.text_digest(text)])
end

Given("the investor {string} has an accepted declaration given for {string}") do |name, fund|
  us_declare(name, fund: us_fund(fund))
end

Given("the investor {string} disclosed a disqualifying event in a newer declaration for {string}") do |name, fund|
  us_declare(name, status: "pending_review", disqualifying_event: true, fund: us_fund(fund))
end

Given("the declarations of {string} are from before wording was kept") do |name|
  us_kyc(name).investor_eligibility_declarations.update_all(wording: nil, wording_digest: nil, accredited_choice: nil, qp_choice: nil, valid_months: nil)
end

Given("the investor {string} has a declaration accepted {int} months and {int} days ago") do |name, months, days|
  accepted = months.months.ago - days.days
  us_declare(name, valid_until: accepted.to_date + 12.months, reviewed_at: accepted)
end

# ── the settings screen ───────────────────────────────────────────────────────

When("I change the declaration of the SPV {string} to:") do |name, table|
  words = table.rows_hash
  sd_settings(name) do
    fill_in("declaration_intro", with: words["statement"]) if words["statement"]
    fill_in("choice_individual_0_text", with: words["income"]) if words["income"]
    fill_in("declaration_valid_months", with: words["months"]) if words["months"]
  end
end

When("I save the declaration of the SPV {string} unchanged") do |name|
  sd_settings(name) { expect(page).to have_css("#lawyer_review") }
end

When("I switch off reuse for the SPV {string}") do |name|
  sd_settings(name) { find("#declaration_reuse", visible: :all).find(:xpath, "..").click }
end

When("I add the required statement {string} and the optional {string} to {string}") do |required, optional, name|
  sd_settings(name) do
    sd_add_statement(required, required: true)
    sd_add_statement(optional, required: false)
  end
end

When("I change the statement {string} of {string} to {string}") do |old, name, new|
  sd_settings(name) do
    expect(find_by_id("checkbox_0_text").value).to eq(old)
    fill_in("checkbox_0_text", with: new)
  end
end

When("I hide {string} and add {string} meaning {string} on the SPV {string}") do |hidden, text, meaning, name|
  sd_settings(name) do
    index = DeclarationWording::LISTS["individual"].index(hidden)
    find("#choice_individual_#{index}_offered", visible: :all).find(:xpath, "..").click
    within("#declaration_choices_individual") { click_on("Add a choice") }
    row = all("#declaration_choices_individual .choice-row").last
    row.find("textarea").set(text)
    row.find("select").select(meaning)
  end
end

When("I hide every choice for people on the SPV {string}") do |name|
  sd_open_settings(name)
  all("#declaration_choices_individual .ios-toggle").each(&:click)
  sd_save
end

When("I change the declaration of the template {string} to the statement {string}") do |name, text|
  visit(spv_templates_path)
  within(find("tr", text: name)) { click_on("Declaration") }
  fill_in("declaration_intro", with: text)
  click_on("Save")
  expect(page).to have_content("Declaration settings were successfully updated.")
end

When("I post declaration settings without {string} for {string}") do |_none, name|
  form = sd_form
  form[:choices]["individual"].reject! { |_, row| row[:meaning] == "none" }
  browser_submit(:patch, spv_declaration_path(us_fund(name)), declaration: form)
  expect(page).to have_content('People: "None of these" must always be offered')
end

When("I post declaration settings lasting {int} months for {string}") do |months, name|
  visit(root_path)
  browser_submit(:patch, spv_declaration_path(us_fund(name)), declaration: sd_form(months:))
  expect(page).to have_content("must be from 1 to 60")
end

Then("the declaration settings are refused with {string}") do |message|
  expect(page).to have_css(".alert-danger", text: message)
  # The popup is gone with the page it was on
  expect(page).to have_no_css(".modal-backdrop")
end

Then("the declaration settings of {string} read {string}") do |name, summary|
  visit(fund_path(us_fund(name)))
  spv_open_fund_details
  expect(find("#spv_declaration_terms")).to have_content(summary)
end

Then("the declaration screen of {string} shows the statement {string}") do |name, text|
  # The creation may still be on its way
  eventually { expect(Fund.find_by(entity_id: @entity.id, name:)).to be_present }
  sd_open_settings(name)
  expect(find_by_id("declaration_intro").value).to eq(text)
end

Then("the SPV {string} still has the standard wording") do |name|
  setting = us_fund(name).spv_setting
  expect([setting.declaration_terms, setting.declaration_valid_months]).to eq([nil, 12])
end

Then("there are no declaration settings for {string}") do |name|
  visit(fund_path(us_fund(name)))
  expect(page).to have_content(name)
  expect(page).to have_no_css("#spv_declaration_terms", visible: :all)
  visit(edit_spv_declaration_path(us_fund(name)))
  expect(page).to have_no_css("#declaration_terms_form")
  expect(page).to have_text(/Access Denied/i)
end

# ── the investor ──────────────────────────────────────────────────────────────

When("the investor {string} answers the declaration of {string} with {string}") do |name, fund, choice|
  sr_sign_in(us_logins.fetch(name))
  visit(investor_kyc_path(us_kyc(name)))
  within(sd_row(fund)) { click_on("Complete declaration") }
  select("United States", from: "investor_eligibility_declaration_country_code")
  select("New York", from: "investor_eligibility_declaration_us_state_code")
  choose(choice)
  click_on("Save")
  expect(page).to have_content("Sent to the fund for review")
end

When("the investor {string} opens the declaration of {string}, which then gets the statement {string}") do |name, fund, text|
  sr_sign_in(us_logins.fetch(name))
  visit(new_investor_kyc_eligibility_declaration_path(us_kyc(name), fund_id: us_fund(fund).id))
  expect(page).to have_css("#new_investor_eligibility_declaration")
  sd_seed(fund, intro: text)
end

When("the open declaration is sent") do
  select("United States", from: "investor_eligibility_declaration_country_code")
  select("New York", from: "investor_eligibility_declaration_us_state_code")
  choose("investor_eligibility_declaration_accredited_basis_income")
  click_on("Save")
end

Then("the page asks to read {string} again and nothing is recorded for {string}") do |text, name|
  expect(page).to have_css(".alert-danger", text: "The fund changed the wording while you were answering")
  expect(find("#declaration_statement")).to have_content(text)
  expect(us_kyc(name).investor_eligibility_declarations.count).to eq(0)
end

Then("{string} has 1 declaration with the statement {string}") do |name, text|
  expect(page).to have_content("Sent to the fund for review")
  expect(us_kyc(name).investor_eligibility_declarations.map { |row| row.wording["intro"] }).to eq([text])
end

Then("{string} has 0 declarations") do |name|
  expect(us_kyc(name).investor_eligibility_declarations.count).to eq(0)
end

When("the investor {string} ticks {string} for {string}") do |name, text, fund|
  sr_sign_in(us_logins.fetch(name))
  sd_open_statements(name, fund)
  check(text)
  click_on("Save")
  expect(page).to have_content("Your answers for #{fund} are saved.")
end

When("the investor {string} sends the statements of {string} with nothing ticked") do |name, fund|
  sr_sign_in(us_logins.fetch(name))
  sd_open_statements(name, fund)
  # The browser would stop an empty required box; the server must too
  page.execute_script("document.getElementById('statements_form').noValidate = true")
  click_on("Save")
end

Then("the statements are refused with {string}") do |message|
  expect(page).to have_css(".alert-danger", text: message)
  expect(SpvAcknowledgement.count).to eq(0)
end

Then("the KYC of {string} says {string} for {string}") do |name, step, fund|
  visit(investor_kyc_path(us_kyc(name)))
  expect(sd_row(fund)).to have_content(step)
end

Then("the statements of {string} for {string} are kept as {string} agreed and {string} not ticked") do |name, fund, agreed, declined|
  sd_open_statements(name, fund)
  user = us_logins.fetch(name)
  expect(find("#statement_answers tr", text: agreed)).to have_content("Agreed")
  expect(find("#statement_answers tr", text: agreed)).to have_content(user.full_name)
  expect(find("#statement_answers tr", text: declined)).to have_content("Not ticked")
  rows = SpvAcknowledgement.where(investor_kyc_id: us_kyc(name).id, fund_id: us_fund(fund).id).order(:id)
  expect(rows.map { |row| [row.text, row.agreed, row.required, row.answered_by_id] }).to eq([[agreed, true, true, user.id], [declined, false, false, user.id]])
end

Then("the statements page of {string} for {string} lists {string} as agreed") do |name, fund, text|
  sd_open_statements(name, fund)
  expect(find("#statement_answers tr", text:)).to have_content("Agreed")
end

# ── reading and deciding ──────────────────────────────────────────────────────

When("I am back as the fund") do
  sr_sign_in(@user)
end

When("I am back as the fund and accept the declaration of {string}") do |name|
  sr_sign_in(@user)
  step %(I accept the declaration of "#{name}")
  expect(page).to have_content("Declaration accepted.")
end

Then("the declaration of {string} means {string} and is valid for {int} months") do |name, meaning, months|
  declaration = us_kyc(name).investor_eligibility_declarations.last
  expect([declaration.accredited_basis, declaration.valid_until]).to eq([meaning, Date.current + months.months])
end

def sd_open_wording(name)
  visit(investor_kyc_path(us_kyc(name)))
  within("#eligibility_declarations tbody") { first(:link, "View").click }
  expect(page).to have_css("#declaration_wording")
end

Then("the declaration page of {string} shows the statement and the choice {string}") do |name, choice|
  sd_open_wording(name)
  # Shown as typed: markup in the firm's words is text, never HTML
  expect(find("#declaration_statement")).to have_content('I have read the Northstar terms & "risks" <b>twice</b>.')
  expect(page).to have_css("#declaration_wording .chosen", text: choice)
end

Then("the declaration page of {string} shows the choice {string}") do |name, choice|
  sd_open_wording(name)
  expect(page).to have_css("#declaration_wording .chosen", text: choice)
end

Then("the declaration page of {string} does not mention {string}") do |name, text|
  sd_open_wording(name)
  expect(page).to have_no_content(text)
end

Then("the KYC page of {string} says a declaration comes with a commitment") do |name|
  visit(investor_kyc_path(us_kyc(name)))
  expect(find("#no_declaration")).to have_content("You can complete one here once this KYC has a commitment in an SPV")
  expect(page).to have_no_css("#new_declaration_btn")
end

Then("the KYC page of {string} offers the declaration") do |name|
  visit(investor_kyc_path(us_kyc(name)))
  expect(page).to have_css("#new_declaration_btn", text: "Complete declaration")
end

# ── requests the screens do not offer ─────────────────────────────────────────

When("I post a declaration for {string} in {string} with the choice {string}") do |name, fund, choice|
  # The fingerprint is the right one: only the choice is not on offer
  digest = us_fund(fund).spv_setting.declaration_wording.digest_for("individual")
  browser_submit(:post, investor_kyc_eligibility_declarations_path(us_kyc(name)), fund_id: us_fund(fund).id, wording_digest: digest,
                                                                                  investor_eligibility_declaration: { accredited_basis: choice, country_code: "US", us_state_code: "NY" })
  expect(page).to have_css(".alert-danger", text: "must be chosen")
end

When("the investor {string} opens the declaration and the statements of {string}") do |name, fund|
  sr_sign_in(us_logins.fetch(name))
  @sd_pages = [new_investor_kyc_eligibility_declaration_path(us_kyc(name), fund_id: us_fund(fund).id),
               investor_kyc_spv_statements_path(us_kyc(name), us_fund(fund))].map do |path|
    visit(path)
    expect(page).to have_css("body")
    page.html
  end
end

Then("neither is shown") do
  @sd_pages.each { |html| expect(html).not_to include("new_investor_eligibility_declaration", "statements_form") }
end

def sd_try_settings(user, fund)
  sr_sign_in(user)
  visit(edit_spv_declaration_path(us_fund(fund)))
  expect(page).to have_no_css("#declaration_terms_form")
  browser_submit(:patch, spv_declaration_path(us_fund(fund)), declaration: sd_form(months: 6))
end

When("the user of another firm opens and posts the declaration settings of {string}") do |fund|
  sd_try_settings(@other_firm_user, fund)
end

When("an employee who is not an admin opens and posts the declaration settings of {string}") do |fund|
  employee = FactoryBot.create(:user, entity: @entity)
  employee.remove_role(:company_admin)
  employee.add_role(:employee)
  employee.update_columns(curr_role: "employee")
  sd_try_settings(employee, fund)
end

When("the investor {string} opens and posts the declaration settings of {string}") do |name, fund|
  sd_try_settings(us_logins.fetch(name), fund)
end

When("I open the statements of {string} for {string} and post them ticked") do |name, fund|
  sd_open_statements(name, fund)
  expect(page).to have_content("Only the investor can tick these")
  shown = find("#statements_form input[name=shown]", visible: :all).value
  digest = find("#statements_form input[name='ticked[]']", visible: :all).value
  browser_submit(:post, investor_kyc_spv_statements_path(us_kyc(name), us_fund(fund)), shown:, ticked: [digest])
end

Then("no statement is answered") do
  expect(page).to have_css("body")
  expect(SpvAcknowledgement.count).to eq(0)
end
