# Steps for features/startups/deals/deal_investor_crm.feature. The named investors, the row menu and the panel's
# task form come from deal_investor_row_actions_steps.rb.

Given('the deal investor {string} has these open tasks:') do |name, table|
  owner = named_deal_investor(name)
  table.hashes.each do |row|
    due_date = row["due"].present? ? Time.zone.today + row["due"].to_i.days : nil
    Task.create!(details: row["details"], due_date:, owner:, entity: owner.entity, for_entity: owner.entity,
                 user: @user, assigned_to: @user)
  end
end

# A grid cell. The name column is pinned, so rows are matched by row-id, not by their text
def crm_cell(name, field)
  find("#deals_list_grid .ag-row[row-id='deal_investor_#{named_deal_investor(name).id}'] [col-id='#{field}']", wait: 20)
end

Then('the {string} cell for {string} should show {string}') do |field, name, text|
  expect(crm_cell(name, field)).to have_text(text, wait: 15, normalize_ws: true)
end

When('I click {string} in the grid for {string}') do |label, name|
  @row_action_deal_investor = named_deal_investor(name)
  crm_cell(name, "next_task").click_on(label)
  expect(page).to have_selector("#{SIDEPANEL}.show", wait: 20)
end

When('I close the investor panel') do
  find("#{SIDEPANEL} .sidepanel-close-btn").click
  expect(page).to have_no_selector("#{SIDEPANEL}.show", wait: 10)
end

# --- Declining ---

When('I change the status of {string} to {string} in the grid') do |name, status|
  crm_cell(name, "status").double_click
  # AG Grid's select editor: open its list, then pick
  picker = find("#deals_list_grid .ag-cell-inline-editing .ag-picker-field-wrapper", wait: 10)
  picker.click if page.has_no_css?(".ag-select-list-item", wait: 1)
  find(".ag-select-list-item", text: status, exact_text: true).click
end

When('I give the decline reason {string} with the comment {string}') do |reason, comment|
  within("#declineReasonModal.show") do
    select(reason, from: "grid_decline_reason")
    fill_in("grid_decline_comment", with: comment)
    click_on("Mark Declined")
  end
  expect(page).to have_no_css("#declineReasonModal.show", wait: 10)
end

# Set by script, as a paste of that length; the box's own maxlength would otherwise cut the longer one
When('I try to decline for {string} with a comment of {int} characters over several lines') do |reason, length|
  @decline_comment = "line one\nline two\nline three\n".ljust(length, "x")
  within("#declineReasonModal.show") do
    select(reason, from: "grid_decline_reason")
    page.execute_script("document.getElementById('grid_decline_comment').value = #{@decline_comment.to_json}")
    click_on("Mark Declined")
  end
end

Then('the decline popup should say {string}') do |message|
  expect(find("#declineReasonModal.show [data-decline-error]", wait: 15)).to have_text(message)
end

Then('{string} should be declined with the whole comment') do |name|
  expect(page).to have_no_css("#declineReasonModal.show", wait: 15)
  expect(named_deal_investor(name).reload).to have_attributes(status: "Declined", decline_comment: @decline_comment)
end

When('I cancel the decline reason') do
  within("#declineReasonModal.show") { click_on("Cancel") }
  expect(page).to have_no_css("#declineReasonModal.show", wait: 10)
end

Then('{string} should be declined for {string} with the comment {string}') do |name, reason, comment|
  deal_investor = named_deal_investor(name)
  poll_until_committed(10) { deal_investor.reload.status == "Declined" }
  expect(deal_investor.reload).to have_attributes(status: "Declined", decline_reason: reason)
  expect(deal_investor.decline_comment.to_s).to eq(comment)
end

Then('{string} should still be {string}') do |name, status|
  expect(named_deal_investor(name).reload.status).to eq(status)
end

Then('the decline reasons card should count {int} investor') do |count|
  expect(page).to have_css("#decline_reasons_card", text: "(#{count} investor)", visible: :all, wait: 15)
end

