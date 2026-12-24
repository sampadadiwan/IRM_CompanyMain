# kyc-registry-status-filters: openspec/changes/archive/2026-12-24-kyc-registry-status-filters/design.md#worked-examples
# The KYC is @ckyc_kra_kyc ("the investor has an unverified KYC with PAN ... born on ...").
# A lookup "saved" here is a KycData row written the way a lookup writes it: the callbacks do the rest.

REGISTRY_FIELD_KEYS = {
  "CKYC Status" => "ckyc_status", "CKYC Number" => "ckyc_number", "KRA Status" => "kra_status", "KRA Number" => "kra_app_no"
}.freeze

module RegistryStatusHelpers
  # The menu's three links: Done = equals done, Failed = equals failed, Not done = does not equal done
  def registry_group_params(key, group)
    group == "not_done" ? RansackQueryBuilder.single(key, :not_eq, "done") : RansackQueryBuilder.single(key, :eq, group)
  end

  def registry_kyc = @ckyc_kra_kyc

  def registry_kyc_fields
    registry_kyc.reload.json_fields
  end

  def registry_kyc_form_name
    registry_kyc.reload.type_from_kyc_type
  end

  def kra_lookup!(status:, response:, kyc: registry_kyc)
    KycData.create!(entity: @entity, investor_kyc: kyc, source: "kra", PAN: kyc.PAN, birth_date: kyc.birth_date, status:, response:)
  end

  def ckyc_lookup!(status:, response: nil, kyc: registry_kyc)
    KycData.create!(entity: @entity, investor_kyc: kyc, source: "ckyc", PAN: kyc.PAN, phone: "9820012345",
                    birth_date: kyc.birth_date, api_version: 1, status:, response:)
  end

  def kra_record(status, app_no)
    { "kyc_information" => { "status" => status, "status_code" => "007", "cvl_status_code" => "107" },
      "other_details" => { "APP_NO" => app_no, "APP_REGNO" => app_no, "APP_KRA_INFO" => "NDML" } }
  end

  def count_queries(&)
    count = 0
    counter = lambda do |*, payload|
      count += 1 unless payload[:cached] || %w[SCHEMA TRANSACTION].include?(payload[:name]) || payload[:sql].match?(/\A\s*(BEGIN|COMMIT|SAVEPOINT|RELEASE|ROLLBACK)/i)
    end
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &)
    count
  end
end
World(RegistryStatusHelpers)

# --- Given: a lookup the KYC already has ---

Given('the KYC has a KRA lookup {string} whose record says {string} with application number {string}') do |status, record_status, app_no|
  kra_lookup!(status:, response: kra_record(record_status, app_no))
end

Given('the KYC has a KRA lookup {string} with no registry answer') do |status|
  kra_lookup!(status:, response: nil)
end

Given('the KYC has a KRA lookup {string} with an empty answer') do |status|
  kra_lookup!(status:, response: {})
end

Given('the KYC has a KRA record {string} without an application number') do |record_status|
  kra_lookup!(status: "Success", response: { "kyc_information" => { "status" => record_status, "status_code" => "007" }, "other_details" => {} })
end

Given('the KYC has a KRA answer from the earlier KRA provider saying {string}') do |record_status|
  kra_lookup!(status: "Success", response: { "kyc_information" => { "status" => record_status, "status_code" => "007" } })
end

Given('the KYC has a CKYC lookup {string}') do |status|
  ckyc_lookup!(status:)
end

Given('the KYC has a downloaded CKYC record numbered {string}') do |number|
  ckyc_lookup!(status: "Success", response: { "ckyc_no" => number, "personal_details" => { "full_name" => "Asha Rao" } })
end

Given('the KYC is marked verified') do
  registry_kyc.update_columns(verified: true)
end

Given('the fund has no KYC form types') do
  ids = @entity.form_types.where(name: %w[InvestorKyc IndividualKyc NonIndividualKyc]).ids
  FormCustomField.where(form_type_id: ids).delete_all
  InvestorKyc.where(form_type_id: ids).update_all(form_type_id: nil)
  FormType.where(id: ids).delete_all
  registry_kyc.reload
end

