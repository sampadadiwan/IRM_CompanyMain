# Steps moved from features/step_definitions/funds/capital_call.rb (2026-12-08): the ones used mostly by features under
# features/core/. Helpers they call stay in features/step_definitions/funds/capital_call.rb.

Given('notification should be sent {string} to the remittance investors for {string}') do |sent, cn_args|
  cn = CustomNotification.new
  key_values(cn, cn_args)

  @capital_call.capital_remittances.each do |cr|
    user = cr.investor.investor_accesses.approved.first.user
    open_email(user.email)
    puts "Checking email for #{user.email} with email_method: #{cn.email_method}, subject: #{current_email&.subject}"
    if sent == "true"
      expect(current_email.subject).to include @capital_call.custom_notification(cn.email_method).subject
    else
      current_email.should be_nil
    end
  end
end

Given('there is a custom notification {string} in place for the Call') do |args|
  @capital_call = CapitalCall.last
  @custom_notification = CustomNotification.build(entity: @entity, body: Faker::Lorem.paragraphs.join(". "), whatsapp: Faker::Lorem.sentences.join(". "), owner: @capital_call)
  key_values(@custom_notification, args)
  @custom_notification.save!
end

Given('there is a custom notification {string} in place for the Fund for Calls') do |args|
  @capital_call = CapitalCall.last
  @custom_notification = CustomNotification.build(entity: @entity, body: Faker::Lorem.paragraphs.join(". "), whatsapp: Faker::Lorem.sentences.join(". "), owner: @fund, for_type: "CapitalCall")
  key_values(@custom_notification, args)
  @custom_notification.save!
end

Then('the remittance investors should receive an email with subject including {string}') do |expected_subject|
  @capital_call.capital_remittances.each do |cr|
    user = cr.investor.investor_accesses.approved.first.user
    open_email(user.email)
    expect(current_email).not_to be_nil
    expect(current_email.subject).to include expected_subject
  end
end

# Covers notify_capital_remittance.html.erb's <% else %> branch (no @custom_notification) —
# the hardcoded `l @capital_remittance.capital_call.due_date` line, distinct from the
# custom_notifications/mail partial exercised by the placeholder-substitution scenarios above.
Then('the remittance investors should receive an email with the due date shown as Mon dd, yyyy') do
  expected = I18n.l(@capital_call.due_date, format: :email, locale: :en)
  @capital_call.capital_remittances.each do |cr|
    user = cr.investor.investor_accesses.approved.first.user
    open_email(user.email)
    expect(current_email).not_to be_nil
    expect(current_email.body.to_s).to include(expected)
  end
end

Given('there is a custom notification with placeholders in place for the Call with email_method {string}') do |email_method|
  @capital_call = CapitalCall.last
  @custom_notification = CustomNotification.create!(
    entity: @entity,
    owner: @capital_call,
    email_method: email_method,
    subject: "Capital Call with Placeholders",
    body: "Dear {{user_full_name}}, {{investor_name}} of {{fund_name}}. Call: {{capital_call_name}}, amount {{call_amount}}, due {{due_date}}. Folio {{folio_id}}, commitment {{committed_amount}}, remittance {{remittance_amount}}. Unknown: {{not_a_real_placeholder}}.",
    whatsapp: "Placeholder test",
    enabled: true
  )
end

Then('the capital remittance notification placeholders are resolved correctly') do
  @custom_notification.should_not be_nil

  @capital_call.capital_remittances.each do |cr|
    cr.investor.notification_users(@fund).each do |user|
      open_email(user.email)
      expect(current_email).not_to be_nil
      body = current_email.body.to_s

      # Known CapitalRemittanceMailer placeholders resolved
      expect(body).not_to include("{{user_full_name}}")
      expect(body).not_to include("{{investor_name}}")
      expect(body).not_to include("{{fund_name}}")
      expect(body).not_to include("{{capital_call_name}}")
      expect(body).not_to include("{{call_amount}}")
      expect(body).not_to include("{{due_date}}")
      expect(body).not_to include("{{folio_id}}")
      expect(body).not_to include("{{committed_amount}}")
      expect(body).not_to include("{{remittance_amount}}")

      # {{due_date}} resolves via I18n.l(..., format: :email, locale: :en), same Mon dd, yyyy
      # shape as every other outgoing-email date — never the site's own date.formats.default.
      expect(body).to include(I18n.l(@capital_call.due_date, format: :email, locale: :en))

      # Unknown placeholder preserved
      expect(body).to include("{{not_a_real_placeholder}}")
    end
  end
  clear_emails
end
