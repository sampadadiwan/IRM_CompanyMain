# SB1 — new and edited formulas must pass the allowlist in every sandbox mode.
# Scenarios: features/security/formula_sandbox_new_and_edited.feature
# Brief: docs/security/eval_entry_points_fixes.md#sb1
#
# Reused from elsewhere:
#   login.rb / common.rb   — "Im logged in as a user … for an entity …", "the user has role …"
#   fund.rb                — "there is a fund … for the entity", "the investors are added to the fund", …
#   security_c2_steps.rb   — "the formula sandbox mode is …", "the fund has a stored … formula …",
#                            "the stored formula is still …", "I validate a Calculation custom field …",
#                            "the custom field is refused by the formula sandbox with …"
#   capital_call_exclusions_steps.rb / call_fee_formula_support_only_steps.rb — the call form and fee steps
#   validation_rules.rb    — "I see …"

module FormulaSandboxNewAndEditedHelpers
  # A fund formula of the signed-in user's fund, by name
  def sb1_formula(name)
    @fund.fund_formulas.find_by!(name:)
  end

  # Opens a formula's Edit screen, lets the block change fields, saves. @fund_formula follows the formula, so
  # "the stored formula is still …" reads the row this edit touched.
  def sb1_edit_formula(name)
    @fund_formula = sb1_formula(name)
    visit(edit_fund_formula_path(@fund_formula))
    yield
    click_on("Save")
  end
end
World(FormulaSandboxNewAndEditedHelpers)

# SB1-X4 — a formula that passes the allowlist, saved through every validation
Given("the fund has a formula {string} of type {string} with {string}") do |name, rule_type, formula|
  FundFormula.create!(fund: @fund, entity_id: @fund.entity_id, name:, rule_type:, entry_type: "Expense",
                      rule_for: "accounting", enabled: true, formula:)
end

# SB1-X1 — the New Fund Formula screen, as support (only support may create formulas)
When("I create the fund formula {string} of type {string} with {string}") do |name, rule_type, formula|
  visit(new_fund_formula_path('fund_formula[fund_id]': @fund.id))
  fill_in("fund_formula_name", with: name)
  select(rule_type, from: "fund_formula_rule_type")
  fill_in("fund_formula_entry_type", with: "Expense")
  fill_in("fund_formula_formula", with: formula)
  click_on("Save")
end

Then("the fund has no formula {string}") do |name|
  expect(@fund.fund_formulas.where(name:)).not_to exist
end

# SB1-H1 — a rename leaves the text alone, so the allowlist is not consulted
When("I rename the fund formula {string} to {string}") do |name, new_name|
  sb1_edit_formula(name) { fill_in("fund_formula_name", with: new_name) }
end

# SB1-H1 / SB1-X2 — a text edit on the Edit screen
When("I change the formula of {string} to {string}") do |name, formula|
  sb1_edit_formula(name) { fill_in("fund_formula_formula", with: formula) }
end

# SB1-X3 — only the rule type changes; the text stays as stored
When("I change the rule type of {string} to {string}") do |name, rule_type|
  sb1_edit_formula(name) { select(rule_type, from: "fund_formula_rule_type") }
end

# SB1-H2 — another fund in the signed-in user's firm
Given("the firm has a second fund {string}") do |name|
  FactoryBot.create(:fund, entity_id: @fund.entity_id, name:)
end

# SB1-X4 — another firm's fund that has a formula: it must never be offered as a source
Given("another firm has the fund {string} with a formula") do |name|
  other_firm = FactoryBot.create(:entity, name: "SB1 Other Firm", entity_type: "Investment Fund", enable_funds: true)
  other_fund = FactoryBot.create(:fund, entity: other_firm, name:)
  FundFormula.create!(fund: other_fund, entity_id: other_firm.id, name: "Other Firm Count", rule_type: "GenerateAccountEntry",
                      entry_type: "Expense", rule_for: "accounting", enabled: true, formula: "PortfolioInvestment.where(fund_id: @fund.id).count")
end

# SB1-X7 — the signed-in user keeps company_admin, without support
Given("the user no longer has the role {string}") do |role|
  @user.remove_role(role.to_sym)
end

# The fund's Fund Formulas screen
When("I open the formulas of {string}") do |fund_name|
  visit(fund_formulas_path(fund_id: Fund.find_by!(name: fund_name).id))
end

# SB1-X4 — the Copy formulas button on the destination fund's Fund Formulas screen
When("I open Copy formulas for {string}") do |fund_name|
  step(%(I open the formulas of "#{fund_name}"))
  click_on("copy_formulas_button")
end

# SB1-X7 — the screen's address typed in, for a user who has no button
When("I open Copy formulas for {string} by its address") do |fund_name|
  visit(copy_formulas_form_fund_path(Fund.find_by!(name: fund_name)))
end

Then("the funds to copy from are {string}") do |names|
  expect(page).to have_select("from_fund_id", options: names.split(",").map(&:strip))
end

Then("the Fund Formulas screen has no {string} button") do |label|
  expect(page).to have_content("Fund Formulas")
  expect(page).to have_no_link(label)
  expect(page).to have_no_button(label)
end

Then("the copy screen is refused") do
  expect(page).to have_text("Access Denied").or have_text("not authorized")
  expect(page).to have_no_css("#copy_formulas_form")
end

# SB1-H2 — Fund Formulas -> Copy formulas -> choose the source -> Copy formulas -> Proceed in the popup
When("I copy the formulas of {string} into {string}") do |from_name, to_name|
  step(%(I open Copy formulas for "#{to_name}"))
  select(from_name, from: "from_fund_id")
  click_on("copy_formulas")
  # Copy formulas asks first (Immediate Actions popup)
  within("#confirmModal") { click_on("Proceed") }
end

Then("{string} has the formula {string}") do |fund_name, formula_name|
  expect(Fund.find_by!(name: fund_name).fund_formulas.where(name: formula_name)).to exist
end

# SB1-X6 — no allowlist error on the field (other validations of a bare field are not what this checks)
Then("the custom field has no formula sandbox error") do
  expect(@c2_field.errors[:meta_data].join(" ")).not_to include("uses something formulas may not use")
end