When('I save the panel form with status {string} and no reason') do |status|
  within(SIDEPANEL) do
    select(status, from: "deal_investor_status")
    find("#saveButton").click
  end
end

When('I save the panel form with status {string} and reason {string}') do |status, reason|
  within(SIDEPANEL) do
    select(status, from: "deal_investor_status")
    select(reason, from: "deal_investor_decline_reason")
    find("#saveButton").click
  end
end

Then('the panel form should say a decline reason is needed') do
  expect(find(SIDEPANEL)).to have_text("is needed to mark an investor Declined", wait: 15)
  expect(@row_action_deal_investor.reload.status).to eq("Active")
end

When('I open the edit form from the panel') do
  within(SIDEPANEL) do
    find(".show_deal_investor", visible: :all, wait: 15)
    find(".show_details_link", match: :first).click
    expect(page).to have_css(".show_deal_investor.show", text: "Terms", wait: 10)
    click_on("Edit", match: :first)
    expect(page).to have_css("#saveButton", wait: 15)
  end
end

Then('{string} should have no decline reason') do |name|
  deal_investor = named_deal_investor(name)
  poll_until_committed(10) { deal_investor.reload.status == "Active" }
  expect(deal_investor.reload).to have_attributes(status: "Active", decline_reason: nil, decline_comment: nil)
end

Given('{string} was declined for {string}') do |name, reason|
  named_deal_investor(name).update!(status: "Declined", decline_reason: reason)
end

# --- Nudging ---

# An approved user of the investor who can see the deal
def add_deal_contact(name, email, email_enabled: true, tag_list: nil)
  investor = named_deal_investor(name).investor
  user = FactoryBot.create(:user, entity: investor.investor_entity, email:, first_name: "Deal", last_name: "Contact")
  InvestorAccess.create!(investor:, user:, email:, first_name: "Deal", last_name: "Contact", approved: true,
                         entity_id: investor.entity_id, granted_by: @user.id, email_enabled:, tag_list:)
  AccessRight.find_or_create_by!(owner: @deal, entity_id: @deal.entity_id, access_to_investor_id: investor.id)
  investor.investor_entity.permissions.set(:enable_deals)
  investor.investor_entity.save!
  user.reload
end

Given('{string} has a deal contact {string}') { |name, email| add_deal_contact(name, email) }

Given('{string} has a deal contact {string} with emails switched off') do |name, email|
  add_deal_contact(name, email, email_enabled: false)
end

Given('{string} has a deal contact {string} following only {string}') do |name, email, topic|
  add_deal_contact(name, email, tag_list: topic)
end

When('I tick {string} and {string} and click Bulk Nudge') do |first, second|
  [first, second].each do |name|
    find("#deals_list_grid .ag-row[row-id='deal_investor_#{named_deal_investor(name).id}'] .ag-selection-checkbox", wait: 20).click
  end
  find("#bulk-actions").click_on("Bulk Nudge")
  expect(page).to have_css("#bulkNudgeModal.show", wait: 20)
end

Then('the nudge popup should email {string} and skip {string}') do |email, skipped|
  within("#bulkNudgeModal.show") do
    expect(page).to have_text("Nudge 1 investor")
    expect(page).to have_text(email)
    expect(page).to have_no_text("off@asha.example")
    expect(find("[data-nudge-investor='#{named_deal_investor(skipped).id}']")).to have_text("Skipped")
  end
end

When('I send the nudge') do
  ActionMailer::Base.deliveries.clear
  within("#bulkNudgeModal.show") { click_on("Send Nudge") }
  expect(page).to have_text("Nudge sent to 1 investor.", wait: 20)
end

Then('only {string} should be nudged, addressed to {string}') do |email, name|
  nudge = Nudge.last
  expect(Nudge.count).to eq(1)
  expect(nudge).to have_attributes(to: email, item: named_deal_investor(name), user: @user)
  expect(nudge.msg_body.to_plain_text).to include("Dear #{name},")
  poll_until_committed(5) { ActionMailer::Base.deliveries.any? }
  expect(ActionMailer::Base.deliveries.flat_map(&:to)).to eq([email])
