# Steps for: features/core/notification_queued_badge.feature
#
# The signed-in user is an investor's contact, and another firm (the fund manager) notifies them: only
# then does their own email switch decide (a firm's own staff are always emailed). Rows are built
# directly with a chosen created_at, as the test environment sends inline, with no delay.

Given("another fund manager sends KYC notices to me with my email {string}") do |state|
  @sender = FactoryBot.create(:entity, entity_type: "Investment Fund", name: "Queue Test Fund")
  investor = FactoryBot.create(:investor, entity: @sender, investor_entity: @user.entity, investor_name: "Queue Investor")
  @queue_access = InvestorAccess.create!(investor:, user: @user, entity_id: @sender.id, email: @user.email, approved: true,
                                         first_name: @user.first_name, last_name: @user.last_name,
                                         email_enabled: state == "on")
  @queue_kyc = FactoryBot.create(:investor_kyc, entity: @sender, investor:)
end

Given("my email is switched {string} for the fund manager") do |state|
  @queue_access.update!(email_enabled: state == "on")
end

Given("the fund manager's emails are delayed by up to {int} seconds") do |seconds|
  @sender.entity_setting.update!(email_delay_seconds: seconds)
end

Given("the fund manager's KYC template has an empty body") do
  template = FactoryBot.create(:custom_notification, entity: @sender, owner: @sender, email_method: "notify_kyc_required", enabled: true)
  # What the editor saves when all its text is deleted; written directly as the form may refuse it
  template.update_columns(body: "<div><br></div>")
end

Given("a KYC notice was sent to me {int} seconds ago") do |seconds|
  event = InvestorKycNotifier.with(record: @queue_kyc, entity_id: @sender.id, email_method: "notify_kyc_required", msg: "KYC needed")
  event.save!
  @queue_notice = InvestorKycNotifier::Notification.create!(event:, recipient: @user, created_at: seconds.seconds.ago)
end

Given("the email of my notice has gone out") { @queue_notice.update!(email_sent: true) }

Given("the email of my notice was skipped") { @queue_notice.update!(skip_reason: "Missing required attachment(s): W-9") }

Given("the email check raises an error") do
  allow_any_instance_of(InvestorKycNotifier::Notification).to receive(:email_enabled).and_raise("policy broke")
end

Then("the delivery badge of my notice should read {string}") do |text|
  visit(notifications_path(all: true))
  row = page.find("tr#noticed_notification_#{@queue_notice.id}, tr[id$='notification_#{@queue_notice.id}']")
  expect(row.all("td")[4].text.strip).to eq(text)
end

Then("the detail page of my notice should show {string}") do |text|
  # debug: without it a recipient is redirected to the record
  visit(notification_path(@queue_notice, debug: true))
  expect(page).to have_css("td", exact_text: text, normalize_ws: true)
end

Then("the notice tool should report {int} minutes in the queue") do |minutes|
  expect(ListNotificationsTool.row(@queue_notice.reload)[:email_queued_up_to_minutes]).to eq(minutes)
end

Then("the notice tool should report nothing in the queue") do
  expect(ListNotificationsTool.row(@queue_notice.reload)).not_to have_key(:email_queued_up_to_minutes)
end
