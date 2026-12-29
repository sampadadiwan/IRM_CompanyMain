# Steps for features/funds/portfolio/eoi_manual_allocation.feature. The firm, the opportunity (@io) and the LPs
# (@lps) come from spv_steps.rb; sr_sign_in from security_c4_c7_h16_l10_steps.rb.

def ma_eoi(name)
  ExpressionOfInterest.find_by!(investment_opportunity_id: @io.id, investor_id: @lps[name][:investor].id)
end

# Saved, not update_columns: the approved total the allocation divides by is a counter
Given("approved interests of {int} from Harbor, {int} from Lena and {int} from Cedar") do |harbor, lena, cedar|
  { "Harbor" => harbor, "Lena" => lena, "Cedar" => cedar }.each do |name, amount|
    spv_eoi(name, amount, 0, approved: false).update!(approved: true)
  end
  @admin.add_role(:approver)
  expect(@io.reload.eoi_amount_cents).to eq((harbor + lena + cedar) * 100)
end

def ma_open_menu
  visit(investment_opportunity_path(@io))
  click_button("Allocation", exact: true)
  expect(page).to have_css(".dropdown-item", text: "View allocations")
end

# Each item is its name, then a line saying what it does
def ma_allocate_item
  find("button.dropdown-item", text: /\AAllocate\b/)
end

When("I ask for Allocate on the opportunity") do
  ma_open_menu
  ma_allocate_item.click
  within("#confirmModal") { click_on("Allocate") }
end

Then("the Allocate popup {string} that hand-set allocations are kept") do |says|
  ma_open_menu
  ma_allocate_item.click
  popup = find("#confirmModal", text: "The raise is shared again")
  expect(popup.has_text?(/amounts? set by hand/i, wait: 0)).to be(says == "says")
end

When("I run Allocate on the opportunity") do
  step "I ask for Allocate on the opportunity"
  expect(page).to have_content("Allocation has started in the background")
end

Then("the allocations are Harbor {float}, Lena {float} and Cedar {float}") do |harbor, lena, cedar|
  wanted = [harbor, lena, cedar].map { |amount| (amount * 100).round }
  eventually { expect(%w[Harbor Lena Cedar].map { |name| ma_eoi(name).allocation_amount_cents.to_i }).to eq(wanted) }
  expect(wanted.sum).to be <= 200_000_000
end

When("I unapprove the interest of {string}") do |name|
  visit(expression_of_interests_path(investment_opportunity_id: @io.id))
  within("#expression_of_interest_#{ma_eoi(name).id}") do
    click_button("Actions")
    click_button("Unapprove")
  end
  within("#confirmModal") { click_button("Unapprove") }
  eventually { expect(ma_eoi(name).approved).to be(false) }
end

def ma_row(name)
  find("#tf_expression_of_interest_#{ma_eoi(name).id}")
end

# The fields of the open row, each named by its interest
def ma_field(name, field)
  "#{field}_#{ma_eoi(name).id}"
end

def ma_edit_row(name)
  visit(finalize_allocation_investment_opportunity_path(@io))
  within(ma_row(name)) { click_link("Change") }
  # The open row replaces the one clicked, so it is found again
  expect(page).to have_field(ma_field(name, "allocation_amount"))
  within(ma_row(name)) do
    yield
    click_button("Save")
  end
end

When("I set the allocation of {string} to {int} by hand") do |name, amount|
  ma_edit_row(name) { fill_in(ma_field(name, "allocation_amount"), with: amount) }
  expect(ma_row(name)).to have_content("Set by hand")
end

When("I set the allocation of {string} to {int} by hand and approve it") do |name, amount|
  ma_edit_row(name) do
    fill_in(ma_field(name, "allocation_amount"), with: amount)
    check(ma_field(name, "approved"))
  end
  expect(ma_row(name)).to have_content("Set by hand")
  expect(ma_eoi(name).approved).to be(true)
end

When("I try to set the allocation of {string} to {int} by hand") do |name, amount|
  ma_edit_row(name) { fill_in(ma_field(name, "allocation_amount"), with: amount) }
end

When("I tick only Verified for {string} under View Allocations") do |name|
  ma_edit_row(name) { check(ma_field(name, "verified")) }
  eventually { expect(ma_eoi(name).verified).to be(true) }
end

Then("no allocation is shown as set by hand") do
  visit(finalize_allocation_investment_opportunity_path(@io))
  expect(page).to have_css("[id^='tf_expression_of_interest_']", count: 3)
  # In the rows: a card and a filter carry the same words
  expect(find("#allocations tbody")).to have_no_content("Set by hand")
end

Then("only {string} is shown as set by hand") do |name|
  visit(finalize_allocation_investment_opportunity_path(@io))
  expect(ma_row(name)).to have_content("Set by hand")
  expect(find("#allocations tbody")).to have_content("Set by hand", count: 1)
end

Then("{string} does not see on their interest that it was set by hand") do |name|
  visit(expression_of_interest_path(ma_eoi(name)))
  expect(page).to have_content("Set by hand")
  sr_sign_in(@lps[name][:user])
  visit(expression_of_interest_path(ma_eoi(name)))
  expect(page).to have_content("You get")
  expect(page).to have_content(/3\. Allocated/)
  # None of the firm's own words
  ["Set by hand", "Verified", "Comment"].each { |word| expect(page).to have_no_content(word) }
  sr_sign_in(@admin)
end

