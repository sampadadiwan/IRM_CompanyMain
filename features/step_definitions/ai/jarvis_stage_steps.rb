# frozen_string_literal: true

# Stage mode (add-jarvis-wow phase 4, server side): the per-firm switch, the stage page and the session surface.
STAGE_SWITCH = "jarvis_stage_allowed"

Given("CapHive has allowed Demo Capital on stage") { jarvis_setting("Demo Capital").update!(jarvis_stage_allowed: true) }

Then("Demo Capital is allowed on stage") { expect(jarvis_setting("Demo Capital").reload.jarvis_stage_allowed).to be(true) }
Then("Demo Capital is not allowed on stage") { expect(jarvis_setting("Demo Capital").reload.jarvis_stage_allowed).to be(false) }

When("{word} opens the stage page") do |who|
  jarvis_sign_in_as(jarvis_user_named(who))
  visit("/jarvis/stage")
  @jarvis_page_text = page.text
end

Then("the stage page shows {string}") { |text| expect(page).to have_content(text) }

Then("the stage page draws the Jarvis panel with the surface {string}") do |surface|
  expect(page).to have_css("#jarvis-panel[data-jarvis-surface-value='#{surface}']")
  expect(page).to have_css("#jarvis-panel", count: 1) # one panel only: the layout draws no floating one beside it
end

Then("the stage page is refused with {string}") do |message|
  expect(page.status_code).to eq(403)
  expect(page).to have_css(".alert", text: message)
  expect(page).to have_no_css("#jarvis-panel[data-jarvis-surface-value='stage']")
end

When("{word} starts a Jarvis session on the surface {string}") do |who, surface|
  jarvis_sign_in_as(jarvis_user_named(who))
  jarvis_request(:post, "/jarvis_sessions", { surface: surface })
end

Then("the Jarvis session is created") { expect(@jarvis_status).to eq(201), @jarvis_json.inspect }

Then("the Jarvis request is refused with {string}") do |message|
  expect(@jarvis_status).to eq(403)
  expect(@jarvis_json["error"]).to eq(message)
end

Then("{word}'s latest Jarvis session has the surface {string}") do |who, surface|
  expect(jarvis_session_of(jarvis_user_named(who)).surface).to eq(surface)
end

Then("{word} has no Jarvis session") { |who| expect(JarvisSession.where(user_id: jarvis_user_named(who).id)).to be_none }

# ── Admin form (super admin) ──
def stage_admin_toggle(firm, on:)
  jarvis_admin_form(firm)
  box = find("input[type='checkbox'][name='entity[entity_setting_attributes][#{STAGE_SWITCH}]']", visible: :all)
  box.set(on)
  jarvis_submit_admin
end

When("{word} saves {string} as {word} for {string} in the admin entity form") do |who, _label, state, firm|
  jarvis_sign_in_as(jarvis_user_named(who))
  stage_admin_toggle(firm, on: state == "on")
end

When("{word} posts {string} as {word} for {string} in the admin entity form") do |who, _label, state, firm|
  jarvis_sign_in_as(jarvis_user_named(who))
  entity = jarvis_firm(firm)
  page.driver.submit(:patch, "/admin/entities/#{entity.id}", { entity: { entity_setting_attributes: { id: entity.entity_setting.id, STAGE_SWITCH => state == "on" ? "1" : "0" } } })
end

Then("a {string} security event is recorded for {string} with allowed {string}") do |kind, firm, allowed|
  event = SecurityEvent.where(kind:, entity_id: jarvis_firm(firm).id).order(:id).last
  expect(event).to be_present
  expect(event.details["allowed"].to_s).to eq(allowed)
end

Then("the admin form shows the stage switch as a toggle") do
  expect(page).to have_css("label.ios-toggle input[name='entity[entity_setting_attributes][#{STAGE_SWITCH}]']", visible: :all)
end
