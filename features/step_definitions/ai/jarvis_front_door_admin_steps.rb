# frozen_string_literal: true

# Admin › Entities › Jarvis settings (add-jarvis-slow-brain task 6.1): the front door select, the voice switch and the deep allowances.
When("{word} saves the front door {string} for {string} in the admin entity form") do |who, door, firm|
  jarvis_sign_in_as(jarvis_user_named(who))
  jarvis_admin_form(firm)
  find("select[name='entity[entity_setting_attributes][jarvis_front_door]']").select(door)
  jarvis_submit_admin
end

Given("{string} has Jarvis switched off") do |firm|
  entity = jarvis_firm(firm)
  entity.permissions.unset(:enable_jarvis)
  entity.save!(validate: false)
end

Then("{string} has the front door {string}") { |firm, door| expect(jarvis_setting(firm).reload.jarvis_front_door).to eq(door) }

Then("the audit trail of Demo Capital's settings shows Ravi changing the front door to {string}") do |door|
  audit = jarvis_setting("Demo Capital").audits.order(:id).detect { |a| Array(a.audited_changes["jarvis_front_door"]).last == door }
  expect(audit).to be_present
  expect(audit.user&.first_name).to eq("Ravi")
end

Then("the admin form shows the deep allowance hint {string}") do |hint|
  jarvis_admin_form("Demo Capital")
  expect(page).to have_content(hint)
end

Then("the admin form shows the voice switch as a toggle") do
  expect(page).to have_css("label.ios-toggle input[name='entity[entity_setting_attributes][jarvis_voice_enabled]']", visible: :all)
end

When("{word} opens the admin form for {string}") do |who, firm|
  jarvis_sign_in_as(jarvis_user_named(who))
  jarvis_admin_form(firm)
end

Given("{string} has the front door {string} set directly") { |firm, door| jarvis_setting(firm).update_columns(jarvis_front_door: door) }
