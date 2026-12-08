# Steps for features/security/support_switch_mapped_firms.feature (SUP-*). The cast and the shared steps
# (Anita, Kiran, "Western Ghats Ventures", Click To Login, "I am refused with Access Denied") come from
# access_coverage_steps.rb and the two-factor cast.

# A fund-level right of the other firm, to one of that firm's own investors (an investor right, so
# AccessRightPolicy#show? reaches its last branch without a nil investor)
Given("the other firm's fund is shared with one of its own investors") do
  firm = @acov_other_fund.entity
  investor_entity = FactoryBot.create(:entity, name: "Ghats LP Trust", entity_type: "Investor")
  investor = FactoryBot.create(:investor, investor_entity:, entity: firm, investor_name: investor_entity.name)
  @sup_other_right = AccessRight.create!(owner: @acov_other_fund, entity_id: firm.id, access_to_investor_id: investor.id,
                                         notify: false)
end

When("I open the settings page of the firm of {string}") do |lp_name|
  visit edit_entity_path(acov_lp(lp_name)[:entity])
end

When("I open the settings page of the other firm") do
  visit edit_entity_path(@acov_other_fund.entity)
end

When("I open the edit page of the other firm's fund folder") do
  folder = @acov_other_fund.document_folder
  # Guard: the folder exists and is the other firm's, so a refusal is the policy
  expect(folder.entity_id).to eq(@acov_other_fund.entity_id)
  visit edit_folder_path(folder)
end

When("I open the access right of the other firm's fund") do
  visit access_right_path(@sup_other_right)
end

Then("I see the firm settings form") do
  expect(page).to have_no_content("Access Denied")
  expect(page).to have_css("form[action='#{entity_path(acov_lp('Kiran')[:entity])}']", wait: 10)
end
