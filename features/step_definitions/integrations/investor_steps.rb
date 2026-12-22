# Steps moved from features/step_definitions/shared/investor.rb (2026-12-08): the ones used mostly by features under
# features/integrations/. Helpers they call stay in features/step_definitions/shared/investor.rb.

Given('the esign provider is {string}') do |esign_provider|
  entity_setting = @entity.entity_setting
  entity_setting.update(esign_provider: esign_provider)
end

Given('the entity_setting has {string}') do |args|
  key_values(@entity.entity_setting, args)
  @entity.entity_setting.save!
end

# A full address from before smart email filing; new values are only a name, so the check is skipped as for a saved one
Given('the entity_setting has an old mailbox {string}') do |address|
  @entity.entity_setting.update_columns(mailbox: address)
end

Given('there is an incoming email sent for this investor {string}') do |args|
  @incoming_email = FactoryBot.build(:incoming_email)
  key_values(@incoming_email, args)

  # H2: with the webhook token, as the configured SendGrid Inbound Parse URL sends it. The app server
  # runs in this process, so the stubbed credential applies to it (SendgridInboundTestToken).
  stub_sendgrid_inbound_tokens
  rails_app_url = "#{Capybara.app_host}/incoming_emails/sendgrid?#{{ token: SendgridInboundTestToken::TOKEN }.to_query}"

  # Construct the request payload
  email_payload = {
    "text" => @incoming_email.body,
    "html" => @incoming_email.body,
    "sender_ip" => "209.85.218.49",
    "headers" => "Content-Type: multipart/alternative; boundary=\"000000000000015679062ad824de\"\nDKIM-Signature: v=1; ...", # Truncated for brevity
    "SPF" => "pass",
    "envelope" => { "to" => [@incoming_email.to], "from" => @incoming_email.from }.to_json,
    "attachments" => "0",
    "to" => @incoming_email.to,
    "subject" => @incoming_email.subject,
    "spam_score" => "-0.1",
    "spam_report" => "Spam detection software has NOT identified this email as spam.",
    "charsets" => { "to" => "UTF-8", "from" => "UTF-8", "subject" => "UTF-8", "text" => "utf-8", "html" => "utf-8" }.to_json,
    "dkim" => { "@gmail.com" => "pass" }.to_json,
    "from" => @incoming_email.from
  }

  # Convert payload to JSON
  json_payload = email_payload.to_json

  # Create URI object
  uri = URI.parse(rails_app_url)

  # Send HTTP POST request
  http = Net::HTTP.new(uri.host, uri.port)
  request = Net::HTTP::Post.new(uri.request_uri, { 'Content-Type' => 'application/json' })
  request.body = json_payload

  # Execute request and print response
  response = http.request(request)
  expect(response.code).to eq("200")
end

Then('the email should be {string} to the investor') do |added|
  expect(IncomingEmail.count).to be >= 1
  last_incoming_email = IncomingEmail.last
  expect(last_incoming_email.from).to eq(@incoming_email.from)
  expect(last_incoming_email.subject).to eq(@incoming_email.subject)
  if added == "true"
    expect(last_incoming_email.owner).to eq(@investor)
  else
    expect(last_incoming_email.owner).not_to eq(@investor)
  end
end
