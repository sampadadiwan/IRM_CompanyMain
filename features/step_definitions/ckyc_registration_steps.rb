# frozen_string_literal: true

# Steps for features/misc/ckyc_registration.feature (CKYC 2.0 register and track). KYC labels and
# Sourav's investor sign-in come from ckyc_lookup_steps.rb / ckyc_consent_steps.rb; the district
# master and officers from ckyc_registration_details_steps.rb.

module CkycRegistrationSteps
  DETAILS = {
    "prefix" => "MS", "gender" => "F", "relation_flag" => "FATHER", "relation_first_name" => "Rakesh", "relation_last_name" => "Shah",
    "mother_first_name" => "Meena", "mobile" => "9820012345", "email" => "investor@example.com",
    "perm_line1" => "12 Marine Drive", "perm_line2" => "Churchgate", "perm_city" => "Mumbai", "perm_pincode" => "400001",
    "perm_state" => "MH", "perm_district" => "224", "perm_current_same" => true,
    "poa_type" => "PASSPORT", "poa_number" => "Z1234567", "kyc_mode" => "FACE_TO_FACE_WITH_OFFICIAL",
    "declaration_place" => "Mumbai"
  }.freeze

  def ckyc_doc(kyc, name, path = Rails.public_path.join("sample_uploads/example_pan.jpeg"), tag: nil)
    Document.create!(entity_id: kyc.entity_id, owner: kyc, user: @user, name:, owner_tag: tag, file: File.open(path, "rb"))
  end

  def complete_ckyc_details(label)
    kyc = lookup_kyc(label)
    kyc.update_columns(birth_date: Date.new(1991, 3, 4))
    names = kyc.full_name.split
    photo = ckyc_doc(kyc, "Photo")
    pan = ckyc_doc(kyc, "PAN card")
    poa = ckyc_doc(kyc, "Passport")
    details = Ckyc::RegistrationDetails.for(kyc)
    officer = @entity.employees.with_tag(User::CKYC_OFFICER_TAG).first
    details.save(DETAILS.merge("first_name" => names.first, "last_name" => names.last, "photo_document_id" => photo.id, "officer_user_id" => officer&.id,
                               "pan_document_id" => pan.id, "poa_document_id" => poa.id))
    expect(details.problems).to eq([])
  end

  def ckyc_identity_of(label)
    lookup_kyc(label).ckyc_identity
  end

  def ckyc_submissions_of(label)
    ckyc_identity_of(label).ckyc_submissions.order(:id)
  end

  def run_ckyc_poll
    CkycSubmission.where(status: %w[waiting_to_send submitted]).update_all(next_poll_at: 1.minute.ago)
    CkycStatusPollJob.perform_now
  end

  def last_registration
    call = ckyc_fake.calls_to(:register).last
    expect(call).to be_present
    call.body
  end

  # read in one browser call: the list redraws after a filter, and row elements read one by one can go stale
  def ckyc_list_names
    page.evaluate_script("Array.from(document.querySelectorAll('table tbody tr')).map((row) => row.innerText).join('\\n')").to_s
  end
end
World(CkycRegistrationSteps)

# ── Setup ──

Given("{string} is verified with complete CKYC details") do |label|
  complete_ckyc_details(label)
  lookup_kyc(label).update_columns(verified: true)
end

Given("{string} has complete CKYC details but is not verified") do |label|
  complete_ckyc_details(label)
end

Given("{string} is verified") do |label|
  lookup_kyc(label).update_columns(verified: true)
end

Given("{string} is verified and its person has CKYC number {string}") do |label, number|
  kyc = lookup_kyc(label)
  kyc.update_columns(verified: true)
  kyc.ckyc_identity.update!(ckyc_number: number, ckyc_status: "registered")
end

Given("Meera has registered {string} with CKYC") do |label|
  step %(Meera registers "#{label}" with CKYC)
  expect(ckyc_identity_of(label).submission_in_progress).to be_present
end

Given("the registry answers {string} with status {string} and CKYC number {string}") do |label, status, number|
  ckyc_fake.statuses[ckyc_identity_of(label).customer_ref].clear
  ckyc_fake.queue_status(ckyc_identity_of(label).customer_ref, { status:, ckyc_no: number })
end

Given("the registry answers {string} with status {string} and remarks {string}") do |label, status, remarks|
  ckyc_fake.statuses[ckyc_identity_of(label).customer_ref].clear
  ckyc_fake.queue_status(ckyc_identity_of(label).customer_ref, { status:, remarks: })
end

Given("the registry answers {string} with status {string}") do |label, status|
  ckyc_fake.statuses[ckyc_identity_of(label).customer_ref].clear
  ckyc_fake.queue_status(ckyc_identity_of(label).customer_ref, { status: })
end

