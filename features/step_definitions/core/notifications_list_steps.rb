# Steps for: features/core/notifications_list_formats.feature
#
# Builds received notifications straight from Noticed (the pattern in email_bounce_tracking_steps.rb)
# and requests the list with a chosen Accept header, the way a browser, a bare fetch() or the mobile
# app would. Received view only (no entity_id): the Sent view filters on MySQL-only JSON_UNQUOTE SQL
# that the sqlite test database cannot run.

module NotificationsListSteps
  def self.create_notifications(entity, recipient, count, unread: count, emailed: 0, record: entity)
    Array.new(count) do |i|
      event = Noticed::Event.create!(record: record, params: { entity_id: entity.id })
      Noticed::Notification.create!(
        event: event, recipient: recipient,
        read_at: (i < unread ? nil : Time.zone.now),
        email_sent: i < emailed
      )
    end
  end
end

Given("the user has {int} received notifications, {int} unread and {int} with an email sent") do |count, unread, emailed|
  NotificationsListSteps.create_notifications(@entity, @user, count, unread: unread, emailed: emailed)
end

Given("the user has {int} received notifications about an investor KYC") do |count|
  @notified_kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor)
  NotificationsListSteps.create_notifications(@entity, @user, count, record: @notified_kyc)
end

Given("the user has {int} received notification about another record") do |count|
  NotificationsListSteps.create_notifications(@entity, @user, count, record: @entity)
end

Given("another user of the firm has {int} received notifications") do |count|
  other = FactoryBot.create(:user, entity: @entity)
  NotificationsListSteps.create_notifications(@entity, other, count)
end

When("I fetch the notifications page {string} accepting {string}") do |path, accept|
  path = path.sub("<kyc_id>", @notified_kyc.id.to_s) if @notified_kyc
  page.driver.header("Accept", accept)
  visit(path)
end

Then("the notifications page should answer {int}") do |status|
  expect(page.status_code).to eq(status), page.source.to_s[0, 300]
end

Then("the notifications page should not answer 500") do
  expect(page.status_code).to be < 500
end

# "Total 3, Unread 1": each named card must show that number
Then("the notification cards should read {string}") do |expected|
  expected.split(",").map(&:strip).each do |pair|
    label, value = pair.rpartition(" ").values_at(0, 2)
    card = page.find("h6.card-subtitle", exact_text: label).find(:xpath, "..")
    expect(card.find("h3").text.strip).to eq(value), "card #{label}: expected #{value}"
  end
end

Then("I should not see the notification cards") do
  expect(page).to have_no_css("h6.card-subtitle", exact_text: "Email sent")
end

Then("I should see {int} notification rows") do |count|
  expect(page).to have_css("table#notifications tbody tr", count: count)
end

Then("the notifications response should be a JSON list of {int} notifications") do |count|
  body = JSON.parse(page.source)
  expect(body).to be_a(Array)
  expect(body.length).to eq(count)
end
