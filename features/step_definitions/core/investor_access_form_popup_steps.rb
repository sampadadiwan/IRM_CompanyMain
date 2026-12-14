# New / Edit Stakeholder User as a popup. features/core/investor_access_form_popup.feature
# The popup steps themselves are shared: frame_popup_steps.rb

Then('no investor access should exist for {string}') do |email|
  expect(InvestorAccess.where(email: email)).not_to exist
end

When('I visit the standalone new user page for the investor') do
  visit new_investor_access_path('investor_access[investor_id]': @investor.id,
                                 'investor_access[entity_id]': @investor.entity_id)
end