Given("the registry answers {string} with a confirmed match to CKYC number {string}") do |label, number|
  # Guide 6.8: APPROVED + record_status CONFIRM_MATCH, then SUCCESS once Digio has updated that record
  ckyc_fake.statuses[ckyc_identity_of(label).customer_ref].clear
  ckyc_fake.queue_status(ckyc_identity_of(label).customer_ref,
                         { status: "APPROVED", record_status: "CONFIRM_MATCH", ckyc_no: number,
                           response: "Duplicate KYC detected. Matching record exists" },
                         { status: "SUCCESS", ckyc_no: number })
end

Given("{string} has a signed CKYC declaration uploaded") do |label|
  ckyc_doc(lookup_kyc(label), "Signed CKYC declaration", Rails.public_path.join("sample_uploads/pan_card.pdf"),
           tag: Ckyc::RegistrationPayload::DECLARATION_TAG)
end

Given("Acme has {int} KYCs registered with CKYC") do |count|
  count.times do |i|
    pan = format("AAAPB%<n>04dK", n: i + 1)
    kyc = create_lookup_kyc("Bulk #{i}", "individual", "Bulk Investor", pan)
    kyc.update_columns(verified: true)
    kyc.reload.ckyc_identity.update!(ckyc_number: format("1004241600%<n>04d", n: i), ckyc_status: "registered")
  end
end

# E46: puts the person's current submission in a given state
# "sending" = waiting to send, not tried yet; "waiting_to_send" = a send failed and will be retried
Given("the CKYC status of {string} is {string}") do |label, status|
  next if status == "not registered"

  attempts = status == "waiting_to_send" ? 1 : 0
  status = "waiting_to_send" if status == "sending"

  kyc = lookup_kyc(label)
  identity = kyc.ckyc_identity
  submission = CkycSubmission.create!(entity_id: kyc.entity_id, ckyc_identity: identity, investor_kyc: kyc, kind: "registration",
                                      status:, attempts:, submitted_by: @user, remarks: (status == "rejected" ? "Photograph is not clear" : nil))
  attrs = { current_submission_id: submission.id, ckyc_status: CkycSubmission::IDENTITY_STATUS.fetch(status) }
  attrs[:ckyc_number] = "10042416186717" if status == "registered"
  identity.update!(attrs)
end

Given("CKYC is not enabled for Acme Capital") do
  @entity.reload.permissions.unset(:enable_ckyc)
  @entity.save!
end

Given("the photograph of {string} is {int} KB") do |label, kb|
  kyc = lookup_kyc(label)
  path = Rails.root.join("tmp", "ckyc-big-photo-#{SecureRandom.hex(3)}.jpg")
  File.binwrite(path, Rails.public_path.join("sample_uploads/example_pan.jpeg").binread + Random.bytes(kb * 1024))
  photo = ckyc_doc(kyc, "Large photo", path)
  kyc.update_column(:ckyc_details, kyc.ckyc_details.merge("photo_document_id" => photo.id))
ensure
  FileUtils.rm_f(path) if path
end

# X30: something other than the network fails while sending
Given("sending registrations fails with an unexpected error") do
  ckyc_fake.refuse(:register, error: RuntimeError)
end

Given("the CKYC service does not answer registrations") do
  ckyc_fake.refuse(:register, timeout: true)
end

Given("the CKYC service answers registrations with HTTP {int} {string}") do |status, message|
  ckyc_fake.refuse(:register, status:, message:)
end

Given("Arjun of Acme can view but not verify KYCs and is signed in") do
  @arjun = FactoryBot.create(:user, entity: @entity, first_name: "Arjun")
  %i[investor_kyc_read investor_kyc_update].each { |perm| @arjun.extended_permissions.set(perm) }
  @arjun.save!
  log_in(@arjun)
end

# ── Actions ──

When("Meera opens the KYC {string}") do |label|
  visit investor_kyc_path(lookup_kyc(label))
end

When("Sourav opens the KYC {string}") do |label|
  visit investor_kyc_path(lookup_kyc(label))
end

When("Meera registers {string} with CKYC") do |label|
  visit investor_kyc_path(lookup_kyc(label))
  within("#ckyc_panel") { click_button "Register with CKYC" }
end

When("Meera posts the registration of {string} twice") do |label|
  path = ckyc_register_investor_kyc_path(lookup_kyc(label))
  2.times { browser_submit :post, path } # both from the signed-in browser, as two quick clicks would send
end

When("{word} posts the registration of {string}") do |_who, label|
  browser_submit :post, ckyc_register_investor_kyc_path(lookup_kyc(label))
end

When("the CKYC status poll runs") do
  run_ckyc_poll
end

When("the CKYC status poll runs twice") do
  2.times { run_ckyc_poll }
end

When("the CKYC status poll runs {int} more times") do |count|
  count.times { run_ckyc_poll }
end

# Statuses only arrive through the status poll: the registry queues one more answer and the poll runs again
When("a late status {string} arrives for the submission of {string}") do |status, label|
  ckyc_fake.queue_status(ckyc_identity_of(label).customer_ref, { status: })
  run_ckyc_poll