Given('the KYC has a form type with a field {string} labelled {string}') do |name, label|
  form_type = @entity.form_types.find_or_create_by!(name: registry_kyc_form_name, tag: "Default")
  form_type.form_custom_fields.create!(name:, label:, field_type: "TextField", position: 1)
  registry_kyc.update_columns(form_type_id: form_type.id)
  registry_kyc.reload
end

Given('the fund has KYC form types tagged {string} and {string}, and the KYC uses {string}') do |first, second, own|
  forms = [first, second].index_with { |tag| @entity.form_types.create!(name: registry_kyc_form_name, tag:) }
  registry_kyc.update_columns(form_type_id: forms.fetch(own).id)
  registry_kyc.reload
end

Given('the KYC has {int} lookups for other PANs') do |count|
  count.times do |i|
    pan = "ZZZZZ#{1000 + i}Z"
    KycData.create!(entity: @entity, investor_kyc: registry_kyc, source: "kra", PAN: pan, birth_date: registry_kyc.birth_date, status: "Failed")
  end
end

# --- When ---

When('a KRA lookup {string} is saved whose record says {string} with application number {string}') do |status, record_status, app_no|
  kra_lookup!(status:, response: kra_record(record_status, app_no))
end

When('a KRA lookup {string} is saved with no registry answer') do |status|
  kra_lookup!(status:, response: nil)
end

When('a CKYC lookup {string} is saved') do |status|
  ckyc_lookup!(status:)
end

When('the CKYC record is downloaded with CKYC number {string}') do |number|
  KycData.ckyc.last.update!(status: "Success", response: { "ckyc_no" => number, "personal_details" => { "full_name" => "Asha Rao" } })
end

When('the KRA lookup is saved again saying {string}') do |record_status|
  KycData.kra.last.update!(status: "Success", response: kra_record(record_status, "1234567890"))
end

When('the KRA lookup date is corrected to {string}') do |date|
  KycData.kra.last.update!(birth_date: Date.parse(date))
end

When("the KYC's PAN is changed to {string}") do |pan|
  registry_kyc.reload.update!(PAN: pan)
end

When('the KRA lookup is deleted') do
  KycData.kra.last.destroy!
end

When('the CKYC status is written without callbacks as {string}') do |status|
  lookup = KycData.ckyc.last
  lookup.update_columns(status:)
  lookup.sync_investor_kyc_registry_fields
end

When('copying the registry fields to the KYC fails') do
  allow_any_instance_of(InvestorKyc).to receive(:sync_registry_fields).and_raise(StandardError, "boom")
end

When('a KRA lookup {string} is saved anyway') do |status|
  @lookup = kra_lookup!(status:, response: kra_record("Validated", "1234567890"))
end

# --- Then ---

Then('the KYC shows {string} as {string}') do |label, value|
  expect(registry_kyc_fields[REGISTRY_FIELD_KEYS.fetch(label)]).to eq(value)
end

Then('the KYC shows {string} as blank') do |label|
  expect(registry_kyc_fields[REGISTRY_FIELD_KEYS.fetch(label)]).to be_blank
end

Then('the KYC shows all four registry fields as blank') do
  expect(registry_kyc_fields.slice(*REGISTRY_FIELD_KEYS.values)).to be_empty
end

Then('the KYC is still verified and was not saved again') do
  kyc = registry_kyc
  before = kyc.updated_at
  kyc.reload
  expect(kyc.verified).to be(true)
  expect(kyc.updated_at.to_i).to eq(before.to_i)
end

Then('the fund has a {string} form type with the four registry fields') do |name|
  form_type = @entity.form_types.where(name:).last
  expect(form_type).to be_present
  fields = form_type.form_custom_fields.where(name: REGISTRY_FIELD_KEYS.values).index_by(&:name)
  expect(fields.keys).to match_array(REGISTRY_FIELD_KEYS.values)
  REGISTRY_FIELD_KEYS.each do |label, key|
    field = fields.fetch(key)
    expect([field.label, field.field_type, field.read_only, field.filter_in_search]).to eq([label, "TextField", true, true])
  end
  expect(registry_kyc.reload.form_type_id).to eq(form_type.id)
