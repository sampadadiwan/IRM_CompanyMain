# Help on every compliance screen — openspec/changes/compliance-trust-and-daily-use/business-rules.md (group 7)
module ComplianceHelpWorld
  # Every compliance page with the guide it must open: [path, guide, what to press before looking]
  def cmp_every_page
    fund = cmp_fund("Horizon Growth Fund I")
    item = cmp_item("Single-investee concentration")
    [
      [compliance_home_path, "home"], [compliance_register_items_path, "register"], [compliance_register_item_path(item), "item"],
      [compliance_result_path(item.last_result), "result"], [compliance_requests_path, "approvals"], [compliance_duties_path, "duties"],
      [document_readings_path, "facts"], [document_reading_path(DocumentReading.last), "document"], [compliance_packs_path, "packs"],
      [compliance_pack_path(cmp[:fa]), "pack"], [new_compliance_pack_path, "pack"], [compliance_pack_version_path(cmp_fa_draft), "version"],
      [compliance_check_draft_path(cmp_last_draft), "draft"], [compliance_entity_setup_path, "setup"],
      [fund_compliance_pack_path(cmp_fund_pack("Horizon Growth Fund I")), "fund_pack"], [fund_path(fund, tab: "compliance-tab"), "fund"]
    ]
  end

  # The headings, cards and labels on screen that have no tooltip of their own. The fund page is looked at inside its Compliance tab
  def cmp_unexplained
    page.evaluate_script(<<~JS)
      (() => {
        const root = document.querySelector('#fund_compliance_tab') || document.querySelector('.compliance-section-bar')?.closest('.container-fluid, .associated_entity')?.parentElement || document.body;
        const seen = el => el.offsetParent !== null && !el.closest('.modal, #filter_form, .filter-form, form.ransack');
        const has = el => el.querySelector('[data-bs-toggle="tooltip"], [data-bs-title], [data-bs-original-title]');
        const words = el => el.textContent.trim().replace(/\\s+/g, ' ');
        const bare = [];
        root.querySelectorAll('table[id] th').forEach(el => { if (seen(el) && words(el) && !has(el)) bare.push('heading: ' + words(el)) });
        root.querySelectorAll('.stat-card-accent').forEach(el => { if (seen(el) && !has(el)) bare.push('card: ' + words(el)) });
        root.querySelectorAll('label.form-label').forEach(el => { if (seen(el) && words(el) && !has(el)) bare.push('label: ' + words(el)) });
        return bare;
      })()
    JS
  end

  # Lazy panes have drawn: nothing on screen still says it is loading
  def cmp_settled
    expect(page).to have_no_css("turbo-frame[busy]")
  end
end
World(ComplianceHelpWorld)

Given('one of everything in compliance') do
  cmp_run!("Horizon Growth Fund I", Time.zone.today.iso8601)
  step %(a document of "Horizon Growth Fund I" has facts to confirm)
  step "Meera has a draft v2 of the fund agreement pack"
  cmp_ask!("Meera", "detach", target: cmp_fund_pack("Horizon Growth Fund I"))
  # A drafted check, ready to be reviewed
  ComplianceCheckDraft.create!(entity_id: horizon.id, user: cmp_user("Meera"), compliance_pack_version: cmp_fa_draft, sentence: "No more than 15% of investable funds in one sector",
                               status: "ready", draft: { "kind" => "limit", "name" => "Single sector", "citation" => "LPA cl. 8.2", "description" => "Tests how much is in one sector.",
                                                         "compare" => "lte", "limit_value" => 15, "limit_unit" => "pct",
                                                         "figure" => { "op" => "largest", "source" => "portfolio_investments", "field" => "cost", "group_by" => "sector" },
                                                         "divided_by" => { "measure" => cmp_fa_draft.measures.first["key"] } })
end

Then('every compliance page opens its own guide') do
  parts = ["What this page is for", "What to do here", "Example", "Words used here"]
  cmp_every_page.each do |path, guide|
    visit path
    find("#guide_btn_#{guide}").click
    within("#page_guide_#{guide}") do
      parts.each { |part| expect(page).to have_text(part) }
    end
  end
end

Then('every heading, card and field label on every compliance page has a tooltip') do
  bare = cmp_every_page.filter_map do |path, guide|
    visit path
    expect(page).to have_css("#guide_btn_#{guide}")
    cmp_settled
    found = cmp_unexplained
    "#{guide} (#{path}): #{found.uniq.join('; ')}" if found.any?
  end
  expect(bare).to eq([])