end

When("Meera filters the KYC list by {string}") do |link|
  visit investor_kycs_path
  filter = find_link(link, visible: :all)
  # the filters sit in the list's actions menu: open it first
  filter.find(:xpath, "ancestor::*[.//*[@data-bs-toggle='dropdown']][1]").find("[data-bs-toggle='dropdown']", match: :first).click unless filter.visible?
  filter.click
end

When("Meera opens the KYC list") do
  visit investor_kycs_path
end

When("Meera opens the KYC list with the filter {string} {string}") do |key, value|
  visit investor_kycs_path(filter: true, q: { key => value })
end

When("Meera opens the KYC list counting CKYC identity queries") do
  @identity_queries = 0
  counter = lambda do |_name, _start, _finish, _id, payload|
    # Separate reads of the table; the list may instead eager-load it in its own JOIN (no extra query)
    @identity_queries += 1 if payload[:sql].to_s.match?(/FROM\s+[`"]?ckyc_identities\b/i)
  end
  ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { visit investor_kycs_path }
end

When("Meera opens Admin › CKYC connections") do
  visit admin_ckyc_connections_path
end

# ── Checks ──

Then("the CKYC panel shows {string}") do |text|
  within("#ckyc_panel") { expect(page).to have_text(text) }
end

Then("the CKYC panel offers {string}") do |label|
  within("#ckyc_panel") { expect(page).to have_button(label) }
end

Then("the CKYC panel does not offer {string}") do |label|
  within("#ckyc_panel") { expect(page).to have_no_button(label) }
end

Then("the page has no CKYC panel") do
  expect(page).to have_no_css("#ckyc_panel")
end

Then("Meera is notified {string}") do |message|
  notification = Noticed::Notification.where(recipient: @user).order(:id).last
  expect(notification&.message).to eq(message)
  mail = ActionMailer::Base.deliveries.rfind { |m| m.to.to_a.include?(@user.email) && m.subject.to_s.include?(message) }
  expect(mail).to be_present, "no email to #{@user.email} with subject #{message.inspect}; got #{ActionMailer::Base.deliveries.map(&:subject).last(5)}"
end

Then("{string} has {int} CKYC submission(s)") do |label, count|
  identity = ckyc_identity_of(label)
  expect(identity ? identity.ckyc_submissions.count : 0).to eq(count)
end

Then("the first CKYC submission of {string} is still {string}") do |label, status|
  expect(ckyc_submissions_of(label).first.status).to eq(status)
end

Then("the CKYC service was asked {int} time(s) for a status") do |count|
  expect(ckyc_fake.calls_to(:customer).size).to eq(count)
end

Then("the CKYC submission of {string} is checked again later") do |label|
  expect(ckyc_identity_of(label).current_submission.reload.next_poll_at).to be > Time.current
end

Then("the CKYC submission of {string} is {string}") do |label, status|
  expect(ckyc_submissions_of(label).last.status).to eq(status)
end

Then("the CKYC submission of {string} has Digio status {string}") do |label, status|
  expect(ckyc_submissions_of(label).last.digio_status).to eq(status)
end

Then("the CKYC identity of {string} has CKYC number {string}") do |label, number|
  expect(ckyc_identity_of(label).ckyc_number).to eq(number)
end

Then("the registration sent the files {string}") do |names|
  expect(last_registration["parts"]).to include(*names.split(",").map(&:strip))
end

Then("the registration listed image types {string}") do |types|
  expect(last_registration.dig("register_ckyc_request", "image_details").pluck("type")).to eq(types.split(",").map(&:strip))
end

Then("the registration left the undertaking to the service") do
  expect(last_registration.dig("register_ckyc_request", "image_details").pluck("type")).not_to include("KYC_UNDERTAKING")
end

Then("the saved request of {string} does not contain {string}") do |label, text|
  submission = ckyc_submissions_of(label).last
  expect(submission.request_snapshot.to_json).not_to include(text)
  expect(submission.response_log.to_json).not_to include(text)
end

# the list redraws after a filter: read it again until it settles
Then("the KYC list shows {string}") do |name|
  eventually { expect(ckyc_list_names).to include(name) }
end

Then("the KYC list does not show {string}") do |name|
  eventually { expect(ckyc_list_names).not_to include(name) }
end

Then("the KYC list has a {string} column") do |title|
  expect(page).to have_css("table thead th", text: title)
end

Then("the KYC list row of {string} shows {string}") do |name, text|
  expect(page.find("table tbody tr", text: name)).to have_text(text)
end

Then("CKYC identities were read in at most {int} query/queries") do |count|
  expect(@identity_queries).to be <= count
  # The column really was shown for the rows read
  rows = page.all("table tbody tr", text: "Bulk Investor")
  expect(rows.size).to be > 1
  rows.each { |row| expect(row).to have_text(/\bRegistered\b/) }
end
