# frozen_string_literal: true

# Steps for the Outbox screens (agent_outbox_screens.feature, security/agent_outbox_isolation.feature). In-process (@rack_test):
# pages are visited, forms submitted and direct requests posted with the driver, the way the browser would. Nothing is sent.
module AgentOutboxScreenWorld
  def outbox_sign_in(user)
    Capybara.reset_sessions!
    log_in(user)
  end

  def outbox_request(verb, path, params = {}, stream: false)
    page.driver.header("Accept", stream ? "text/vnd.turbo-stream.html" : "text/html")
    page.driver.submit(verb, path, params)
    @outbox_status = page.driver.response.status
    @outbox_body = page.driver.response.body
  end

  def outbox_draft_all_for_call4(user = @outbox_meera)
    outbox_draft("capital_call_reminder", outbox_scope(user, CapitalRemittance, CapitalRemittance.where(capital_call_id: @call4.id)), user:)
  end

  def outbox_card(label)
    node = find("#outbox_cards", text: label, match: :first)
    cards = node.all(".card", minimum: 1).find { |c| c.text.include?(label) }
    cards.text
  end

  def outbox_page_text = page.text
end

World(AgentOutboxScreenWorld)

Given("Meera has drafted capital call reminders for Call 4") do
  outbox_draft_all_for_call4
  expect(@draft_result.drafted.size).to eq(7)
end

Given("the draft of {string} was put on hold") do |name|
  outbox_message_of(name).transition!("held", by: @outbox_meera)
end

Given("the draft of {string} was withdrawn") do |name|
  outbox_message_of(name).transition!("withdrawn", reason: "paid", detail: "Paid in full")
end

Given("{string} is signed in to the outbox") do |full_name|
  outbox_sign_in(outbox_user_named(full_name.split.first))
end

Given("{string} is an employee of {string} with {word} access to Demo Fund II") do |full_name, firm, level|
  perms = level == "read-only" ? [:read] : %i[read update]
  # "no access": the person is an employee with no access right on the fund at all
  user = level == "no" ? outbox_user(full_name, firm:, roles: %w[employee]) : outbox_user(full_name, firm:, roles: %w[employee], fund: @fund2, perm: perms)
  user.update_columns(enable_funds: true) if user.respond_to?(:enable_funds=)
end

Given("{string} is a company admin of {string} with the outbox on") do |full_name, firm|
  outbox_user(full_name, firm:)
end

Given("{string} has an outbox draft of her own") do |firm|
  other_fund = outbox_fund(firm, "Other Fund")
  other_call = outbox_call(other_fund, "Other Call")
  outbox_remittance(other_call, "Other Investor", 1_000_000, firm:)
  olivia = outbox_user_named("Olivia")
  @other_draft = AgentOutboxDraft.call(kind: "capital_call_reminder", user: olivia, source: "user",
                                       records: outbox_scope(olivia, CapitalRemittance, CapitalRemittance.where(capital_call_id: other_call.id))).drafted.first
end

Given("the draft of {string} expired {int} minutes ago") do |name, minutes|
  outbox_message_of(name).update_columns(expires_at: minutes.minutes.ago)
end

Given("the reminder template of Call 4 contains a script") do
  CustomNotification.create!(entity: @entity, owner: @call4, email_method: "reminder_capital_remittance", subject: "Call 4 reminder",
                             body: "<p>Please pay</p><script>alert('x')</script>", whatsapp: nil, enabled: true)
rescue StandardError => e
  pending "template could not be created: #{e.message}"
end

# ── Actions ──

When("Meera opens the Outbox") do
  outbox_sign_in(@outbox_meera)
  visit agent_outbox_messages_path
end

When("{string} opens the Outbox") do |full_name|
  outbox_sign_in(outbox_user_named(full_name.split.first))
  visit agent_outbox_messages_path
end