end

When('I press the link {string}') do |label|
  click_link label
end

When('I press the guide button of {string}') do |guide|
  find("#guide_btn_#{guide}").click
end

Then('the guide {string} is open') do |name|
  expect(page).to have_css("#pageGuideModal_label", text: "How this page works: #{name}")
end

Then('the popup explains {string}') do |labels|
  # The popup fades in, so wait for every row to be on screen before reading them
  names = labels.split(", ")
  expect(all("#remote_modal tbody tr td:first-child", count: names.size, wait: 10).map { |td| td.text.strip }).to eq(names)
end

When('I go ahead with the confirmation') do
  find_by_id("confirm_proceed").click
end

Then('monitoring is still on for Horizon') do
  expect(cmp_setup.reload.monitoring_enabled).to be(true)
end

Then('monitoring is now off for Horizon') do
  expect(cmp_setup.reload.monitoring_enabled).to be(false)
end

When('I press the publish button') do
  find_by_id("publish_btn").click
end

When('I open the publish tab of the fund agreement draft') do
  visit compliance_pack_version_path(cmp_fa_draft, tab: "version-publish-tab")
end

When('I choose tomorrow as its start date') do
  field = find_field("Effective from", visible: true)
  field.set(I18n.l(Time.zone.today + 1))
  field.send_keys(:tab)
end

Given('the fund agreement draft has been tested') do
  cmp_fa_draft.mark_tested!(cmp_user("Meera"))
end

# Only CapHive's own staff retire a regulator pack
When('I retire the SEBI pack') do
  visit compliance_pack_path(cmp[:sebi].compliance_pack)
  find_by_id("pack_actions_btn").click
  find_by_id("pack_retire_btn").click
  step "I go ahead with the confirmation"
end

Then('the SEBI pack is retired') do
  expect(page).to have_css("#pack_actions_btn")
  expect(page).to have_text("Retired")
  expect(cmp[:sebi].compliance_pack.reload.retired_on).to be_present
end

When('I open the {string} tab of the compliance hub') do |label|
  visit compliance_home_path
  find("#compliance_section_bar .nav-link", text: label).click
end

When('I open the Compliance tab of the fund page of {string}') do |fund_name|
  visit fund_path(cmp_fund(fund_name), tab: "compliance-tab")
end

Then('the guide names {string} as someone who can make changes') do |name|
  expect(find_by_id("guide_read_only")).to have_text("Changes are made by").and have_text(name)
end

Then('the guide fits the screen') do
  expect(page).to have_css("#pageGuideModal_label")
  # The popup has stopped moving before it is measured
  expect(page).to have_css("#remote_modal .modal.show")
  box = page.evaluate_script("(() => { const r = document.querySelector('#remote_modal .modal-content').getBoundingClientRect(); return { left: r.left, right: r.right, screen: window.innerWidth } })()")
  expect(box["left"]).to be >= 0
  expect(box["right"]).to be <= box["screen"]
end

When('I close the guide') do
  within("#remote_modal .modal-footer") { click_button "Close" }
  expect(page).to have_no_css("#remote_modal .modal.show")
end

When('I tap the tooltip beside the page title') do
  find("#page_intro i").click
end

When('I move the focus to the tooltip beside the page title') do
  # The tooltips are switched on by a script that loads after the page
  ready = "!!(window.bootstrap?.Tooltip?.getInstance(document.querySelector('#page_intro i')))"
  50.times { page.evaluate_script(ready) ? break : sleep(0.1) }
  page.execute_script("document.querySelector('#page_intro i').focus()")
end

Then('the tooltip says {string}') do |text|
  expect(page).to have_css(".tooltip.show", text:)
end

When('I open the guide of {string} with the Enter key') do |guide|
  find("#guide_btn_#{guide}").send_keys(:enter)
end

When('I press the Escape key') do
  expect(page).to have_css("#remote_modal .modal.show")
  find("#remote_modal .modal").send_keys(:escape)
end

Then('the focus is back on the guide button of {string}') do |guide|
  expect(page).to have_no_css("#remote_modal .modal.show")
  expect(page).to have_css("#guide_btn_#{guide}:focus")
end

Then('the help page {string} is not found') do |name|
  visit compliance_help_path(name)
  expect(page.status_code).to eq(404)
end