end

When('I open the users of {string} from the nudge popup') do |name|
  find("#bulkNudgeModal.show [data-nudge-investor='#{named_deal_investor(name).id}']").click_on("Open Users")
end

Then('the panel should show the Users tab of {string}') do |name|
  expect(page).to have_css("#{SIDEPANEL}.show #users-tab-di-#{named_deal_investor(name).id}.active", wait: 30)
  expect(page).to have_no_css("#bulkNudgeModal.show")
end

# --- The task board in the panel ---

When('I open the tasks of {string} from the grid') do |name|
  @row_action_deal_investor = named_deal_investor(name)
  crm_cell(name, "next_task").find("a").click
  expect(page).to have_css("#{SIDEPANEL} #tasks", wait: 30)
end

When('I switch the Tasks tab to {string}') do |view|
  within("#{SIDEPANEL} .task_header") { click_on(view) }
  expect(page).to have_css("#{SIDEPANEL} #{view == 'Board' ? '.task-board' : '#tasks'}", wait: 20)
end

Then('the investor panel should still be open on the deal') do
  expect(page).to have_css("#{SIDEPANEL}.show")
  expect(page).to have_current_path(deal_path(@deal), ignore_query: true)
end

When('I add the task {string} from the board') do |details|
  within(SIDEPANEL) { find(".task_header").click_on("New Task") }
  step %(I fill in the task details with "#{details}" and save)
end

When('I delete the {string} card from the board') do |details|
  within(SIDEPANEL) do
    card = find(".task-board-card", text: details)
    card.find("[aria-label='Task actions']").click
    card.click_on("Delete")
  end
  # The shared confirmation, which has to come up over the panel
  find("#confirmModal.show", wait: 10).click_on("Proceed")
end

When('I choose {string} from the board actions') do |item|
  within("#{SIDEPANEL} .task_header") do
    click_on("Actions")
    click_on(item)
  end
  # The reload replaces the board, so wait for the open menu to go with it
  expect(page).to have_no_css("#{SIDEPANEL} .task_header .dropdown-menu.show", wait: 15)
end

Then('the panel should list the task {string}') do |details|
  expect(find("#{SIDEPANEL} #tasks_body", wait: 15)).to have_text(details)
end

# --- The investor side ---

When('I sign in as {string} and fetch the deal investor {string}') do |email, name|
  Object.new.extend(Warden::Test::Helpers).login_as(User.find_by!(email:), scope: :user)
  visit(deal_investor_path(named_deal_investor(name), format: :json))
end

Then('the response should name {string} but not mention {string}') do |name, secret|
  expect(page).to have_text(name)
  expect(page.html).not_to include(secret)
  expect(page.html).not_to include("decline_reason")
end

When('I open the audit trail of {string}') do |name|
  visit(deal_investor_path(named_deal_investor(name), audit_trail: true))
  # The trail is on the page, so what is missing from it was left out rather than not loaded
  expect(page).to have_css("[id^='audit-timeline-']", visible: :all, wait: 20)
end

Then('the audit trail should mention {string}') do |text|
  expect(page.html).to include(text)
end

Then('the audit trail should not mention {string}') do |text|
  expect(page.html).not_to include(text)
end

Then('the investor should not be able to nudge') do
  visit(root_path)
  ids = [@named_deal_investors.values.first.id]
  status = page.evaluate_async_script(<<~JS, @deal.id, ids)
    const [dealId, ids, done] = arguments
    fetch('/deal_investors/bulk_nudge', { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-CSRF-Token': document.querySelector('meta[name="csrf-token"]')?.content },
      body: JSON.stringify({ deal_id: dealId, ids: ids, subject: 'x', message: 'x' }) }).then(r => done(r.redirected ? 'refused' : String(r.status)))
  JS
  expect(status).not_to eq("200")
  expect(Nudge.count).to eq(0)
end
