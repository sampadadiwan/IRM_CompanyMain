# Steps for features/funds/portfolio/io_eoi_screens.feature. The firm, the opportunity (@io) and the LPs (@lps) come
# from spv_steps.rb; ma_eoi, ma_field and ma_row from eoi_manual_allocation_steps.rb.

Given("an interest of {int} from {string} is waiting") do |amount, name|
  spv_eoi(name, amount, 0, approved: false)
end

Given("another opportunity {string} whose last date has passed") do |name|
  FactoryBot.create(:investment_opportunity, entity: @entity, company_name: name, currency: "USD", last_date: Time.zone.yesterday)
end

When("I open the opportunities list") do
  visit(investment_opportunities_path)
end

Then("the quick filters are {string}") do |filters|
  # The button itself says what is chosen, All to start with. Waits: the page before may have had the same menu
  expect(page).to have_css("[data-quick-filters] button", text: /\A\s*#{filters.split(', ').first.sub(' ', '\\s+')}\s*\z/)
  menu = find("[data-quick-filters]")
  menu.find("button").click
  expect(menu.all("a", visible: true).map { |link| link.text.squish }).to eq(filters.split(", "))
  menu.find("button").click
end

When("I choose the quick filter {string}") do |label|
  find("[data-quick-filters] button").click
  find("[data-quick-filters] a", text: /\A\s*#{label}\s*\d+\s*\z/).click
  expect(page).to have_css("[data-quick-filters] button", text: /\A\s*#{label}\s*\d+\s*\z/)
end

When("I search the opportunities for {string}") do |text|
  fill_in("search", with: "#{text}\n")
end

Then("the opportunities listed are {string}") do |names|
  # No waiting inside: Capybara would retry an element of the page the search just replaced until eventually's time is up
  eventually { Capybara.using_wait_time(0) { expect(all(".company-name-text").map { |name| name.text.squish }).to match_array(names.split(", ")) } }
end

Then("the card of {string} says {string}") do |name, text|
  expect(find(".investment-opportunity-card", text: name)).to have_content(text)
end

When("I follow the name {string}") do |name|
  click_link(name, exact: true)
end

Then("the interests listed are {string}") do |names|
  eventually { Capybara.using_wait_time(0) { expect(all("#expression_of_interests tbody tr td:first-child a").map(&:text)).to match_array(names.split(", ")) } }
end

Then("I am on the interest of {string}") do |name|
  expect(page).to have_css("h1", text: name)
  expect(page).to have_current_path(expression_of_interest_path(ma_eoi(name)))
end

# ---------------------------------------------------------------- an allocation on an approved interest

When("I choose Set allocation in the menu of {string}") do |name|
  visit(investment_opportunity_path(@io))
  within("#expression_of_interest_#{ma_eoi(name).id}") do
    click_button("Actions")
    click_link("Set allocation")
  end
  @ies_name = name
  @ies_emails = ActionMailer::Base.deliveries.size
end

When("I type {int} and see a share of {string}") do |amount, share|
  fill_in(ma_field(@ies_name, "allocation_amount"), with: amount)
  expect(ma_row(@ies_name)).to have_content(share)
end

When("I save the open row of {string}") do |name|
  within(ma_row(name)) { click_button("Save") }
  expect(ma_row(name)).to have_link("Change")
end

Then("{string} is still approved with {int} set by hand") do |name, amount|
  expect(ma_row(name)).to have_content("Approved")
  expect(ma_row(name)).to have_content("Set by hand")
  eoi = ma_eoi(name)
  expect([eoi.approved, eoi.allocation_manual, eoi.allocation_amount_cents.to_i]).to eq([true, true, amount * 100])
  # The cards above follow the row
  expect(find("#allocation_stats")).to have_content(ApplicationController.helpers.money_to_currency(Money.new(amount * 100, "USD"), {}))
end

Then("no email went out about it") do
  expect(ActionMailer::Base.deliveries.size).to eq(@ies_emails)
end

# ---------------------------------------------------------------- the firm's marks after approval

Given("{string} and {string} each have a KYC") do |first, second|
  @ies_kycs = [first, second].index_with { |name| spv_kyc(name).tap { |kyc| kyc.update_columns(full_name: "#{name} KYC") } }
end

When("I open the interest of {string}") do |name|
  visit(expression_of_interest_path(ma_eoi(name)))
end

When("I press {string} and confirm") do |label|
  click_button(label)
  within("#confirmModal") { click_button(label) }
end

Then("the page and the record of {string} are now {string}") do |name, flag|
  eventually { expect(ma_eoi(name)[flag]).to be(true) }
  expect(page).to have_button(flag == "verified" ? "Clear verified mark" : "Close data room")
end

When("I link the KYC of {string} on the page") do |name|
  click_button("Link KYC")
  within("#linkKycModal") do
    # Only this investor's own
    expect(page).to have_select("investor_kyc_id", options: ["#{name} KYC"])
    click_button("Link KYC")
  end
  expect(page).to have_link("#{name} KYC")
end

When("I post the KYC of {string} for the interest of {string}") do |other, name|
  browser_submit(:patch, link_kyc_expression_of_interest_path(ma_eoi(name)), investor_kyc_id: @ies_kycs.fetch(other).id)
end

Then("the interest of {string} uses the KYC of {string}") do |name, owner|
  expect(ma_eoi(name).investor_kyc_id).to eq(@ies_kycs.fetch(owner).id)
end

Then("posting those changes for {string} is refused") do |name|
  eoi = ma_eoi(name)
  before = [eoi.verified, eoi.show_data_room, eoi.investor_kyc_id]
  [verify_expression_of_interest_path(eoi, verified: false), data_room_expression_of_interest_path(eoi, open: false),
   link_kyc_expression_of_interest_path(eoi, investor_kyc_id: "")].each do |path|
    browser_submit(:patch, path)
    expect(page).to have_text("Access Denied")
  end
  eoi.reload
  expect([eoi.verified, eoi.show_data_room, eoi.investor_kyc_id]).to eq(before)
end

# ---------------------------------------------------------------- withdrawing

def ies_grant(investor)
  AccessRight.create!(owner: @io, access_type: "InvestmentOpportunity", access_to_investor_id: investor.id, entity: @entity, notify: false)
end

When("they withdraw their interest in the opportunity") do
  visit(investment_opportunity_path(@io))
  click_button("Withdraw")
  within("#confirmModal") do
    expect(page).to have_content("Withdraw your interest")
    click_button("Withdraw")
  end
  # Back where they can send a new one
  expect(page).to have_link("Express interest")
end

Then("{string} has no interest left") do |name|
  # Kept for the firm, as withdrawn (E28)
  mine = ExpressionOfInterest.where(investment_opportunity_id: @io.id, investor_id: @lps[name][:investor].id)
  expect([mine.active.count, mine.withdrawn.count]).to eq([0, 1])
end

Then("{string} cannot withdraw their approved interest") do |name|
  visit(expression_of_interest_path(ma_eoi(name)))
  expect(page).to have_content("2. Approved")
  expect(page).to have_no_button("Withdraw")
  browser_submit(:delete, withdraw_expression_of_interest_path(ma_eoi(name)))
  expect(page).to have_text("Access Denied")
  expect(ma_eoi(name)).to be_approved
end

# ---------------------------------------------------------------- when an investor sees their allocation

Then("{string} sees {string} as what they get, on every page and in the data") do |name, text|
  eoi = ma_eoi(name)
  sr_sign_in(@lps[name][:user])
  [investment_opportunity_path(@io), expression_of_interest_path(eoi)].each do |path|
    visit(path)
    expect(find("#your_interest_#{eoi.id}")).to have_content(text)
  end
  shown = text.include?("%")
  # The list's columns and the JSON keep to the same rule
  visit(expression_of_interests_path(investment_opportunity_id: @io.id))
  row = find("#expression_of_interest_#{eoi.id}")
  shown ? expect(row).to(have_content(text)) : expect(row).to(have_no_content("50%"))
  visit(expression_of_interest_path(eoi, format: :json))
  expect(page.text.include?("allocation_amount_cents")).to be(shown)
  expect(page.text).not_to include("verified")
  visit(root_path)
  sr_sign_in(@admin)
end

# ---------------------------------------------------------------- notices

Given("{string} has access to the opportunity") do |name|
  ies_grant(@lps[name][:investor])
end

Given("{string}, an investor without a contact, has access to the opportunity") do |name|
  spv_lp(name)
  InvestorAccess.where(investor_id: @lps[name][:investor].id).delete_all
  ies_grant(@lps[name][:investor])
end

When("I choose {string} under Notify investors") do |label|
  visit(investment_opportunity_path(@io))
  click_button("Notify investors")
  click_button(label)
end

Then("the notice popup says {string}") do |text|
  expect(find("#confirmModal")).to have_content(text)
end

When("I confirm with {string}") do |label|
  within("#confirmModal") { click_button(label) }
end

Then("the list of who gets notified shows {string} with an email and {string} with {string}") do |told, quiet, words|
  visit(show_email_list_investment_opportunity_path(@io))
  expect(find("#contacts tbody tr", text: told)).to have_content(@lps[told][:user].email)
  expect(find("#contacts tbody tr", text: quiet)).to have_content(words)
end

# ---------------------------------------------------------------- notes, documents and the side panel (Q)

When("I open the page of the opportunity") do
  visit(investment_opportunity_path(@io))
end

Then("its tabs are {string}, each with an icon") do |names|
  tabs = find("nav[role='tablist']").all("a.nav-link")
  expect(tabs.map { |tab| tab.text.squish }).to eq(names.split(", "))
  tabs.each { |tab| expect(tab).to have_css("i.ti") }
end

When("I write the note {string} on the interest") do |text|
  find("a[href='#notes-tab']").click
  within("#notes-tab") { click_link("New Note") }
  within(FRAME_POPUP) do
    find("trix-editor").click
    find("trix-editor").set(text)
    click_button("Save")
  end
end

Then("the Notes tab of {string} lists {string}") do |name, text|
  expect(find("#notes_table_body")).to have_content(text)
  expect(Note.last.owner).to eq(ma_eoi(name))
end

When("I upload the document {string} to the interest of {string}") do |name, investor|
  visit(expression_of_interest_path(ma_eoi(investor)))
  within("#docs-tab") { find("#doc_actions").click }
  click_link("New Document")
  fill_in("document_name", with: name)
  attach_file("files[]", File.absolute_path("./public/sample_uploads/investor_access.xlsx"), make_visible: true)
  wait_for_upload("./public/sample_uploads/investor_access.xlsx")
  click_button("Save")
  eventually { expect(ma_eoi(investor).documents.pluck(:name)).to include(name) }
end

When("a generated document {string} on the interest of {string} awaits approval") do |name, investor|
  template = Document.create!(entity: @entity, name: "Template", user: @user, owner: @io, template: true, file: spv_template_file)
  Document.create!(entity: @entity, name:, user: @user, owner: ma_eoi(investor), from_template: template, file: spv_template_file)
          .update_columns(approved: false)
end

Then("the Documents tab lists {string}") do |names|
  eventually do
    listed = Document.pluck(:name).select { |name| page.has_css?("#docs-tab a", text: name, wait: 0) }
    expect(listed - ["Template"]).to match_array(names.split(", "))
  end
end

Then("I can open the document {string} but not {string}") do |open, closed|
  visit(document_path(Document.find_by!(name: open)))
  expect(page).to have_content(open)
  expect(page).to have_no_text("Access Denied")
  visit(document_path(Document.find_by!(name: closed)))
  expect(page).to have_text("Access Denied")
end

Then("the note {string} is refused to me by its list, its page and its data") do |text|
  note = Note.last
  # The list is the investor's own, so it opens, empty
  visit(notes_path(owner_id: note.owner_id, owner_type: "ExpressionOfInterest"))
  expect(page).to have_css("#notes_table_body", visible: :all)
  expect(page).to have_no_text(text)
  expect(page).to have_no_css("#note_#{note.id}")
  visit(note_path(note))
  expect(page).to have_text("Access Denied")
  expect(page).to have_no_text(text)
  visit(note_path(note, format: :json))
  expect(page).to have_no_text(text)
end

Then("I cannot write a note on the interest of {string}") do |name|
  visit(expression_of_interest_path(ma_eoi(name)))
  browser_submit(:post, notes_path, note: { details: "From outside", owner_type: "ExpressionOfInterest", owner_id: ma_eoi(name).id })
  expect(page).to have_text("Access Denied")
  expect(Note.count).to eq(1)
end

Then("the side panel of the interest of {string} is refused to me") do |name|
  visit(expression_of_interest_path(ma_eoi(name)))
  expect(page).to have_no_css("#quick-capture-menu")
  visit(quick_view_quick_capture_path(owner_type: "ExpressionOfInterest", owner_id: ma_eoi(name).id))
  expect(page).to have_text("Access Denied")
end

When("Sam, who works for another firm, is signed in") do
  other = FactoryBot.create(:entity, name: "Orion Capital", entity_type: "Investment Fund")
  other.permissions.set(:enable_inv_opportunities)
  other.save!
  user = FactoryBot.create(:user, entity: other)
  user.add_role(:company_admin)
  sr_sign_in(user)
end

Then("the interest of {string} and its document {string} are refused to me") do |name, document|
  [expression_of_interest_path(ma_eoi(name)), document_path(Document.find_by!(name: document))].each do |path|
    visit(path)
    expect(page).to have_text("Access Denied")
  end
end

# Each opened once, so its lazy list is on the page, then the page is marked to notice a reload
When("I open the tabs {string} of the page") do |names|
  names.split(", ").each { |name| find("nav[role='tablist'] a.nav-link", text: name).click }
  expect(page).to have_css("#notes_frame[complete]", visible: :all)
  expect(page).to have_css("#task_list[complete]", visible: :all)
  qc_mark_page
end

Then("the popup warns that {string} will see the document") do |name|
  expect(find("#quick_document_investor_note")).to have_content(name)
end

Then("the tabs of the page show the note {string}, the task {string} and the document {string} without a reload") do |note, task, document|
  { "notes-tab" => note, "tasks-tab" => task, "docs-tab" => document }.each do |pane, text|
    find("a[href='##{pane}']").click
    expect(find("##{pane}")).to have_content(text)
  end
  qc_expect_same_page
end

Then("all three are kept on the interest of {string}") do |name|
  [Note.last, Task.last, Document.last].each { |record| expect(record.owner).to eq(ma_eoi(name)) }
end

# ---------------------------------------------------------------- every item of a row's menu

Given("I hold the Approver role") do
  @admin.add_role(:approver)
end

# As MySQL holds the older ones: a JSON object. Every change of such an interest failed while the model still read the
# column as YAML
Given("the interest of {string} holds custom fields as MySQL stores them") do |name|
  ExpressionOfInterest.connection.execute("UPDATE expression_of_interests SET json_fields = '{\"source\": \"Referral\"}' WHERE id = #{ma_eoi(name).id}")
  expect(ma_eoi(name).json_fields).to eq("source" => "Referral")
end

When("I choose {string} in the row menu of {string}") do |label, name|
  visit(investment_opportunity_path(@io))
  within("#expression_of_interest_#{ma_eoi(name).id}") do
    click_button("Actions")
    find(".dropdown-menu.show .dropdown-item", text: /\A\s*#{label}/).click
  end
end

Then("each item of the row menu of {string} does its work:") do |name, table|
  table.hashes.each do |row|
    step(%(I choose "#{row['item']}" in the row menu of "#{name}"))
    find("#confirmModal button", text: /\A\s*#{row['confirm']}\s*\z/).click
    field, value = row["then"].split(" is ")
    eventually { expect(ma_eoi(name)[field].to_s).to eq(value) }
    # Said on the page, not an error page
    expect(page).to have_css("#user_alert, .alert", text: "interest of #{name}").or have_content("for #{name}")
    expect(ma_eoi(name).json_fields).to eq("source" => "Referral")
  end
end

When("I change the amount of {string} to {int} from its row menu") do |name, amount|
  step(%(I choose "Edit" in the row menu of "#{name}"))
  fill_in("expression_of_interest_amount", with: amount)
  click_button("Save")
  eventually { expect(ma_eoi(name).amount_cents).to eq(amount * 100) }
  expect(ma_eoi(name).json_fields).to eq("source" => "Referral")
end

When("I open the tab {string} under Manage") do |label|
  within("nav[role='tablist']") do
    click_link("Manage")
    find(".dropdown-menu.show .dropdown-item", text: /\A\s*#{label}/).click
  end
end

Then("Manage offers {string}, each with an icon and a line about it") do |names|
  within("nav[role='tablist']") do
    click_link("Manage")
    items = all(".dropdown-menu.show .dropdown-item")
    expect(items.map { |item| item.text.split("\n").first.strip }).to eq(names.split(", "))
    items.each do |item|
      expect(item).to have_css("i.ti")
      expect(item.text.split("\n").size).to be > 1
    end
    click_link("Manage")
  end
end

Then("the events calendar of the opportunity is shown") do
  expect(find("#calendar-tab.active")).to have_css(".events-calendar--embedded")
end

Then("the preview of the opportunity shows neither Manage nor the note {string}") do |text|
  visit(investment_opportunity_path(@io))
  expect(page).to have_content(@io.company_name)
  expect(page).to have_no_link("Manage")
  expect(page).to have_no_text(text)
  visit(notes_path(owner_id: @io.id, owner_type: "InvestmentOpportunity"))
  expect(page).to have_no_text(text)
end

Then("the notes list should hold {string}") do |text|
  expect(find("#notes-tab.active #notes_table_body")).to have_content(text)
end

When("I save an allocation of {int} in the open row of {string}") do |amount, name|
  fill_in(ma_field(name, "allocation_amount"), with: amount)
  within(ma_row(name)) { click_button("Save") }
  expect(ma_row(name)).to have_link("Change")
end

Then("{string} has {int} set by hand and keeps its custom fields") do |name, amount|
  eoi = ma_eoi(name)
  expect([eoi.allocation_amount_cents, eoi.allocation_manual, eoi.json_fields]).to eq([amount * 100, true, { "source" => "Referral" }])
end

Then("the interests grid shows {string} as {string} under Verified") do |name, text|
  visit(investment_opportunity_path(@io))
  expect(page).to have_css("#expression_of_interests th", text: "Verified")
  column = all("#expression_of_interests thead th").index { |th| th.text.include?("Verified") }
  expect(find("#expression_of_interest_#{ma_eoi(name).id}").all("td")[column]).to have_text(text, exact: true)
end

Then("the investor {string} has no Verified column") do |name|
  sr_sign_in(@lps[name][:user])
  visit(expression_of_interests_path(investment_opportunity_id: @io.id))
  expect(page).to have_css("#expression_of_interest_#{ma_eoi(name).id}")
  expect(page).to have_no_content(/verified/i)
end

Then("its empty Documents tab says so once") do
  find("a[href='#docs-tab']").click
  within("#docs-tab") do
    expect(page).to have_css("#documents_empty", text: "No documents here yet", count: 1)
    expect(page).to have_no_css("table#documents")
    expect(page).to have_no_text(/No records found|0 of 0|entries/)
    expect(page).to have_no_css(".pagination")
  end
end
