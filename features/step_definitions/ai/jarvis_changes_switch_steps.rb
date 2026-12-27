# frozen_string_literal: true

# The firm's switch for Jarvis making changes (JarvisChanges)

When("CapHive stops Jarvis making changes at Demo Capital") { jarvis_setting("Demo Capital").update!(jarvis_changes_allowed: false) }

When(/^(\w+) sets Jarvis making changes to (on|off) for "([^"]*)" on the admin page$/) do |who, state, firm|
  jarvis_sign_in_as(jarvis_user_named(who))
  jarvis_admin_form(firm)
  find("label.ios-toggle input[type='checkbox'][name='entity[entity_setting_attributes][jarvis_changes_allowed]']", visible: :all).set(state == "on")
  jarvis_submit_admin
end

Then("{string} lets Jarvis make changes") { |firm| expect(jarvis_setting(firm).reload.jarvis_changes_allowed).to be(true) }
Then("{string} does not let Jarvis make changes") { |firm| expect(jarvis_setting(firm).reload.jarvis_changes_allowed).to be(false) }