When("I go back to the calculated allocation for {string}") do |name|
  visit(finalize_allocation_investment_opportunity_path(@io))
  within(ma_row(name)) { click_button("Use calculated") }
  within("#confirmModal") do
    expect(page).to have_content("Nothing changes yet")
    click_on("Use calculated")
  end
  expect(page).to have_content("will be calculated the next time you run Allocate")
end

When("I resize the interest of {string} to {int}") do |name, amount|
  visit(edit_expression_of_interest_path(ma_eoi(name)))
  fill_in("expression_of_interest_amount", with: amount)
  click_on("Save")
  eventually { expect(ma_eoi(name).amount_cents.to_i).to eq(amount * 100) }
end

# The Lock Allocations item is an SPV firm's; here the lock is simply on
Given("the opportunity's allocations are locked") do
  @io.update_columns(lock_allocations: true)
end

def ma_snapshot
  ExpressionOfInterest.where(investment_opportunity_id: @io.id).order(:id).pluck(:allocation_amount_cents, :allocation_manual)
end

Then("allocating, setting and clearing are not offered and are refused") do
  before = ma_snapshot
  ma_open_menu
  # Greyed, with the reason
  expect(page).to have_css(".dropdown-item.disabled", text: "Unlock allocations first")
  visit(finalize_allocation_investment_opportunity_path(@io))
  expect(ma_row("Harbor")).to have_button("Actions")
  expect(ma_row("Harbor")).to have_no_link("Change")
  expect(ma_row("Harbor")).to have_no_button("Use calculated")

  # From a page opened before the lock
  eoi = ma_eoi("Harbor")
  [[:post, allocate_investment_opportunity_path(@io), {}],
   [:patch, allocate_expression_of_interest_path(eoi), { expression_of_interest: { allocation_amount: 1000 } }],
   [:patch, clear_manual_allocation_expression_of_interest_path(eoi), {}]].each do |verb, path, params|
    browser_submit(verb, path, **params)
    expect(page).to have_content("Allocations are locked. Unlock them on the opportunity to change them.")
  end
  # The ordinary edit cannot carry an allocation past the lock either
  browser_submit(:patch, expression_of_interest_path(eoi), expression_of_interest: { allocation_amount: 1000 })
  expect(page).to have_content("cannot be changed: allocations are locked")
  # A run queued before the lock
  InvestmentOpportunityJob.perform_now(@io.id)
  expect(ma_snapshot).to eq(before)
end

When("I unlock the allocations from the opportunity page") do
  ma_open_menu
  click_button("Unlock allocations")
  within("#lockAllocationsModal") do
    expect(page).to have_content("Nothing changes yet")
    click_button("Unlock Allocations")
  end
  expect(page).to have_content("Investment opportunity was successfully updated")
  expect(@io.reload.lock_allocations).to be(false)
end

Then("I am told that at most {int} is left of the raise") do |amount|
  expect(page).to have_content("must be at most #{Money.new(amount * 100, 'USD')}")
end

Given("the opportunity's raise is lowered to {int}") do |amount|
  @io.update_columns(fund_raise_amount_cents: amount * 100)
end

Then("I am told the allocations set by hand are more than the raise") do
  expect(page).to have_content("Allocations set by hand are more than the fund raise amount")
end

# ---------------------------------------------------------------- approving under View Allocations (H19-6, H19-7)

Given("I no longer have the Approver role") do
  @admin.remove_role(:approver)
  sr_sign_in(@admin)
end

When("I look at the row of {string} under View Allocations") do |name|
  visit(finalize_allocation_investment_opportunity_path(@io))
  within(ma_row(name)) { click_link("Change") }
  expect(page).to have_field(ma_field(name, "allocation_amount"))
end

Then("the row of {string} says approval {string}") do |name, words|
  within(ma_row(name)) do
    expect(page).to have_field(ma_field(name, "verified"))
    expect(page).to have_content(words)
    expect(page).to have_no_field(ma_field(name, "approved"))
  end
end

When("I post an approval of {string} through the allocation and the edit form") do |name|
  eoi = ma_eoi(name)
  browser_submit(:patch, allocate_expression_of_interest_path(eoi), expression_of_interest: { allocation_amount: 900_000, approved: 1 })
  browser_submit(:patch, expression_of_interest_path(eoi), expression_of_interest: { approved: 1 })
end

Then("the interest of {string} is not approved") do |name|
  expect(ma_eoi(name).approved).to be(false)
  expect(ma_eoi(name).allocation_amount_cents.to_i).to eq(90_000_000)
end

Given("a relationship manager sent an interest for {string} with the client's KYC") do |name|
  spv_lp("Bridge Advisors")
  @lps["Bridge Advisors"][:user].add_role(:rm)
  client_kyc = spv_kyc("Bridge Advisors")
  eoi = spv_eoi("Bridge Advisors", 50_000, 0, approved: false)
  eoi.update_columns(investor_name: name, investor_email: "client@example.com", investor_kyc_id: client_kyc.id)
end

When("I approve the relationship manager's interest under View Allocations") do
  ma_edit_row("Bridge Advisors") { check(ma_field("Bridge Advisors", "approved")) }
  eventually { expect(ma_eoi("Bridge Advisors").approved).to be(true) }
end

Then("{string} is an investor of the firm") do |name|
  eventually { expect(Investor.where(entity_id: @entity.id, investor_name: name, primary_email: "client@example.com").count).to eq(1) }
end
