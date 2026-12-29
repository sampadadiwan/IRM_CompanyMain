# frozen_string_literal: true

# Admin › Entities › Edit in tabs (admin/entities/_form, EntityDashboard::FORM_TABS)
Given("a CapHive super admin is editing an entity in the admin panel") do
  @entity = FactoryBot.create(:entity, entity_type: "Investment Fund")
  @user = FactoryBot.create(:user, entity: @entity)
  @user.add_role(:company_admin)
  # Inserted directly: the app refuses to grant super through the model
  role = Role.find_or_create_by!(name: "super")
  ActiveRecord::Base.connection.execute(
    ActiveRecord::Base.sanitize_sql_array(["INSERT INTO users_roles (user_id, role_id) VALUES (?, ?)", @user.id, role.id])
  )
  log_in(User.find(@user.id))
  visit(edit_admin_entity_path(@entity))
end

When("I open the admin entity tab {string}") do |label|
  find(".admin-form nav[role='tablist'] a", text: label).click
  expect(page).to have_css(".admin-form nav[role='tablist'] a.active", text: label)
end

When("I fill the admin entity field {string} with {string}") do |field, value|
  find("[name='entity[#{field}]']").set(value)
end

When("I fill the admin entity setting {string} with {string}") do |field, value|
  find("[name='entity[entity_setting_attributes][#{field}]']").set(value)
end

When("I save the admin entity form") do
  find(".admin-form .form-actions input[type='submit']").click
end

Then("the admin entity tab {string} is open") do |label|
  link = find(".admin-form nav[role='tablist'] a.active", text: label)
  expect(page).to have_css("#{link[:href][/#.+/]}.tab-pane.active")
  expect(page).to have_css(".admin-form .tab-pane.active", count: 1)
end

Then("the admin entity tab {string} shows {int} field to correct") do |label, count|
  expect(page).to have_css(".admin-form nav[role='tablist'] a", text: /#{Regexp.escape(label)}\s*#{count}/)
end

Then("the entity is saved with url {string} and from email {string}") do |url, from_email|
  eventually do
    expect(@entity.reload.url).to eq(url)
    expect(EntitySetting.find_by(entity_id: @entity.id).from_email).to eq(from_email)
  end
end

Then("the entity's mailbox is not changed") do
  expect(EntitySetting.find_by(entity_id: @entity.id).mailbox.to_s).not_to start_with("a-mailbox-name-longer")
end

Then("an admin entity field that no tab lists is shown in the {string} tab") do |label|
  tabs = EntityDashboard.form_tabs(%i[name brand_new_field], %i[mailbox brand_new_setting])
  expect(tabs.last).to include(label:, entity: [:brand_new_field], setting: [:brand_new_setting])
  # Today every field has its tab
  expect(page).to have_no_css("#entity-other-tab", visible: :all)
end
