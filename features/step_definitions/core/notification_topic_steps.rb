# Steps for features/core/commitment_notification_topic.feature, features/core/notification_topic_imports.feature
# and the topic scenarios of the Onboard Stakeholder wizard / import (InvestorAccess#tag_list).

# The stakeholder's approved contacts, oldest first, get one row's topics each (a blank cell = no topics)
Given("the stakeholder's contacts are set to the notification topics") do |table|
  accesses = @investor.investor_accesses.approved.order(:id).to_a
  rows = table.hashes
  expect(accesses.size).to eq(rows.size), "#{accesses.size} contacts for #{rows.size} topic rows"
  @contacts_by_topics = accesses.zip(rows).to_h do |access, row|
    access.update!(tag_list: row["topics"].presence)
    [row["topics"].to_s, access.email]
  end
end

def contact_emails_set_to(*topics)
  topics.map { |topic| @contacts_by_topics.fetch(topic) }
end

Then("the commitment document's {string} list should be the contacts set to {string}, {string}") do |_label, *topics|
  expect(@document.notification_users.map(&:email)).to match_array(contact_emails_set_to(*topics))
end

# Every contact is checked: those set to `topics` must have the email, the others must not
Then('the email {string} should reach only the contacts set to {string}, {string}') do |subject, *topics|
  expect_email_reaches_only(subject, contact_emails_set_to(*topics))
end

Then('the email {string} should reach only the contacts set to {string}, {string}, {string}') do |subject, *topics|
  expect_email_reaches_only(subject, contact_emails_set_to(*topics))
end

def expect_email_reaches_only(subject, expected)
  reached = ActionMailer::Base.deliveries.select { |mail| mail.subject.to_s.include?(subject) }.flat_map(&:to).uniq
  @contacts_by_topics.each_value do |email|
    if expected.include?(email)
      expect(reached).to include(email), "#{email} did not get \"#{subject}\" (got: #{reached.inspect})"
    else
      expect(reached).not_to include(email), "#{email} got \"#{subject}\" though not subscribed to it"
    end
  end
end

Then('the notification topics offered should include {string}') do |topic|
  expect(InvestorAccessesHelper::NOTIFICATION_TOPICS).to have_key(topic)
  expect(Document.new(owner_type: "CapitalCommitment").notification_topic).to eq(topic)
end

# ── Imports ──────────────────────────────────────────────────────────────────

Given('my firm has the stakeholders {string}') do |names|
  names.split(",").map(&:strip).each do |name|
    Investor.create!(entity: @entity, investor_name: name, primary_email: "#{name.parameterize}@example.com", category: Investor.INVESTOR_CATEGORIES(@entity).first)
  end
end

IMPORT_SERVICES = { "InvestorAccess" => "ImportInvestorAccessService", "InvestorAdvisor" => "ImportInvestorAdvisorService" }.freeze

# Built like the onboarding sheet (an onboarding import sheet with the rows): headers as given, cells as text
Given('a {string} import sheet with the rows') do |_type, table|
  step 'an onboarding import sheet with the rows', table
end

When('the {string} sheet is imported') do |type|
  @import_upload = ImportUpload.create!(entity: @entity, owner: @entity, user: @user, name: "#{type} import", import_type: type,
                                        import_file: File.open(@onboarding_sheet_path))
  Chewy.strategy(:bypass) do
    File.open(@onboarding_sheet_path) { |file| IMPORT_SERVICES.fetch(type).constantize.call(import_file: file, import_upload: @import_upload) }
  end
  @import_upload.reload
end

def access_on(email, name)
  @entity.investors.find_by!(investor_name: name).investor_accesses.find_by!(email:)
end

Then('{string} on {string} should have the notification topics {string}') do |email, name, topics|
  expect(access_on(email, name).tag_list).to eq(topics)
end

Then('{string} on {string} should have no notification topics') do |email, name|
  expect(access_on(email, name).tag_list).to be_blank
end

Then('{string} should have no user {string}') do |name, email|
  expect(@entity.investors.find_by!(investor_name: name).investor_accesses.exists?(email:)).to eq(false)
end

Then('there should be no investor advisor {string}') do |email|
  expect(InvestorAdvisor.exists?(email:)).to eq(false)
end

# ── Onboard Stakeholder (wizard and import) ─────────────────────────────────

Then('the stakeholder {string} user {string} should have the notification topics {string}') do |name, email, topics|
  expect(onboarded_investor(name).investor_accesses.find_by!(email:).tag_list).to eq(topics)
end

Then('the stakeholder {string} user {string} should have no notification topics') do |name, email|
  expect(onboarded_investor(name).investor_accesses.find_by!(email:).tag_list).to be_blank
end