end

Then('the KYC form type has exactly one {string} field, labelled {string}') do |name, label|
  fields = registry_kyc.reload.form_type.form_custom_fields.where(name:)
  expect(fields.count).to eq(1)
  expect(fields.first.label).to eq(label)
  expect(fields.first.filter_in_search).to be(false)
end

Then('the KYC form type has the other three registry fields') do
  other = REGISTRY_FIELD_KEYS.values - ["kra_status"]
  expect(registry_kyc.reload.form_type.form_custom_fields.where(name: other).count).to eq(3)
end

Then('the {string} form type has the four registry fields and the {string} one has none') do |own, other|
  forms = @entity.form_types.where(name: registry_kyc_form_name).index_by(&:tag)
  expect(forms.fetch(own).form_custom_fields.where(name: REGISTRY_FIELD_KEYS.values).count).to eq(4)
  expect(forms.fetch(other).form_custom_fields.where(name: REGISTRY_FIELD_KEYS.values).count).to eq(0)
end

Then('the lookup was saved and the KYC fields are untouched') do
  expect(@lookup).to be_persisted
  expect(KycData.find(@lookup.id).status).to eq("Success")
  expect(registry_kyc_fields.slice(*REGISTRY_FIELD_KEYS.values)).to be_empty
end

Then('copying a changed lookup to the KYC runs at most {int} database queries') do |budget|
  KycData.kra.where(PAN: registry_kyc.PAN).last.update_columns(status: "Success", response: kra_record("Registered (held by NDML)", "1234567890"))
  kyc = InvestorKyc.find(registry_kyc.id)
  used = count_queries { kyc.sync_registry_fields }
  expect(used).to be <= budget
  expect(kyc.reload.json_fields["kra_status"]).to eq("Registered (held by NDML)")
end

Given('the investor has an unverified company KYC with PAN {string} incorporated on {string}') do |pan, date|
  @ckyc_kra_kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor, kyc_type: "non_individual",
                                                   PAN: pan, birth_date: Date.parse(date), verified: false)
end

# --- Phase 2: the KYC list, its filter and the New KYC shortcuts ---

Given('CKYC and KRA are both enabled for the entity') do
  @entity.entity_setting.update!(fi_code: nil)
  @entity.permissions.set(:enable_ckyc)
  @entity.permissions.set(:enable_kra)
  @entity.save!(validate: false) # a live CKYC connection isn't what the menu looks at
end

# | name | CKYC | KRA |, "-" for a registry that was never looked up. A KRA status the registry doesn't give
# (Failed, Not Configured, Unavailable) is the lookup's own; any other is the registry's record.
Given('the fund has these KYCs with their CKYC and KRA statuses:') do |table|
  @registry_names = []
  table.hashes.each_with_index do |row, i|
    kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor, kyc_type: "individual",
                                           PAN: "KKKKK#{2000 + i}K", full_name: row["name"], birth_date: Date.new(1985, 8, 16), verified: false)
    @registry_names << row["name"]
    ckyc = row["CKYC"]
    unless ckyc == "-"
      response = { "ckyc_no" => "5001234567#{i}", "personal_details" => { "full_name" => row["name"] } } if ckyc == "Success"
      ckyc_lookup!(status: ckyc, response:, kyc:)
    end
    kra = row["KRA"]
    next if kra == "-"

    if ["Failed", "Not Configured", "Unavailable"].include?(kra)
      kra_lookup!(status: kra, response: nil, kyc:)
    else
      kra_lookup!(status: kra.start_with?("Validated") ? "Success" : "Failed", response: kra_record(kra, "99#{i}"), kyc:)
    end
  end
end

When('I open the KYC list with {string} set to {string}') do |key, value|
  visit investor_kycs_path(filter: true, q: registry_group_params(key, value))
end

When('I open the KYC list with a filter on {string} {string} {string}') do |attribute, predicate, value|
  visit investor_kycs_path(filter: true, q: { "#{attribute}_#{predicate}" => value })
end