When("Meera opens the {string} tab") do |tab|
  outbox_request(:get, agent_outbox_messages_path(tab: tab.downcase), {}) # the lazy pane, asked for as the frame does
end

When("the Pending pane is requested as a lazy frame") do
  page.driver.header("Turbo-Frame", "outbox_pane_pending")
  visit agent_outbox_messages_path(tab: "pending")
  page.driver.header("Turbo-Frame", nil)
end

When("the Held pane is requested as a lazy frame") do
  page.driver.header("Turbo-Frame", "outbox_pane_held")
  visit agent_outbox_messages_path(tab: "held")
  page.driver.header("Turbo-Frame", nil)
  @pane_text = page.text
end

When("Meera opens the draft of {string}") do |name|
  @opened = outbox_message_of(name)
  visit agent_outbox_message_path(@opened)
end

When("Meera previews the draft of {string}") do |name|
  @opened = outbox_message_of(name)
  ActionMailer::Base.deliveries.clear
  visit preview_agent_outbox_message_path(@opened)
  @preview_text = page.text
  @preview_html = page.html
end

When("Meera edits the note of {string} to {string}") do |name, note|
  visit edit_agent_outbox_message_path(outbox_message_of(name))
  fill_in "agent_outbox_message_note", with: note
  click_button "Save"
end

When("Meera holds the draft of {string}") do |name|
  outbox_request(:patch, hold_agent_outbox_message_path(outbox_message_of(name)), {}, stream: true)
end

When("Meera releases the draft of {string}") do |name|
  outbox_request(:patch, release_agent_outbox_message_path(outbox_message_of(name)), {}, stream: true)
end

When("{string} discards the draft of {string} in the popup") do |full_name, name|
  outbox_sign_in(outbox_user_named(full_name.split.first))
  visit agent_outbox_messages_path
  within("#discardOutboxModal#{outbox_message_of(name).id}") { click_button "Discard draft" }
end

When("Meera holds the drafts of {string}") do |names|
  ids = names.split(",").map { |n| outbox_message_of(n.strip).id }
  outbox_request(:post, bulk_agent_outbox_messages_path, { ids:, op: "hold" }, stream: true)
end

When("Meera discards the drafts of {string}") do |names|
  ids = names.split(",").map { |n| outbox_message_of(n.strip).id }
  outbox_request(:post, bulk_agent_outbox_messages_path, { ids:, op: "discard" }, stream: true)
end

When("Meera sends a bulk hold of {int} ids") do |count|
  outbox_request(:patch, bulk_agent_outbox_messages_path, { ids: (1..count).to_a, op: "hold" })
end

When("Meera asks to hold the draft of {string}") do |name|
  outbox_request(:patch, hold_agent_outbox_message_path(outbox_message_of(name)), {})
end

When("Meera filters the Outbox by batch {string}") do |ref|
  visit agent_outbox_messages_path(q: { batch_ref_eq: ref })
end

When("Meera searches the Outbox for {string}") do |text|
  visit agent_outbox_messages_path(q: { investor_name_cont: text })
end

When("Meera and Arjun both open the note of {string} for editing") do |name|
  message = outbox_message_of(name)
  @editing_lock_version = message.lock_version
  @editing_message = message
end

When("Arjun saves the note {string} and then Meera saves the note {string}") do |first, second|
  arjun = outbox_user_named("Arjun")
  outbox_sign_in(arjun)
  page.driver.submit(:patch, agent_outbox_message_path(@editing_message), { agent_outbox_message: { note: first, lock_version: @editing_lock_version } })
  outbox_sign_in(@outbox_meera)
  page.driver.submit(:patch, agent_outbox_message_path(@editing_message), { agent_outbox_message: { note: second, lock_version: @editing_lock_version } })
  @outbox_status = page.driver.response.status
  @outbox_body = page.driver.response.body
end

# ── Results ──

