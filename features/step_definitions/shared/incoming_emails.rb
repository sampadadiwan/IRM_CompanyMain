# Shared helper: builds a SendGrid-style multipart payload and POSTs it to the sendgrid endpoint.
# Returns the Rack::Test response.
# H2: posts with the webhook token on the URL, as the configured SendGrid Inbound Parse URL does, and
# stubs the credential to accept it (SendgridInboundTestToken), so these features pass with
# SENDGRID_INBOUND_ENFORCE=1. token: nil posts without one; basic_password: sends a Basic auth
# password instead (the other URL form SendGrid supports); headers: false omits the raw headers.
def post_to_sendgrid(to:, from:, subject:, body:, message_id: nil, attachments: {},
                     token: SendgridInboundTestToken::TOKEN, basic_password: nil, headers: true,
                     cc: nil, envelope: nil, dkim_domain: nil, extra_headers: "", html: true)
  stub_sendgrid_inbound_tokens
  # Attachments from senders the firm does not know go to the support user (H2-6)
  ensure_sendgrid_fallback_author if attachments.any?

  headers_string = "Content-Type: text/plain\n"
  headers_string += "Message-ID: <#{message_id}>\n" if message_id.present?

  payload = {
    "from"        => from,
    "to"          => to,
    "subject"     => subject,
    "text"        => body,
    "html"        => "<div>#{body}</div>",
    "headers"     => headers_string,
    "attachments" => attachments.size.to_s
  }
  payload["headers"] += extra_headers
  payload["cc"] = cc if cc
  # html: false is a plain-text email, which SendGrid posts without an html part
  payload.delete("html") unless html
  # Where the mail server really delivered it, the only place a BCC'd address appears
  payload["envelope"] = envelope.to_json if envelope
  payload.delete("headers") unless headers
  # SendGrid's own sender checks, sent with every Inbound Parse post. Deal ingest accepts a sender only when SPF or
  # DKIM passes (M19, OWASP review 2026-11), so a post without them is not what SendGrid sends for genuine mail.
  if headers
    payload["SPF"] = "pass"
    payload["dkim"] = "{@#{dkim_domain || from.to_s[/@([^\s>]+)/, 1]} : pass}"
  end

  attachments.each do |key, file|
    payload[key] = file
  end

  session = Rack::Test::Session.new(Rack::MockSession.new(Rails.application))
  session.basic_authorize("sendgrid", basic_password) if basic_password.present?
  path = "/incoming_emails/sendgrid"
  path += "?#{{ token: }.to_query}" if token.present?
  session.post path, payload
  session
end

# ─── Steps used by incoming_email.feature ────────────────────────────────────

Given('there is an incoming email addressed to this investor from {string} with subject {string}') do |from, subject|
  @last_message_id = nil
  @last_session = post_to_sendgrid(
    to:      RecordEmailAddress.for(@investor).full_address,
    from:    from,
    subject: subject,
    body:    "Test email body"
  )
  expect(@last_session.last_response.status).to eq(200)
end

Given('there is an incoming email addressed to this investor from {string} with subject {string} and attachment {string}') do |from, subject, filename|
  file_path = Rails.public_path.join("sample_uploads", filename)
  attachments = { "attachment1" => Rack::Test::UploadedFile.new(file_path, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet") }
  @last_session = post_to_sendgrid(
    to:          RecordEmailAddress.for(@investor).full_address,
    from:        from,
    subject:     subject,
    body:        "Test email body",
    attachments: attachments
  )
  expect(@last_session.last_response.status).to eq(200)
end

Given('there is an incoming email addressed to this investor from {string} with subject {string} and message id {string}') do |from, subject, message_id|
  @last_message_id = message_id
  @last_sendgrid_payload = { to: RecordEmailAddress.for(@investor).full_address, from: from, subject: subject, body: "Test body", message_id: message_id }
  @last_session = post_to_sendgrid(**@last_sendgrid_payload)
  expect(@last_session.last_response.status).to eq(200)
end

Given('the same SendGrid payload is submitted again') do
  expect(@last_sendgrid_payload).to be_present, "No previous SendGrid payload recorded — call the previous step first"
  @last_session = post_to_sendgrid(**@last_sendgrid_payload)
  expect(@last_session.last_response.status).to eq(200)
end

Then('the email should be linked to the investor') do
  incoming = IncomingEmail.last
  expect(incoming).to be_present
  expect(incoming.owner).to eq(@investor)
end

Then('the email should have {int} document(s) attached') do |count|
  incoming = IncomingEmail.last
  expect(incoming.documents.count).to eq(count)
end

Then('only {int} incoming email record(s) should exist with subject {string}') do |count, subject|
  expect(IncomingEmail.where(subject: subject).count).to eq(count)
end

# ─── Steps used by commitments feature ───────────────────────────────────────

When('we receive an incoming email {string} for the commitments from sendgrid') do |string|
  @commitment = CapitalCommitment.last

  args = string.split(';').map { |s| s.split('=') }.to_h
  attachment_file = args.delete('attachment')

  @incoming_email_data = FactoryBot.build(:incoming_email, from: "investor@example.com")
  key_values(@incoming_email_data, args.map { |k, v| "#{k}=#{v}" }.join(';'))

  to_address = RecordEmailAddress.for(@commitment).full_address
  attachments = {}

  if attachment_file.present?
    file_path = Rails.public_path.join('sample_uploads', attachment_file)
    attachments["attachment1"] = Rack::Test::UploadedFile.new(file_path, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
  end

  # A record's own address files by itself only where the webhook is verified (smart-email-filing)
  allow(EmailFiling).to receive(:enabled?).and_return(true)
  @last_session = post_to_sendgrid(
    to:          to_address,
    from:        @incoming_email_data.from,
    subject:     @incoming_email_data.subject,
    body:        @incoming_email_data.body,
    attachments: attachments
  )

  expect(@last_session.last_response.status).to eq(200)
end

Then('an incoming email is created for the commitments') do
  @incoming_email = IncomingEmail.last
  expect(@incoming_email).to be_present
  expect(@incoming_email.owner).to eq(@commitment)
end

Then('the documents are attached to the incoming email') do
  expect(@incoming_email.documents.count).to be > 0
end