Then('the KYC list shows only {string} of those KYCs') do |names|
  shown = names.split(",").map(&:strip)
  expect(page.status_code).to eq(200) if page.respond_to?(:status_code)
  shown.each { |name| expect(page).to have_content(name) }
  (@registry_names - shown).each { |name| expect(page).to have_no_content(name) }
end

Then('the KYC list shows none of those KYCs') do
  expect(page.status_code).to eq(200) if page.respond_to?(:status_code)
  @registry_names.each { |name| expect(page).to have_no_content(name) }
end

Then('the New KYC menu has a {string} submenu with {string}, {string} and {string}') do |label, first, second, third|
  menu = find("li.dropdown-submenu", text: label, visible: :all)
  [first, second, third].each { |text| expect(menu).to have_link(text, visible: :all) }
end

Then('the New KYC menu has no {string} submenu') do |label|
  expect(page).to have_no_css("li.dropdown-submenu > a", text: label, visible: :all)
end

Then('the New KYC menu lists the CKYC and KRA submenus between the Send Status and Onboarding Agent items') do
  html = page.html
  verified = html.index("Send Status: Verified")
  ckyc = html.index(/dropdown-submenu[^>]*>\s*<a[^>]*>CKYC/)
  kra = html.index(/dropdown-submenu[^>]*>\s*<a[^>]*>KRA/)
  agent = html.index("Onboarding Agent: Completed") || html.length
  expect([verified, ckyc, kra, agent].all?).to be(true)
  expect(verified).to be < ckyc
  expect(ckyc).to be < kra
  expect(kra).to be < agent
end

When('I save the {string} shortcut of the {string} submenu as a favorite {string}') do |text, label, title|
  menu = find("li.dropdown-submenu", text: label, visible: :all)
  href = menu.find_link(text, visible: :all)[:href]
  Favorite.create!(user: @user, entity_id: @entity.id, title:, url: href)
end

When('I open the KYC list as the investor') do
  log_in(@investor_user)
  visit investor_kycs_path
end