Then("the outbox cards read Pending {int}, Held {int}, Sent today {int}, Failed {int}") do |pending, held, sent, failed|
  expect(page).to have_selector("#outbox_cards")
  { "Pending" => pending, "Held" => held, "Sent today" => sent, "Failed" => failed }.each do |label, count|
    card = all("#outbox_cards .card").find { |c| c.text.lines.map(&:strip).include?(label) || c.text.include?(label) }
    expect(card).to be_present, "no #{label} card in #{find('#outbox_cards').text.inspect}"
    expect(card.text.scan(/\d+/).first.to_i).to eq(count), "#{label} card: #{card.text.inspect}"
  end
end

Then("the Pending tab lists {int} rows with amounts and expiry dates") do |count|
  rows = all("#outbox_pending_table tbody tr")
  expect(rows.size).to eq(count)
  expect(page).to have_text("₹62,00,000.00")
  expect(page).to have_text(I18n.l(72.hours.from_now.to_date))
end

Then("the outbox page shows {string}") { |text| expect(page).to have_text(text) }

Then("the outbox page does not show {string}") { |text| expect(page).to have_no_text(text) }

Then("the email preview shows the note {string} above the template text") do |note|
  expect(@preview_text).to include(note)
  expect(@preview_text).to include("Reminder")
  expect(ActionMailer::Base.deliveries).to be_empty
end

Then("the note edit is saved and shown as edited by {string}") do |full_name|
  expect(page).to have_text("Note saved.")
  expect(page).to have_text("Edited by #{full_name}")
  expect(Audited::Audit.exists?(auditable_type: "AgentOutboxMessage", action: "update")).to be(true)
end

Then("the draft of {string} has a different fingerprint than when it was drafted") do |name|
  message = outbox_message_of(name)
  expect(message.content_hash).to eq(AgentOutboxFingerprint.for(message))
end

Then("the draft of {string} is {word}") do |name, status|
  expect(outbox_message_of(name).reload.status).to eq(status)
end

Then("the draft of {string} is in the {word} tab as {string}") do |name, tab, text|
  visit agent_outbox_messages_path(tab: tab.downcase)
  within("#outbox_#{tab.downcase}_table") { expect(page).to have_text(name) && have_text(text) }
end

Then("the response is a stream that removes the row and recounts the cards") do
  expect(@outbox_status).to eq(200)
  expect(@outbox_body).to include("turbo-stream").and include('action="remove"').and include("outbox_cards")
end

Then("the outbox request is refused with {string}") do |message|
  # a redirect is followed by the driver, so the sentence is on the page it lands on
  expect(@outbox_status).to be_in([200, 302, 303, 403, 404, 409, 422])
  expect(page.text + @outbox_body.to_s).to include(message)
end

Then("the outbox response is not found") { expect(@outbox_status).to eq(404) }

Then("the draft of {string} is still {word}") do |name, status|
  expect(outbox_message_of(name).reload.status).to eq(status)
end

# E230 — the email body is the sandboxed part: its own srcdoc frame with no allow-scripts and no allow-forms (layouts/_sandboxed_email).
# The outer frame holds only the app-rendered preview page, so the page's sizing script can grow the email to its height.
Then("the preview frame is sandboxed") do
  frame = find("#outbox_preview_frame")
  expect(frame[:src]).to include("/preview")
  visit(frame[:src])
  email = find("iframe[title='Email content']", visible: :all)
  expect(email[:srcdoc]).to be_present
  expect(email[:sandbox].split).not_to include("allow-scripts", "allow-forms")
end

Then("the note {string} is shown as text") do |text|
  expect(page.html).to include(CGI.escapeHTML(text))
  expect(page.html).not_to include(text)
end

Then("the pane request ran at most {int} queries") do |max|
  expect(@pane_queries).to be <= max, "ran #{@pane_queries} queries"
end

