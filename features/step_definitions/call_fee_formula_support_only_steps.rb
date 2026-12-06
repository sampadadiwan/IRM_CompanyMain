# EV1 — formula call fees are changed by CapHive support only (docs/security/eval_entry_points_fixes.md#ev1).
# Screen steps for features/security/call_fee_formula_support_only.feature; the JSON PATCH / delete steps are the
# shared bearer-token steps (api_json_steps.rb) plus the setup and assertions below.
#
# Reused from elsewhere:
#   capital_call_exclusions_steps.rb — "I open the edit form of the call" (edit page, Classic Form)
#   validation_rules.rb              — "I see {string}"

module CallFeeFormulaSupportOnlyHelpers
  # A fee line on the current call. The fund gets an account entry of the same name first: the edit form's
  # Name box only offers names of the fund's Fee/Expense entries, so without one the form would post a blank name
  def ev1_fee!(name, notes:, formula:)
    FactoryBot.create(:account_entry, entity: @fund.entity, fund: @fund, name:, entry_type: "Expense",
                                      reporting_date: Time.zone.today, amount: 0, cumulative: false)
    fee = CallFee.create!(entity: @fund.entity, fund: @fund, capital_call: @capital_call, name:, notes:, formula:,
                          start_date: Time.zone.today - 1.year, end_date: Time.zone.today, fee_type: "Other Fees")
    # The JSON scenarios address the fees as {formula_fee} / {normal_fee}
    api_ids[formula ? :formula_fee : :normal_fee] = fee.id
    fee
  end

  # The fee's row on the edit form: the row whose Name box has the fee's name selected
  def ev1_fee_row(name)
    rows = all("#form_call_fee .nested-fields")
    rows.find { |row| row.find("select#fee_name").value == name } || raise("no fee row named #{name}")
  end

  def ev1_fee(name)
    @capital_call.call_fees.find_by!(name:)
  end
end
World(CallFeeFormulaSupportOnlyHelpers)

Given("the call has a formula fee {string} with the formula {string}") do |name, formula|
  ev1_fee!(name, notes: formula, formula: true)
end

Given("the call has a normal fee {string} with the notes {string}") do |name, notes|
  ev1_fee!(name, notes:, formula: false)
end

# EV1-X1 — the stored formula as text, with the support-only hint, and no input that would post it back
Then("the fee {string} shows {string} read-only, marked {string}") do |name, formula, hint|
  within(ev1_fee_row(name)) do
    expect(page).to have_css("#fee_notes_locked", text: formula)
    expect(page).to have_content(hint)
  end
end

Then("the fee {string} has no Notes box") do |name|
  within(ev1_fee_row(name)) { expect(page).to have_no_field("fee_notes") }
end

# EV1-X3 — the remove link of a row (cocoon's link_to_remove_association)
Then("the fee {string} has no delete button") do |name|
  within(ev1_fee_row(name)) { expect(page).to have_no_css("[aria-label='Delete fee']") }
end

Then("the fee {string} has a delete button") do |name|
  within(ev1_fee_row(name)) { expect(page).to have_css("[aria-label='Delete fee']") }
end

When("I change the notes of the fee {string} to {string}") do |name, notes|
  within(ev1_fee_row(name)) { fill_in("fee_notes", with: notes) }
end

When("I save the call form") do
  click_on("Save")
end

# EV1-H2 (API) — support signed in to the firm: support for the formula rule, company admin for the call itself
Given("{string} is a CapHive support user who administers my firm") do |name|
  api_users[name] = FactoryBot.create(:user, entity: @entity, first_name: name)
  api_users[name].add_role(:support)
  api_users[name].add_role(:company_admin)
  api_token_for!(name)
end

Then("the fee {string} has the notes {string}") do |name, notes|
  expect(ev1_fee(name).notes).to eq(notes)
end

# EV1-X2 / EV1-X3 (API) — the fee row is still there
Then("the fee {string} still exists") do |name|
  expect(@capital_call.call_fees.exists?(name:)).to be(true)
end

Then("the fee {string} is gone") do |name|
  expect(@capital_call.call_fees.exists?(name:)).to be(false)
end
