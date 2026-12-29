# Steps for features/funds/portfolio/eoi_closing.feature. The LP (@eoi_lp_user) and their EOI (@eoi) come
# from the H19 steps (security_h8_h11_h14_h15_h19_steps.rb); sr_sign_in from security_c4_c7_h16_l10_steps.rb.

Given("the opportunity's last date is today") do
  @investment_opportunity.update_column(:last_date, Time.zone.today)
end

Given("the opportunity's last date was yesterday") do
  @investment_opportunity.update_column(:last_date, Time.zone.yesterday)
end

Given("the opportunity's EOIs have since been locked") do
  @investment_opportunity.update_column(:lock_eoi, true)
end

def eoi_new_link
  new_expression_of_interest_path('expression_of_interest[investment_opportunity_id]': @investment_opportunity.id)
end

def eoi_open_interests_tab
  sr_sign_in(@user)
  visit(investment_opportunity_path(@investment_opportunity))
  # The Interests tab opens first; its table loads into it
  expect(page).to have_css("#expression_of_interests_list [data-quick-filters]", text: "All")
end

def eoi_save_new(amount)
  fill_in("expression_of_interest_amount", with: amount)
  click_on("Save")
  expect(page).to have_content("Expression of interest was successfully created")
end

When("I lock EOIs from the opportunity page") do
  visit(investment_opportunity_path(@investment_opportunity))
  click_button("Allocation", exact: true)
  click_on("Lock interests")
  within("#confirmModal") { click_on("Lock interests") }
  expect(page).to have_content("Investment opportunity was successfully updated")
  expect(@investment_opportunity.reload.lock_eoi).to be(true)
end

When("the LP opens the opportunity page") do
  sr_sign_in(@eoi_lp_user)
  visit(investment_opportunity_path(@investment_opportunity))
  # The LP gets the preview page; wait for it so "no button" is not passing on a blank page
  expect(page).to have_content(@investment_opportunity.company_name)
end

Then("the LP is not offered Express Interest") do
  expect(page).to have_no_link("Express interest")
  expect(find("#interest_closed")).to have_content("Contact Artha if you still want to take part")
end

When("the LP sends an EOI of {int} from the Express Interest button") do |amount|
  step "the LP opens the opportunity page"
  click_link("Express interest")
  eoi_save_new(amount)
end

When("the LP opens the new EOI link of the opportunity") do
  sr_sign_in(@eoi_lp_user)
  visit(eoi_new_link)
end

Given("the LP has the new EOI form open") do
  sr_sign_in(@eoi_lp_user)
  visit(eoi_new_link)
  expect(page).to have_field("expression_of_interest_amount")
end

When("the LP saves the open EOI form") do
  fill_in("expression_of_interest_amount", with: 2_000_000)
  click_on("Save")
end

When("I add an EOI of {int} from the opportunity's Interests tab") do |amount|
  eoi_open_interests_tab
  click_on "New interest"
  select(@eoi_investor.investor_name, from: "expression_of_interest_investor_id")
  eoi_save_new(amount)
end

When("I open the opportunity's Interests tab as the firm") do
  eoi_open_interests_tab
end

Then("I am not offered New Interest") do
  # Download sits beside it, so its presence shows the tab has drawn
  expect(page).to have_link("Download")
  expect(page).to have_no_link("New interest")
end

def eoi_lp_interests_list
  sr_sign_in(@eoi_lp_user)
  visit(expression_of_interests_path(investment_opportunity_id: @investment_opportunity.id))
  expect(page).to have_link("Download")
end

Then("the LP is offered New Interest on the Interests list") do
  eoi_lp_interests_list
  expect(page).to have_link("New interest")
end

Then("the LP is not offered New Interest on the Interests list") do
  eoi_lp_interests_list
  expect(page).to have_no_link("New interest")
end

Then("the opportunity has {int} EOI(s)") do |count|
  eventually { expect(ExpressionOfInterest.where(investment_opportunity_id: @investment_opportunity.id).count).to eq(count) }
end

def eoi_edit
  visit(expression_of_interest_path(@eoi))
  # "Edit" for the firm, "Change" for the investor
  find("a[href='#{edit_expression_of_interest_path(@eoi)}']", match: :first).click
  expect(page).to have_field("expression_of_interest_amount")
end

When("the LP changes their EOI amount to {int}") do |amount|
  sr_sign_in(@eoi_lp_user)
  eoi_edit
  fill_in("expression_of_interest_amount", with: amount)
  click_on("Save")
end

When("I change the EOI amount to {int}") do |amount|
  sr_sign_in(@user)
  eoi_edit
  fill_in("expression_of_interest_amount", with: amount)
  click_on("Save")
end

When("the LP changes their EOI details to {string}") do |details|
  eoi_edit
  find("trix-editor").click.set(details)
  click_on("Save")
end

Then("I should see that the EOI amount cannot be changed") do
  expect(page).to have_content("cannot be changed: expressions of interest are closed")
end

Then("the EOI details are {string}") do |details|
  eventually { expect(ExpressionOfInterest.find(@eoi.id).details.to_plain_text).to eq(details) }
end

Then("the EOI amount becomes {int}") do |amount|
  eventually { expect(ExpressionOfInterest.find(@eoi.id).amount.to_i).to eq(amount) }
end