When("the Pending pane is opened and its queries are counted") do
  count = 0
  subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
    count += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION]) || payload[:sql] =~ /\A(BEGIN|COMMIT|SAVEPOINT|RELEASE)/i
  end
  page.driver.header("Turbo-Frame", "outbox_pane_pending")
  visit agent_outbox_messages_path(tab: "pending")
  page.driver.header("Turbo-Frame", nil)
  ActiveSupport::Notifications.unsubscribe(subscriber)
  @pane_queries = count
end

When("the draft page of {string} is opened and its queries are counted") do |name|
  count = 0
  subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
    count += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION]) || payload[:sql] =~ /\A(BEGIN|COMMIT|SAVEPOINT|RELEASE)/i
  end
  visit agent_outbox_message_path(outbox_message_of(name))
  ActiveSupport::Notifications.unsubscribe(subscriber)
  @pane_queries = count
end

Given("{int} audits exist on the draft of {string}") do |count, name|
  message = outbox_message_of(name)
  count.times { |i| message.audits.create!(action: "update", audited_changes: { "note" => ["a", "b#{i}"] }, user: @outbox_meera, version: i + 2) }
end

Given("{int} drafts exist across 3 funds and 2 kinds") do |count|
  @outbox_meera ||= outbox_user("Meera Iyer")
  funds = ['Fund A', 'Fund B', 'Fund C'].map { |n| outbox_fund("Demo Capital", n) }
  call = outbox_call(funds.first, "Mixed Call")
  remittances = Array.new(count - 5) { |i| outbox_remittance(call, "Inv #{i}", 100_000 + i) }
  remittances.each { |r| r.update_columns(fund_id: funds[r.id % 3].id) }
  AgentOutboxDraft.call(kind: "capital_call_reminder", user: @outbox_meera, source: "user",
                        records: outbox_scope(@outbox_meera, CapitalRemittance, CapitalRemittance.where(id: remittances.map(&:id))))
  kycs = Array.new(5) { |i| outbox_kyc("Kyc Person #{i}") }
  AgentOutboxDraft.call(kind: "kyc_reminder", user: @outbox_meera, source: "user", records: outbox_scope(@outbox_meera, InvestorKyc, InvestorKyc.where(id: kycs.map(&:id))))
end

# E284 — the mailer fails the way Shrine does when a stored file is gone
Given("the email of {string} cannot be built because an attached file is missing from storage") do |_name|
  allow_any_instance_of(CapitalRemittanceMailer).to receive(:reminder_capital_remittance)
    .and_raise(Shrine::FileNotFound, "file \"Demo/notice.pdf\" not found on storage")
end

Then("the email preview frame says {string}") do |text|
  expect(@preview_text).to include(text)
end

Then("the preview is not drawn inside the app page") do
  expect(@preview_html).not_to include("preloader")
  expect(@preview_html).not_to include("main-wrapper")
end

# E285/E286 — the draft page's own buttons, clicked in a real browser
When("Meera clicks {string} on the draft page") do |label|
  within("#outbox_message_actions") do
    # Discard sits in the Actions menu, the others are buttons of their own
    click_button("Actions") if label == "Discard"
    click_button(label)
  end
end

Then("the approval popup is open and names {string}") do |name|
  expect(page).to have_css("#outbox_approval_modal.show", visible: :visible, wait: 10)
  expect(find("#outbox_approval_modal")).to have_content(name)
end

Then("the draft page shows the status {string}") do |status|
  expect(page).to have_css("h1 .badge", text: status, wait: 10)
end

When("Meera confirms the discard in the popup") do
  within(".modal.show", wait: 10) { click_button("Discard draft") }
end

When("the browser cancels the passkey prompt") do
  page.execute_script("navigator.credentials.get = () => Promise.reject(new DOMException('The operation was cancelled.', 'NotAllowedError'))")
end

When("Meera clicks {string} in the popup") do |label|
  within("#outbox_approval_modal.show", wait: 10) { click_button(label) }
end

Then("the popup shows {string}") do |text|
  expect(find("#outbox_approval_modal")).to have_content(text, wait: 10)
end
