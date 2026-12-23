# frozen_string_literal: true

# Steps for smart email filing (openspec/changes/smart-email-filing/business-rules.md, "Shared setup"): Acme Capital
# with Anita (company admin) and Ravi (an employee who can see Meera, not Oak Trust), and Birch Partners.
# Emails arrive as SendGrid posts them (post_to_sendgrid); everything a person does is done on the screen.
module EmailFilingWorld
  FILE = "public/sample_uploads/sample_kyc1.pdf"

  def ef = @ef ||= {}

  def ef_firm(name)
    ef[name] ||= FactoryBot.create(:entity, name:, entity_type: "Investment Fund").tap do |entity|
      %i[enable_investors enable_kycs enable_funds enable_documents].each { |flag| entity.permissions.set(flag) }
      entity.save!(validate: false)
      entity.create_entity_setting! unless entity.entity_setting
    end
  end

  def ef_user(first, last, email, firm, roles)
    ef[first] ||= FactoryBot.create(:user, entity: firm, first_name: first, last_name: last, email:).tap do |user|
      roles.each { |role| user.add_role(role) }
      user.reload
    end
  end

  def ef_stakeholder(name, primary_email)
    ef[name] ||= FactoryBot.create(:investor, entity: ef_firm("Acme Capital"), investor_name: name, primary_email:, category: "LP",
                                              investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Family", primary_email:))
  end

  def ef_kyc(name, investor = ef["Meera Shah"])
    kyc = IndividualKyc.new(entity: investor.entity, investor:, full_name: name, kyc_type: "individual")
    kyc.save!(validate: false)
    # A commitment in Fund I: an employee sees the KYCs committed to a fund they have access to
    commitment = FactoryBot.create(:capital_commitment, fund: ef["Fund I"], investor:, investor_kyc: kyc, unit_type: "Series A",
                                                        folio_id: "F1-#{kyc.id}")
    ef["commitment of #{name}"] = commitment
    ef["KYC #{name}"] = InvestorKyc.find(kyc.id)
  end

  def ef_setup
    firm = ef_firm("Acme Capital")
    firm.entity_setting.update!(mailbox: "acme")
    ef_user("Anita", "Rao", "anita@acmecap.com", firm, %i[employee company_admin])
    ravi = ef_user("Ravi", "Nair", "ravi@acmecap.com", firm, %i[employee])
    meera = ef_stakeholder("Meera Shah", "family@shah.in")
    ef_stakeholder("Oak Trust", "accounts@oaktrust.com")

    # Meera signs in as an investor and is an approved contact
    ef_user("Meera", "Shah", "meera@shah.in", meera.investor_entity, %i[investor])
    FactoryBot.create(:investor_access, entity: firm, investor: meera, user: ef["Meera"], email: "meera@shah.in", approved: true)

    # Ravi: Meera and Fund I, nothing else
    ef["Fund I"] = FactoryBot.create(:fund, entity: firm, name: "Fund I", currency: "INR", unit_types: "Series A")
    [meera, ef["Fund I"]].each { |owner| AccessRight.create!(entity: firm, owner:, user_id: ravi.id, notify: false, permissions: [:read]) }

    ef_kyc("Meera Shah")
    ef_user("Brian", "Birch", "brian@birch.com", ef_firm("Birch Partners"), %i[employee company_admin])
  end

  def ef_enforce(on)
    @ef_enforce_was = ENV.fetch("SENDGRID_INBOUND_ENFORCE", nil) unless defined?(@ef_enforce_was)
    ENV["SENDGRID_INBOUND_ENFORCE"] = on ? "1" : "0"
  end

  def ef_address(name = "acme") = "#{name}@#{ENV.fetch('INCOMING_EMAIL_DOMAIN')}"

  def ef_file(name)
    Rack::Test::UploadedFile.new(StringIO.new(File.binread(FILE)), "application/pdf", original_filename: name)
  end

  # Posts one email with a file, and remembers it so it can be sent again (E7)
  def ef_send(subject:, from:, to: ef_address, text: "Please see attached.", file: "attachment.pdf", **options)
    @ef_payload = { from:, to:, subject:, body: text, message_id: "#{SecureRandom.hex(8)}@mail", **options }
    ef_post(file)
  end

  def ef_post(file = "attachment.pdf")
    @ef_status = post_to_sendgrid(**@ef_payload, attachments: { "attachment1" => ef_file(file) }).last_response.status
  end

  def ef_forward(sender, original, subject, **)
    ef_send(subject: "Fwd: #{subject}", from: "#{ef[sender].full_name} <#{ef[sender].email}>",
            text: "FYI\n\n---------- Forwarded message ---------\nFrom: Someone <#{original}>\nDate: Mon, 21 Dec 2026\nSubject: #{subject}\n\nHello", **)
  end

  def ef_email = IncomingEmail.order(:id).last

  # "KYC Meera Shah", "Meera Shah", "Fund I" -> what an email's owner columns hold
  def ef_owner_key(name)
    record = ef.fetch(name)
    [record.class.base_class.name, record.id]
  end

  def ef_sign_in(first)
    Capybara.reset_sessions!
    log_in(ef.fetch(first))
  end

  def ef_row(subject) = find("tr", text: subject)
end
World(EmailFilingWorld)

After("@email_filing") do
  next unless defined?(@ef_enforce_was)

  @ef_enforce_was.nil? ? ENV.delete("SENDGRID_INBOUND_ENFORCE") : ENV["SENDGRID_INBOUND_ENFORCE"] = @ef_enforce_was
end

# ---- Setup ------------------------------------------------------------------------------------

Given("Acme Capital files its email with the name {string}") do |_name|
  ef_enforce(true)
  ef_setup
end

Given("incoming email is verified on this site") { ef_enforce(true) }

Given("incoming email is not verified on this site") { ef_enforce(false) }

Given("Meera Shah also has a KYC {string}") { |name| ef_kyc(name) }

Given("Meera Shah has no KYC") do
  ef["commitment of Meera Shah"].really_destroy!
  ef["KYC Meera Shah"].really_destroy!
end

Given("{word} is signed in for email filing") { |first| ef_sign_in(first) }

# ---- Emails arriving --------------------------------------------------------------------------

When("{word} forwards an email from {string} about {string}") { |sender, original, subject| ef_forward(sender, original, subject) }

When("{word} forwards an email from {string} about {string} with the file {string}") do |sender, original, subject, file|
  ef_forward(sender, original, subject, file:)
end

When("Ravi writes to {string} about {string} with the firm address in {word}") do |to, subject, field|
  envelope = { to: [ef_address], from: "ravi@acmecap.com" }
  cc = field == "CC" ? "CapHive <#{ef_address}>" : nil
  ef_send(subject:, from: "Ravi Nair <ravi@acmecap.com>", to:, cc:, envelope:)
end

When("{string} writes to the firm address about {string}") { |from, subject| ef_send(subject:, from:) }

When("someone at {string} writes as Ravi about {string}") do |domain, subject|
  ef_send(subject:, from: "Ravi Nair <ravi@acmecap.com>", to: "meera@shah.in, #{ef_address}", dkim_domain: domain,
          envelope: { to: [ef_address], from: "x@#{domain}" })
end

When("the same email arrives again") { ef_post }

When("Ravi writes to the unused address {string}") do |name|
  allow(Rails.logger).to receive(:warn).and_call_original
  ef_send(subject: "Lost", from: "ravi@acmecap.com", to: ef_address(name))
end

When("an out-of-office reply arrives from {string}") do |from|
  ef_send(subject: "Out of office", from:, extra_headers: "Auto-Submitted: auto-replied\n")
end

# ---- Where they went --------------------------------------------------------------------------

Then("the email is filed on {string} with its file") do |name|
  email = ef_email
  expect(email).to be_present
  expect([email.owner_type, email.owner_id]).to eq(ef_owner_key(name))
  # The file is in the record's own folder, not left where the email waited
  expect(email.documents.count).to eq(1)
  expect(email.documents.first.folder_id).to eq(email.reload.document_folder_id)
  expect(email.document_folder.full_path).to start_with(ef.fetch(name).folder_path)
end

Then("the email waits because {string}, suggesting {string}") do |reason, names|
  email = ef_email
  expect(email.owner_id).to be_nil
  expect(email.filing_reason).to eq(reason)
  suggested = Array(email.filing_suggestions).map { |s| s.values_at("type", "id") }
  expect(suggested).to match_array(names.split(", ").map { |name| ef_owner_key(name) })
end

Then("there is {int} incoming email with {int} file") do |emails, files|
  expect(@ef_status).to eq(200)
  expect(IncomingEmail.count).to eq(emails)
  expect(Document.where(owner_type: "IncomingEmail").count).to eq(files)
end

Then("no email is saved and SendGrid is told all is well") do
  expect(@ef_status).to eq(200)
  expect(IncomingEmail.count).to eq(0)
end

Then("the unused address was logged") do
  expect(Rails.logger).to have_received(:warn).with(/no firm or record uses this address/)
end

# ---- The firm's address on Edit Entity --------------------------------------------------------

When("{word} saves the filing name {string}") do |first, name|
  ef_sign_in(first)
  visit edit_entity_path(ef["Acme Capital"])
  fill_in "entity_entity_setting_attributes_mailbox", with: name
  click_on "Save"
end

Then("the edit page shows the address {string}") do |name|
  expect(page).to have_content("Entity was successfully updated")
  visit edit_entity_path(ef["Acme Capital"])
  expect(page).to have_css("code", text: ef_address(name))
end

Then("the edit page shows no address and says filing is not switched on") do
  visit edit_entity_path(ef["Acme Capital"])
  expect(page).to have_content("Automatic filing is not switched on for this site yet")
  expect(page).to have_no_css("code", text: ef_address)
end

Given("another firm files its email with the name {string}") do |name|
  ef["Birch Partners"].entity_setting.update!(mailbox: name)
end

Given("a deal uses the address {string}") do |name|
  deal = FactoryBot.create(:deal, entity: ef["Birch Partners"])
  DealIngestAddress.where(deal:).destroy_all
  DealIngestAddress.create!(deal:, address: name)
end

Then("the name is refused with {string}") do |message|
  expect(page).to have_content(message)
  expect(ef["Acme Capital"].entity_setting.reload.mailbox).to eq("acme")
end

# ---- Needs Filing -----------------------------------------------------------------------------

When("{word} opens Needs Filing") do |first|
  ef_sign_in(first)
  visit needs_filing_path
  expect(page).to have_css("h1", text: "Needs Filing")
end

When("they click the suggestion {string} for {string}") { |label, subject| ef_row(subject).click_on(label) }

When("they choose {string} under {string} for {string}") do |label, stakeholder, subject|
  # File… on the list, or Move on an Emails tab
  row = ef_row(subject)
  row.has_link?("File…", wait: 0) ? row.click_on("File…") : row.click_on("Move")
  within("#email_move .modal") do
    select stakeholder, from: "Stakeholder" unless page.has_select?("Stakeholder", selected: stakeholder, wait: 1)
    # Attach to is a select2: open it, search, then click the match
    find("label", text: "Attach to").sibling(".select2-container").click
    find(".select2-search__field").set(label)
    find("li.select2-results__option", text: label, exact_text: true).click
    click_on "File Email"
  end
end

Then("the list says the email was filed on {string} and no longer shows {string}") do |label, subject|
  expect(page).to have_content("Email filed on #{label}")
  expect(page).to have_no_css("tr", text: subject)
  expect(page).to have_no_css(".modal.show")
end

Then("they see {string} and not {string}") do |shown, hidden|
  expect(page).to have_content(shown)
  expect(page).to have_no_content(hidden)
end

Then("they see {string}") { |text| expect(page).to have_content(text) }

When("they delete the waiting email {string}") do |subject|
  click_and_confirm_if_asked(ef_row(subject).find("button[aria-label='Delete']"))
end

When("{word} opens the Emails of Meera Shah") do |first|
  ef_sign_in(first)
  visit incoming_emails_path(owner_type: "Investor", owner_id: ef["Meera Shah"].id)
end

Then("the other email {string} still has its file") do |subject|
  other = IncomingEmail.find_by!(subject:)
  expect(other.documents.count).to eq(1)
  expect(Folder.where(id: other.documents.first.folder_id)).to exist
end

Then("the popup refuses with {string}") do |message|
  expect(page).to have_css("#email_move .modal", text: message)
end

Given("the same message was already filed on Oak Trust from Outlook") do
  source = ef_email
  IncomingEmail.create!(source.slice(:from, :to, :subject, :body, :internet_message_id).merge(entity: source.entity, owner: ef["Oak Trust"]))
end

# ---- Direct requests, past the screen ---------------------------------------------------------

When("{word} asks for the email {string} directly") do |first, subject|
  ef_sign_in(first)
  visit incoming_email_path(IncomingEmail.find_by!(subject:))
end

When("{word} sends a request to file {string} on {string}") do |first, subject, name|
  ef_sign_in(first)
  @ef_direct = IncomingEmail.find_by!(subject:)
  @ef_was = @ef_direct.owner_id
  browser_submit(:patch, move_incoming_email_path(@ef_direct), { target: ef_owner_key(name).join(":") })
end

Then("they are refused and {string} has not moved") do |subject|
  expect(page).to have_content(/Access Denied|Choose a record you have access to/i)
  expect(page).to have_no_content("Email filed on")
  expect(IncomingEmail.find_by!(subject:).owner_id).to eq(@ef_was)
end

Then("they are refused the email") do
  expect(page).to have_content(/Access Denied/i)
  expect(page).to have_no_content("Filed on")
end

# ---- Confirmations ----------------------------------------------------------------------------

Then("{string} gets {int} email {string} saying {string}") do |address, count, subject, text|
  mails = ActionMailer::Base.deliveries.select { |mail| mail.to == [address] && mail.subject == subject }
  expect(mails.size).to eq(count)
  @ef_mail = Nokogiri::HTML(mails.last.body.decoded)
  expect(@ef_mail.text.squish).to include(text)
end

Then("the confirmation does not say {string}") { |text| expect(@ef_mail.text).not_to include(text) }

Then("{string} gets no email") do |address|
  expect(IncomingEmail.count).to eq(1)
  expect(ActionMailer::Base.deliveries.select { |mail| Array(mail.to).include?(address) }).to be_empty
end

When("the confirmation runs again") { IncomingEmailConfirmationJob.perform_now(ef_email.id) }

When("{word} follows {string} in that email") do |first, label|
  link = @ef_mail.css("a").find { |a| a.text.strip == label }
  ef_sign_in(first)
  visit URI.parse(link["href"]).request_uri
end

# ---- A record's own address -------------------------------------------------------------------

module EmailAddressWorld
  def ef_record_address(name) = RecordEmailAddress.for(ef.fetch(name)).full_address

  def ef_open_page(first, name)
    ef_sign_in(first)
    record = ef.fetch(name)
    visit polymorphic_path(record.is_a?(InvestorKyc) ? record.becomes(InvestorKyc) : record)
  end

  def ef_popup = find("#record_email_address", visible: true)
end
World(EmailAddressWorld)

When("{word} opens the page of {string}") { |first, name| ef_open_page(first, name) }

When("{word} picks {string} in the + menu of {string}") do |first, item, name|
  ef_open_page(first, name)
  within("#quick-capture-menu") do
    find("button[data-bs-toggle='dropdown']").click
    click_on item
  end
end

When("{word} opens the + menu of {string}") do |first, name|
  ef_open_page(first, name)
  find("#quick-capture-menu > button").click
end

Then("{string} is greyed out with {string}") do |item, reason|
  within("#quick-capture-menu") do
    expect(page).to have_no_link(item)
    find("span.dropdown-item.disabled", text: item).hover
  end
  expect(page).to have_css(".tooltip", text: reason)
end

Then("the popup shows the address of {string}") do |name|
  expect(page).to have_css("#record_email_address_value", text: /@/)
  expect(find_by_id("record_email_address_value").text).to eq(ef_record_address(name))
  # H9 — a code nobody can guess, and what the address does, in words
  expect(ef_record_address(name)).to match(/\A[a-z]+-\d+-[a-z2-9]{12}@/)
  expect(ef_popup).to have_content("listed on its Emails tab")
end

When("they replace the address of {string}") do |name|
  @ef_old_address = ef_record_address(name)
  click_on "Get a new address"
  expect(page).to have_content("The old address stops filing")
  click_on "Replace Address"
end

Then("the popup shows a new address for {string}") do |name|
  expect(page).to have_content("This is the new address.")
  shown = find_by_id("record_email_address_value").text
  expect(shown).to eq(ef_record_address(name))
  expect(shown).not_to eq(@ef_old_address)
end

When("{string} emails the address of {string} about {string}") do |from, name, subject|
  ef_send(subject:, from:, to: ef_record_address(name))
end

When("{string} emails the addresses of {string} and {string} about {string}") do |from, one, two, subject|
  ef_send(subject:, from:, to: [one, two].map { |name| ef_record_address(name) }.join(", "))
end

When("{string} emails the old address about {string}") { |from, subject| ef_send(subject:, from:, to: @ef_old_address) }

When("{string} emails the old-style address of {string} about {string}") do |from, name, subject|
  record = ef.fetch(name)
  ef_send(subject:, from:, to: ef_address("#{record.class.name.underscore}.#{record.id}"))
end

Then("the email {string} is on {string} and on {string}") do |subject, one, two|
  owners = IncomingEmail.where(subject:).map { |email| [email.owner_type, email.owner_id] }
  expect(owners).to contain_exactly(ef_owner_key(one), ef_owner_key(two))
end

Then("the Emails tab of {string} lists {string}") do |name, subject|
  ef_open_page("Ravi", name)
  # Under Activity on a stakeholder and Manage on a fund; a tab of its own elsewhere
  menu = { "Investor" => "Activity", "Fund" => "Manage" }[ef_owner_key(name).first]
  find(".nav-pills a, .nav-pills button", text: menu, match: :first).click if menu
  find("a[href='#emails-tab'], [data-bs-target='#emails-tab']").click
  within("#emails-tab") do
    expect(page).to have_css("tr", text: subject)
    expect(page).to have_content("Sent to this record's address")
  end
end

Then("they see no email address, Emails tab or filed file") do
  expect(page).to have_content("Documents")
  expect(page).to have_no_content("Access Denied")
  expect(page).to have_no_css("a[href*='record_email_address']", visible: :all)
  expect(page).to have_no_css("a[href='#emails-tab']", visible: :all)
  expect(page).to have_no_content("attachment.pdf")
  # Nor by asking for the file itself
  visit document_path(ef_email.documents.first)
  expect(page).to have_content(/Access Denied/i)
end

When("{word} asks for the address of {string} directly") do |first, name|
  ef_sign_in(first)
  type, id = ef_owner_key(name)
  visit record_email_address_path(owner_type: type, owner_id: id)
end

Then("they are refused and no address was made") do
  expect(page).to have_content(/Access Denied/i)
  expect(RecordEmailAddress.count).to eq(0)
end

# ---- Save replies -----------------------------------------------------------------------------

module SaveRepliesWorld
  # The notification under test and how it reaches Meera, as the app's own send does
  def ef_notification(kind)
    firm = ef["Acme Capital"]
    fund = ef["Fund I"]
    owner, email_method, for_type = ef_notification_owner(kind, firm, fund)
    @ef_kind = kind
    @ef_notification = CustomNotification.create!(entity: firm, owner:, for_type:, email_method:, subject: "About your investment",
                                                  body: "Please reply.", enabled: true)
  end

  def ef_notification_owner(kind, firm, fund)
    case kind
    when "KYC" then [firm, "notify_kyc_required", "InvestorKyc"]
    when "Fund" then [fund, "adhoc_fund_notification", nil]
    when "Call" then [ef_call_notice.capital_call, "notify_capital_remittance", nil]
    when "Distribution" then [ef_distribution_notice.capital_distribution, "send_notification", nil]
    when "Secondary sale" then [FactoryBot.create(:secondary_sale, entity: firm), "adhoc_notification", nil]
    end
  end

  def ef_payment_owners
    commitment = ef["commitment of Meera Shah"]
    { fund: ef["Fund I"], entity: ef["Acme Capital"], investor: ef["Meera Shah"], capital_commitment: commitment, folio_id: commitment.folio_id }
  end

  def ef_call_notice
    ef["remittance"] ||= begin
      call = FactoryBot.build(:capital_call, fund: ef["Fund I"], entity: ef["Acme Capital"], name: "Call 1")
      call.save!(validate: false)
      CapitalRemittance.where(capital_call: call).first ||
        CapitalRemittance.new(capital_call: call, status: "Pending", **ef_payment_owners).tap { |r| r.save!(validate: false) }
    end
  end

  def ef_distribution_notice
    ef["payment"] ||= begin
      distribution = FactoryBot.build(:capital_distribution, fund: ef["Fund I"], entity: ef["Acme Capital"], title: "Distribution 1")
      distribution.save!(validate: false)
      CapitalDistributionPayment.where(capital_distribution: distribution).first ||
        CapitalDistributionPayment.new(capital_distribution: distribution, payment_date: Time.zone.today, **ef_payment_owners).tap { |p| p.save!(validate: false) }
    end
  end

  def ef_send_notification
    common = { entity_id: ef["Acme Capital"].id, email_method: @ef_notification.email_method }
    notifier = case @ef_kind
               when "KYC" then InvestorKycNotifier.with(record: ef["KYC Meera Shah"], **common)
               when "Fund" then FundCommitmentNotifier.with(record: ef["commitment of Meera Shah"], custom_notification_id: @ef_notification.id, **common)
               when "Call" then CapitalRemittanceNotifier.with(record: ef_call_notice, **common)
               when "Distribution" then CapitalDistributionPaymentNotifier.with(record: ef_distribution_notice, **common)
               end
    ActionMailer::Base.deliveries.clear
    notifier.deliver_later(ef["Meera"])
    @ef_sent = ActionMailer::Base.deliveries.last
    expect(@ef_sent&.subject).to eq("About your investment")
  end
end
World(SaveRepliesWorld)

Given("a custom notification for {string}") do |kind|
  ef["Acme Capital"].entity_setting.update!(reply_to: "team@acmecap.com")
  ef_notification(kind)
end

Given("Acme Capital is in sandbox") do
  ef["Acme Capital"].entity_setting.update!(sandbox: true, sandbox_emails: "test@acmecap.com")
end

When("{word} opens it to edit") do |first|
  ef_sign_in(first)
  visit edit_custom_notification_path(@ef_notification)
  # The one-page form, so every option is on the screen
  click_on "Classic Form"
  expect(page).to have_content("Show details link")
end

When("{word} ticks {string} on it") do |first, label|
  step "#{first} opens it to edit"
  find(".toggle-row", text: label).find(".ios-toggle").click
  expect(page).to have_css("[data-notification-summary-target='saveReplies']", text: "Saved to the record")
  click_on "Save"
  expect(page).to have_content("successfully updated")
  expect(@ef_notification.reload.save_replies).to be(true)
end

When("it is sent to Meera") { ef_send_notification }

Then("replies go to the usual address and the address of {string}") do |name|
  expect(@ef_sent.reply_to).to eq(["team@acmecap.com", ef_record_address(name)])
end

Then("replies go only to the usual address") do
  expect(@ef_sent.reply_to).to eq(["team@acmecap.com"])
  expect(RecordEmailAddress.count).to eq(0)
end

Then("the email has no record address") do
  expect(@ef_sent.to).to eq(["test@acmecap.com"])
  expect(Array(@ef_sent.reply_to).join).not_to include("kyc-")
end

Then("{string} is not offered") { |label| expect(page).to have_no_content(label) }

When("Meera replies to it") do
  ef_send(subject: "Re: About your investment", from: "Meera Shah <meera@shah.in>", to: @ef_sent.reply_to.join(", "))
end

# ---- Reading an email -------------------------------------------------------------------------

When("{word} forwards a plain-text email from {string} about {string}") { |sender, original, subject| ef_forward(sender, original, subject, html: false) }

When("{word} opens the email {string}") do |first, subject|
  ef_sign_in(first)
  visit incoming_email_path(IncomingEmail.find_by!(subject:))
end

Then("the message shows on separate lines with the address {string}") do |address|
  lines = find_by_id("incoming_email_body").text.split("\n").map(&:strip)
  expect(lines).to include("FYI", "From: Someone #{address}", "Hello")
end

Then("an email with a script and a style sheet shows only its words") do
  ef_email.update_columns(body: "<html><head><style>.x{color:red}</style></head><body><p>Dear team</p><script>document.title='hacked'</script>" \
                                "<img src='https://example.com/open.gif' onerror=\"document.title='hacked'\"><table><tr><td>Folio</td></tr></table></body></html>")
  visit current_path
  within("#incoming_email_body") do
    expect(page).to have_content("Dear team")
    expect(page).to have_css("td", text: "Folio")
    expect(page).to have_no_content(/color:red|hacked/)
    expect(page).to have_no_css("img, script", visible: :all)
  end
  expect(page.title).not_to include("hacked")
end

# ---- The bell menu ----------------------------------------------------------------------------

BELL_MENU = "[aria-label='Notifications menu']"

When("{word} opens the bell menu") do |first|
  ef_sign_in(first)
  visit root_path
  find_by_id("drop2").click
  expect(page).to have_css(BELL_MENU, text: "All Notifications")
end

Then("it offers {string} and {string}") { |one, two| [one, two].each { |label| expect(page).to have_css("#{BELL_MENU} a", text: label) } }

Then("it offers {string} but not {string}") do |shown, hidden|
  expect(page).to have_css("#{BELL_MENU} a", text: shown)
  expect(page).to have_no_css("#{BELL_MENU} a", text: hidden)
end

Then("it offers neither email list") do
  expect(page).to have_no_css("#{BELL_MENU} a", text: /Needs Filing|All Incoming Emails/)
end

Then("choosing {string} there opens the page {string}") do |label, path|
  find("#{BELL_MENU} a", text: label).click
  expect(page).to have_current_path(path)
end

# ---- The Filter card --------------------------------------------------------------------------

When("Anita filters all incoming emails where {string} {string} {string}") do |field, predicate, value|
  ef_sign_in("Anita") unless page.has_css?("#incoming_emails", wait: 0)
  visit incoming_emails_path
  click_link "Filter"
  first(".attribute-select").select(field)
  first(".predicate-select").select(predicate)
  # A date field swaps in the date box; anything else is typed as text
  box = field == "Received" ? ".value-field-date input[type='text']" : ".value-field-text input"
  find(box).set(value == "tomorrow" ? I18n.l(Date.tomorrow) : value)
  find(".search-button").click
  expect(page).to have_css(".filter-active-badge", text: "1 filter")
end

Then("the filtered list shows only {string}") do |subject|
  expect(page).to have_css("#incoming_emails tbody tr", count: 1)
  expect(page).to have_css("#incoming_emails tbody tr", text: subject)
end

Then("the filtered list says nothing matches") { expect(page).to have_content("No emails match your filter.") }

# ---- How it works -----------------------------------------------------------------------------

When("Ravi opens How it works on Needs Filing") do
  ef_sign_in("Ravi")
  visit needs_filing_path
  click_button "How it works"
  expect(page).to have_css("#needs_filing_how_it_works.show", text: "How email filing works")
end

Then("the popup shows the firm's address and the matching rules") do
  within("#needs_filing_how_it_works") do
    expect(page).to have_content(ef_address)
    expect(page).to have_css("#email_matching_rules tbody tr", count: 7)
  end
end

# Drift guard: the popup must use the list's own words for the reasons the matching gives
Then("every reason an email can wait for a person is explained there") do
  words = Class.new { include IncomingEmailHelper }.new
  within("#email_matching_rules") do
    %w[outside_sender not_verified no_match many_stakeholders no_access].each do |filing_reason|
      expect(page).to have_content(words.waiting_reason(IncomingEmail.new(filing_reason:), []))
    end
    expect(page).to have_content("They have no KYC, or more than one")
  end
end

# ---- Found by the code review -----------------------------------------------------------------

Then("a plain-text email from {string} keeps that address") do |address|
  # <p.shah@…> starts like a <p> tag
  ef_email.update_columns(body: "From: Priya Shah #{address}\nHello Anita")
  visit current_path
  expect(find_by_id("incoming_email_body").text.split("\n").map(&:strip)).to include("From: Priya Shah #{address}", "Hello Anita")
end

Then("the row {string} now says {string}") do |subject, label|
  expect(page).to have_css("#incoming_emails tbody tr", text: /#{Regexp.escape(subject)}.*#{Regexp.escape(label)}/m)
end

When("Ravi deletes the filed email {string} from its page") do |subject|
  ef_sign_in("Ravi")
  visit incoming_email_path(IncomingEmail.find_by!(subject:))
  click_and_confirm_if_asked(find_button("Delete"))
end

Then("Ravi is on the page of Meera Shah and sees {string}") do |message|
  expect(page).to have_content(message)
  expect(page).to have_current_path(investor_path(ef["Meera Shah"]))
end

When("its file is shared with Meera Shah") do
  file = ef_email.documents.first
  AccessRight.create!(entity: file.entity, owner: file, access_to_investor_id: ef["Meera Shah"].id, notify: false, permissions: [:read])
  expect(Document.for_investor(ef["Meera"], file.entity).where(id: file.id)).to exist
end

Then("Meera can no longer open its file") do
  file = ef_email.documents.first
  expect(Document.for_investor(ef["Meera"], file.entity).where(id: file.id)).not_to exist
end

Given("Oak Trust was merged into another stakeholder") do
  # What UpdateInvestor.merge leaves behind
  ef["Oak Trust"].update_column(:investor_name, "Oak Trust - Defunct/Inactive")
end

Then("the email waits as {string} without a suggestion") do |filing_reason|
  expect(ef_email).to have_attributes(owner_id: nil, filing_reason:)
  expect(Array(ef_email.filing_suggestions)).to be_empty
end

Given("Acme Capital's mailbox is still {string}") { |value| ef["Acme Capital"].entity_setting.update_columns(mailbox: value) }

When("Anita saves the company page without changing it") do
  ef_sign_in("Anita")
  visit edit_entity_path(ef["Acme Capital"])
  click_on "Save"
end

Then("the company page is saved with the mailbox {string}") do |value|
  expect(page).to have_content("successfully updated")
  expect(ef["Acme Capital"].entity_setting.reload.mailbox).to eq(value)
end

When("Gita of the group company opens the Emails of Meera Shah") do
  group = ef_firm("Acme Group")
  group.update_columns(entity_type: "Group Company")
  ef["Acme Capital"].update_columns(parent_entity_id: group.id)
  ef_user("Gita", "Menon", "gita@acmegroup.com", group.reload, %i[employee company_admin])
  ef_sign_in("Gita")
  visit incoming_emails_path(owner_type: "Investor", owner_id: ef["Meera Shah"].id)
end

Then("the Emails tab shows {string}") { |subject| expect(page).to have_css("#incoming_emails tbody tr", text: subject) }