When('I save the current KYC list address as a favorite {string}') do |title|
  Favorite.create!(user: @user, entity_id: @entity.id, title:, url: page.current_url.sub(%r{\Ahttps?://[^/]+}, ""))
end

# --- Phase 2: isolation ---

Given('another fund {string} has a KYC {string} that KRA says {string}') do |fund_name, kyc_name, kra|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund", name: fund_name)
  other.permissions.set(:enable_kra)
  other.save!(validate: false)
  @other_admin = FactoryBot.create(:user, entity: other, first_name: "Zoya")
  @other_admin.add_role(:company_admin)
  @other_admin.update!(curr_role: "employee")
  investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{fund_name} LP")
  investor = FactoryBot.create(:investor, entity: other, investor_entity:, investor_name: investor_entity.name, primary_email: "lp@example.com")
  kyc = FactoryBot.create(:investor_kyc, entity: other, investor:, kyc_type: "individual", PAN: "OOOOO3000O", full_name: kyc_name,
                                         birth_date: Date.new(1985, 8, 16), verified: false)
  KycData.create!(entity: other, investor_kyc: kyc, source: "kra", PAN: kyc.PAN, birth_date: kyc.birth_date,
                  status: kra.start_with?("Validated") ? "Success" : "Failed", response: kra_record(kra, "7700000001"))
  @other_names = [kyc_name]
end

When("the other fund's admin opens the KYC list with {string} set to {string}") do |key, value|
  log_in(@other_admin)
  visit investor_kycs_path(filter: true, q: registry_group_params(key, value))
end

When("the other fund's admin opens the KYC list with a filter on {string} {string} {string}") do |attribute, predicate, value|
  log_in(@other_admin)
  visit investor_kycs_path(filter: true, q: { "#{attribute}_#{predicate}" => value })
end

Then("the KYC list shows the other fund's KYCs and none of the first fund's") do
  expect(page).to have_content(@other_names.first)
  @registry_names.each { |name| expect(page).to have_no_content(name) }
end

When('the fund admin posts {string} as the KYC\'s {string}') do |value, key|
  page.driver.submit :patch, investor_kyc_path(registry_kyc), { investor_kyc: { properties: { key => value } } }
end

# --- Phase 3: the backfill script in docs/operations is the one the scenarios run ---

BACKFILL_DOC = Rails.root.join("docs/operations/kyc_registry_status_backfill.md")

module RegistryBackfillHelpers
  def run_backfill(execute:, doc: BACKFILL_DOC)
    script = doc.read[/```ruby\n(.*?)```/m, 1]
    raise "no ruby block in #{doc}" if script.blank?

    previous = ENV.fetch("EXECUTE", nil)
    execute ? ENV["EXECUTE"] = "1" : ENV.delete("EXECUTE")
    output = StringIO.new
    original = $stdout
    $stdout = output
    begin
      eval(script, TOPLEVEL_BINDING, doc.to_s) # rubocop:disable Security/Eval
    ensure
      $stdout = original
      previous ? ENV["EXECUTE"] = previous : ENV.delete("EXECUTE")
    end
    @backfill_output = output.string
  end
end
World(RegistryBackfillHelpers)

Given("the KYC was looked up before the release, so it has no registry fields") do
  registry_kyc.update_columns(json_fields: {})
end

When("the backfill script is run as a dry run") do
  run_backfill(execute: false)
end

When("the backfill script is run for real") do
  run_backfill(execute: true)
end

Then("the backfill reports {int} KYC that would change") do |count|
  expect(@backfill_output).to include("would_change=#{count}")
end

Then("the backfill reports {int} KYC changed") do |count|
  expect(@backfill_output).to include("changed=#{count}")
end

Then("the backfill reports no KYC that would change") do
  expect(@backfill_output).not_to match(/would_change=[1-9]/)
end

Then('the filter panel shows a row on {string} with the value {string}') do |attribute, value|
  expect(page).to have_select(class: "attribute-select", selected: attribute.tr("_", " ").capitalize)
  expect(page).to have_field(type: "text", with: value)
  expect(page).to have_content("1 filter applied")
end

Then('the columns offered for the KYC list include {string} under {string}') do |labels, group|
  offered = GridColumnOptions.new(InvestorKyc, @entity.id).call.fetch(group)
  labels.split(",").map(&:strip).each do |label|
    expect(offered.keys).to include(label)
  end
  expect(offered.values).to include("custom_fields.kra_status", "custom_fields.kra_app_no")
end

Then("the filter panel's field list offers {string}") do |labels|
  options = find(".attribute-select", match: :first).all("option", visible: :all).map { |option| option.text(:all).strip }
  labels.split(",").map(&:strip).each { |label| expect(options).to include(label) }
end

# --- Badges ---

When('a {string} status {string} is shown as a badge') do |registry, status|
  @badge_html = ApplicationController.render(RegistryStatusBadgeComponent.new(registry: registry.downcase.to_sym, status:), layout: false)
end

Then(/^it shows as (a|an) "([^"]+)" badge$/) do |_article, color|
  expect(Nokogiri::HTML.fragment(@badge_html).at_css("span.badge.bg-#{color}")).to be_present
end

Then('it shows as plain text') do
  expect(Nokogiri::HTML.fragment(@badge_html).at_css(".badge")).to be_nil
  expect(@badge_html.strip).not_to be_empty
end

When('I open the registry KYC page') do
  visit investor_kyc_path(registry_kyc)
end

Then(/^the KYC page shows "([^"]+)" as (a|an) "([^"]+)" badge$/) do |text, _article, color|
  expect(page).to have_css("span.badge.bg-#{color}", text:)
end

Then(/^a list column on "([^"]+)" shows "([^"]+)" as (a|an) "([^"]+)" badge$/) do |key, text, _article, color|
  html = ApplicationController.render(RansackTableRow.new(model: registry_kyc.reload, columns: { "Status" => key }), layout: false)
  expect(Nokogiri::HTML.fragment(html).at_css("td span.badge.bg-#{color}")&.text&.strip).to eq(text)
end

Then('the card of the KYC lists {string} as a {string} badge {string}') do |label, color, text|
  card = find("#card_investor_kyc_#{registry_kyc.id}")
  line = card.find(".card-body .row", text: label)
  expect(line).to have_css("span.badge.bg-#{color}", text:)
end
