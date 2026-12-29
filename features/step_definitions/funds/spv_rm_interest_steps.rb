# Steps for features/funds/spv/spv_rm_interest.feature. The firm, the opportunity (@io) and the LPs (@lps) come from
# spv_steps.rb; ma_edit_row and ma_eoi from eoi_manual_allocation_steps.rb.

CLIENT_EMAIL = "client@example.com".freeze

Given("I also have the Approver role") do
  @admin.add_role(:approver)
end

Given("a relationship manager's unapproved interest for {string}, allocated {int}, with a KYC they hold") do |client, allocated|
  spv_lp("Bridge Advisors")
  @lps["Bridge Advisors"][:user].add_role(:rm)
  @rm_kyc = spv_kyc("Bridge Advisors")
  @rm_eoi = spv_eoi("Bridge Advisors", 50_000, allocated, approved: false)
  @rm_eoi.update_columns(investor_name: client, investor_email: CLIENT_EMAIL, investor_kyc_id: @rm_kyc.id)
end

Given("the interest names the KYC of {string} instead") do |name|
  @rm_kyc = spv_kyc(name)
  @rm_eoi.update_columns(investor_kyc_id: @rm_kyc.id)
end

Given("{string} is already an investor and the interest names their own KYC") do |name|
  @rm_kyc = spv_kyc(name)
  @lps[name][:investor].update_columns(primary_email: CLIENT_EMAIL)
  @rm_eoi.update_columns(investor_kyc_id: @rm_kyc.id)
end

Given("my firm already has an investor {string} with another email") do |name|
  spv_lp(name)
end

# The Approve / Unapprove button of the interest's row in the list
def rm_press(button)
  visit(expression_of_interests_path(investment_opportunity_id: @io.id))
  within("#expression_of_interest_#{@rm_eoi.id}") do
    click_button("Actions")
    click_button(button)
  end
  within("#confirmModal") { click_button(button) }
end

When("I try to approve the interest for {string} with the Approve button") do |_client|
  rm_press("Approve")
end

When("I try to approve the interest for {string} under View Allocations") do |_client|
  ma_edit_row("Bridge Advisors") { check(ma_field("Bridge Advisors", "approved")) }
end

When(/^I approve the interest for "([^"]*)" (with the Approve button|under View Allocations)$/) do |client, where|
  step %(I try to approve the interest for "#{client}" #{where})
  eventually { expect(@rm_eoi.reload.approved).to be(true) }
end

When("I unapprove the relationship manager's interest") do
  rm_press("Unapprove")
  eventually { expect(@rm_eoi.reload.approved).to be(false) }
end

def rm_expect_kyc_of(name)
  # The move follows the approval's save, so it may land a moment later
  eventually { expect(InvestorKyc.find(@rm_kyc.id).investor.investor_name).to eq(name) }
  expect(InvestorKyc.find(@rm_kyc.id).investor_name).to eq(name)
end

Then("the KYC belongs to {string}") do |name|
  rm_expect_kyc_of(name)
end

Then("the KYC belongs to {string} and the move is in its audit trail") do |name|
  rm_expect_kyc_of(name)
  kyc = InvestorKyc.find(@rm_kyc.id)
  move = kyc.audits.reorder(:id).last
  expect(move.audited_changes["investor_id"]).to eq([@lps["Bridge Advisors"][:investor].id, kyc.investor_id])
  expect(move.user).to eq(@admin)
end

When("the allocations are locked and I create the SPV") do
  @io.update_columns(lock_allocations: true)
  step "I create the SPV from the opportunity"
end

Then("the SPV's only commitment is of {string} with that KYC") do |name|
  commitments = CapitalCommitment.where(fund_id: SpvConversion.completed.last.fund_id).to_a
  expect(commitments.map { |commitment| [commitment.investor.investor_name, commitment.investor_kyc_id] }).to eq([[name, @rm_kyc.id]])
end

Then("approving the interest is refused as {string}") do |message|
  expect(page).to have_content(message)
end

Then("the interest is not approved and the KYC belongs to {string}") do |name|
  expect(@rm_eoi.reload.approved).to be(false)
  rm_expect_kyc_of(name)
end
