# Steps moved from features/step_definitions/funds/fund.rb (2026-12-08): the ones used mostly by features under
# features/funds/commitments/. Helpers they call stay in features/step_definitions/funds/fund.rb.

# Creates a fund-level CustomNotification wired to the adhoc_fund_notification mailer method
Given('there is an adhoc custom notification for the fund with subject {string}') do |subject|
  @custom_notification = CustomNotification.create!(
    entity: @fund.entity,
    owner: @fund,
    subject: subject,
    body: Faker::Lorem.paragraph,
    whatsapp: Faker::Lorem.sentence,
    email_method: "adhoc_fund_notification",
    enabled: true
  )
end

# "<div><br></div>" is what the Trix editor saves when left empty - a non-empty string, so it
# passes CustomNotification's body presence validation, but sanitizes down to nothing. This is
# the email-side equivalent of the blank whatsapp field: NotificationExtensions#custom_notification_body_present?
# should stop the :email deliver_by from ever enqueuing, rather than falling back to some default body.
Given('there is an adhoc custom notification for the fund with a blank body and subject {string}') do |subject|
  @custom_notification = CustomNotification.create!(
    entity: @fund.entity,
    owner: @fund,
    subject: subject,
    body: "<div><br></div>",
    whatsapp: Faker::Lorem.sentence,
    email_method: "adhoc_fund_notification",
    enabled: true
  )
end

# Body uses {{placeholder}} tokens resolved per-commitment by CapitalCommitmentMailer::PLACEHOLDERS
Given('there is an adhoc custom notification for the fund with placeholders and subject {string}') do |subject|
  @custom_notification = CustomNotification.create!(
    entity: @fund.entity,
    owner: @fund,
    subject: subject,
    body: "Dear {{investor_name}}, your commitment to {{fund_name}} of {{committed_amount}} is confirmed. Unsupported: {{not_a_real_placeholder}}.",
    whatsapp: Faker::Lorem.sentence,
    email_method: "adhoc_fund_notification",
    enabled: true
  )
end

# KYC-mode counterpart to the placeholder step above — body uses {{investor_name}}, {{fund_name}},
# {{kyc_full_name}} tokens, resolved by FundInvestorKycMailer::PLACEHOLDERS instead of
# CapitalCommitmentMailer::PLACEHOLDERS.
Given('there is an adhoc kyc custom notification for the fund with placeholders and subject {string}') do |subject|
  @custom_notification = CustomNotification.create!(
    entity: @fund.entity,
    owner: @fund,
    subject: subject,
    body: "Dear {{investor_name}}, thank you for completing KYC with {{fund_name}}. Recorded name: {{kyc_full_name}}. Unsupported: {{not_a_real_placeholder}}.",
    whatsapp: Faker::Lorem.sentence,
    email_method: "adhoc_kyc_notification",
    enabled: true
  )
end

# Same but with attachment_names so the mailer picks up docs from each commitment
Given('there is an adhoc custom notification for the fund with subject {string} and attachment_names {string}') do |subject, attachment_names|
  @custom_notification = CustomNotification.create!(
    entity: @fund.entity,
    owner: @fund,
    subject: subject,
    body: Faker::Lorem.paragraph,
    whatsapp: Faker::Lorem.sentence,
    email_method: "adhoc_fund_notification",
    attachment_names: attachment_names.presence,
    enabled: true
  )
end

# Same but with an explicit latest_doc_only, so a scenario can verify multiplicity independent of pattern type
Given('there is an adhoc custom notification for the fund with subject {string} and attachment_names {string} and latest_doc_only {string}') do |subject, attachment_names, latest_doc_only|
  @custom_notification = CustomNotification.create!(
    entity: @fund.entity,
    owner: @fund,
    subject: subject,
    body: Faker::Lorem.paragraph,
    whatsapp: Faker::Lorem.sentence,
    email_method: "adhoc_fund_notification",
    attachment_names: attachment_names.presence,
    latest_doc_only: latest_doc_only == "true",
    enabled: true
  )
end

# Same but with an explicit show_details_link, so a scenario can verify the "View Commitment"
# link on the shared adhoc_notification template (rendered by adhoc_fund_notification) is gated by this flag
Given('there is an adhoc custom notification for the fund with subject {string} and show_details_link {string}') do |subject, show_details_link|
  @custom_notification = CustomNotification.create!(
    entity: @fund.entity,
    owner: @fund,
    subject: subject,
    body: Faker::Lorem.paragraph,
    whatsapp: Faker::Lorem.sentence,
    email_method: "adhoc_fund_notification",
    show_details_link: show_details_link == "true",
    enabled: true
  )
end

# "notify_via" here is the Gherkin-readable name for what's actually just a different
# email_method value: "investor_kyc" -> "adhoc_kyc_notification" (FundInvestorKycMailer),
# anything else -> "adhoc_fund_notification" (CapitalCommitmentMailer). There is no
# separate notify_via field/column — this step just picks which mailer/iteration path runs.
Given('there is an adhoc custom notification for the fund with subject {string} and attachment_names {string} and notify_via {string}') do |subject, attachment_names, notify_via|
  @custom_notification = CustomNotification.create!(
    entity: @fund.entity,
    owner: @fund,
    subject: subject,
    body: Faker::Lorem.paragraph,
    whatsapp: Faker::Lorem.sentence,
    email_method: notify_via == "investor_kyc" ? "adhoc_kyc_notification" : "adhoc_fund_notification",
    attachment_names: attachment_names.presence,
    enabled: true
  )
end

# Same but with an explicit show_details_link instead of attachment_names, so a scenario can
# verify the "View KYC" link on the shared adhoc_notification template (rendered by
# adhoc_kyc_notification) in investor_kyc mode
Given('there is an adhoc custom notification for the fund with subject {string} and notify_via {string} and show_details_link {string}') do |subject, notify_via, show_details_link|
  @custom_notification = CustomNotification.create!(
    entity: @fund.entity,
    owner: @fund,
    subject: subject,
    body: Faker::Lorem.paragraph,
    whatsapp: Faker::Lorem.sentence,
    email_method: notify_via == "investor_kyc" ? "adhoc_kyc_notification" : "adhoc_fund_notification",
    show_details_link: show_details_link == "true",
    enabled: true
  )
end

# Same but with password_protect_attachment/attachment_password and no attachment_names — used
# together with "the custom notification has document ... " above, so a scenario can verify
# ApplicationMailer#pw_protect_attach_file also runs on @custom_notification.documents (the
# directly-linked branch, distinct from the attachment_names-resolved one)
Given('there is an adhoc custom notification for the fund with subject {string} and password_protect_attachment {string} and attachment_password {string}') do |subject, password_protect_attachment, attachment_password|
  @custom_notification = CustomNotification.create!(
    entity: @fund.entity,
    owner: @fund,
    subject: subject,
    body: Faker::Lorem.paragraph,
    whatsapp: Faker::Lorem.sentence,
    email_method: "adhoc_fund_notification",
    password_protect_attachment: password_protect_attachment == "true",
    attachment_password: attachment_password.presence,
    enabled: true
  )
end

# Same but with password_protect_attachment/attachment_password, so a scenario can verify
# ApplicationMailer#pw_protect_attach_file actually runs pdftk on attachment_names-resolved docs
Given('there is an adhoc custom notification for the fund with subject {string} and attachment_names {string} and password_protect_attachment {string} and attachment_password {string}') do |subject, attachment_names, password_protect_attachment, attachment_password|
  @custom_notification = CustomNotification.create!(
    entity: @fund.entity,
    owner: @fund,
    subject: subject,
    body: Faker::Lorem.paragraph,
    whatsapp: Faker::Lorem.sentence,
    email_method: "adhoc_fund_notification",
    attachment_names: attachment_names.presence,
    password_protect_attachment: password_protect_attachment == "true",
    attachment_password: attachment_password.presence,
    enabled: true
  )
end

# Same but with an explicit attachment_mandatory, so a scenario can verify a recipient
# missing a required document is skipped instead of receiving the email without it —
# see ApplicationMailer#missing_mandatory_attachment_names / #record_notification_skip.
Given('there is an adhoc custom notification for the fund with subject {string} and attachment_names {string} and attachment_mandatory {string}') do |subject, attachment_names, attachment_mandatory|
  @custom_notification = CustomNotification.create!(
    entity: @fund.entity,
    owner: @fund,
    subject: subject,
    body: Faker::Lorem.paragraph,
    whatsapp: Faker::Lorem.sentence,
    email_method: "adhoc_fund_notification",
    attachment_names: attachment_names.presence,
    attachment_mandatory: attachment_mandatory == "true",
    enabled: true
  )
end

# Links the fund's first two capital commitments (regardless of investor) to a single,
# freshly-created InvestorKyc — mirrors the existing "The multiple commitments have the
# same investor kycs linked" step (features/step_definitions/funds/capital_commitment.rb:323),
# but scoped to exactly the first two commitments so scenarios have a deterministic,
# named handle (@shared_investor_kyc) to assert against afterwards.
Given('the first two commitments share the same investor kyc') do
  first_two = @fund.capital_commitments.order(:id).limit(2)
  investor = first_two.first.investor
  kyc = InvestorKyc.new(
    investor: investor, entity: @fund.entity, verified: true,
    completed_by_investor: true, submission_status: "verified", full_name: investor.investor_name
  )
  # InvestorKyc has many required fields (kyc_type, bank details, etc.) unrelated to what
  # this scenario is testing — save(validate: false) is the existing precedent for building
  # a minimal KYC fixture (see capital_commitment.rb's own investor-kyc-linking steps).
  kyc.save(validate: false)
  @shared_investor_kyc = kyc
  first_two.each { |cc| cc.update!(investor_kyc_id: kyc.id) }
end

# Gives the shared kyc's two commitments distinct cc overrides — proves
# FundInvestorKycNotifier#email_data combines every linked commitment's cc rather than
# picking just one (an investor can hold multiple commitments to the same fund sharing
# one KYC, each with its own cc).
And('the first two commitments have ccs {string} and {string}') do |cc1, cc2|
  first_two = @fund.capital_commitments.order(:id).limit(2).to_a
  [[first_two.first, cc1], [first_two.second, cc2]].each do |cc, email|
    cc.properties[:cc] = email
    cc.save
  end
end

# Overrides the shared investor kyc's full_name, which the step above sets equal to
# investor_name by default — placeholder scenarios need the two distinct so a passing
# assertion can't be coincidence of {{kyc_full_name}} and {{investor_name}} matching.
And('the shared investor kyc has full name {string}') do |full_name|
  @shared_investor_kyc.update_column(:full_name, full_name)
end

# Uploads a real file as a document directly on the shared InvestorKyc (via WithFolder's
# documents association) so an "adhoc_kyc_notification" notification's attachment_names can
# find it — analogous to "the first commitment has document ..." but for the KYC-mode owner.
And('the shared investor kyc has document {string} with file {string}') do |doc_name, file_name|
  create_investor_kyc_document(@shared_investor_kyc, doc_name, file_name)
end

# Links the first commitment to a freshly-created InvestorKyc with a known PAN, so a
# CustomNotification's attachment_password (e.g. "investor_kyc.PAN") resolves to a real,
# assertable value via document.owner (the commitment) -> investor_kyc -> PAN.
And('the first commitment has an investor kyc with PAN {string}') do |pan|
  cc = @fund.capital_commitments.order(:id).first
  investor = cc.investor
  kyc = InvestorKyc.new(
    investor: investor, entity: @fund.entity, verified: true,
    completed_by_investor: true, submission_status: "verified", full_name: investor.investor_name,
    PAN: pan
  )
  # save(validate: false) mirrors "the first two commitments share the same investor kyc" above —
  # InvestorKyc has many required fields unrelated to what this scenario is testing.
  kyc.save(validate: false)
  cc.update!(investor_kyc_id: kyc.id)
end

# Uploads a real file directly on the CustomNotification itself (its own WithFolder :documents
# association, distinct from attachment_names-resolved docs) — exercises the
# @custom_notification.documents.each branch of ApplicationMailer#attach_custom_notification_documents
And('the custom notification has document {string} with file {string}') do |doc_name, file_name|
  Document.create!(
    entity: @custom_notification.entity,
    name: doc_name,
    owner: @custom_notification,
    folder: @custom_notification.document_folder,
    user: @user,
    file: File.new("public/sample_uploads/#{file_name}", "r")
  )
end

# Uploads a real file as a document on the first commitment so attachment_names can find it
And('the first commitment has document {string} with file {string}') do |doc_name, file_name|
  cc = @fund.capital_commitments.order(:id).first
  Document.create!(
    entity: cc.entity,
    name: doc_name,
    owner: cc,
    folder: cc.document_folder,
    user: @user,
    file: File.new("public/sample_uploads/#{file_name}", "r")
  )
end

# Creates a document with a fabricated file_data size and NO bytes in storage, so the
# attachment size limit can be exercised without committing a large fixture.
#
# The absence of a real file is deliberate and load-bearing: ApplicationMailer#attach_doc /
# #pw_protect_attach_file would raise on `file.read` if they ever got that far, so these
# scenarios passing is itself the proof that attachment_allowed? short-circuits before the
# read rather than downloading a document only to discard it.
And('the first commitment has an oversized document {string} of {int} MB') do |doc_name, megabytes|
  cc = @fund.capital_commitments.order(:id).first
  doc = Document.new(entity: cc.entity, name: doc_name, owner: cc, folder: cc.document_folder, user: @user)
  doc.file_data = {
    "id" => "size-guard/#{doc_name.parameterize}.pdf",
    "storage" => "store",
    "metadata" => { "filename" => "#{doc_name}.pdf", "size" => megabytes * 1024 * 1024, "mime_type" => "application/pdf" }
  }.to_json
  doc.save!(validate: false)
end

And('the second commitment has an oversized document {string} of {int} MB') do |doc_name, megabytes|
  cc = @fund.capital_commitments.order(:id).second
  doc = Document.new(entity: cc.entity, name: doc_name, owner: cc, folder: cc.document_folder, user: @user)
  doc.file_data = {
    "id" => "size-guard/#{doc_name.parameterize}.pdf",
    "storage" => "store",
    "metadata" => { "filename" => "#{doc_name}.pdf", "size" => megabytes * 1024 * 1024, "mime_type" => "application/pdf" }
  }.to_json
  doc.save!(validate: false)
end

# Several documents that are each individually within the limit but together exceed it —
# covers the running-total half of the guard, which a per-document check alone would miss.
# Same as the second-commitment step below, on the FIRST commitment - the preview action always
# previews the first one, and the running-total rule has to be visible there too.
And('the first commitment has {int} documents of {int} MB each named {string}') do |count, megabytes, doc_name|
  cc = @fund.capital_commitments.order(:id).first
  count.times do |i|
    doc = Document.create!(
      entity: cc.entity, name: "#{doc_name} #{i + 1}", owner: cc, folder: cc.document_folder,
      user: @user, file: File.new("public/sample_uploads/sample_kyc1.pdf", "r")
    )
    data = JSON.parse(doc.file_data)
    data["metadata"]["size"] = megabytes * 1024 * 1024
    doc.update_column(:file_data, data.to_json)
  end
end

And('the second commitment has {int} documents of {int} MB each named {string}') do |count, megabytes, doc_name|
  cc = @fund.capital_commitments.order(:id).second
  count.times do |i|
    # Distinct names on purpose. attachments[] is keyed by filename, so same-named documents
    # collapse into ONE MIME part - three of those would be one attachment on the wire, not
    # three, and the running total would be measuring a message that never existed.
    doc = Document.create!(
      entity: cc.entity, name: "#{doc_name} #{i + 1}", owner: cc, folder: cc.document_folder,
      user: @user, file: File.new("public/sample_uploads/sample_kyc1.pdf", "r")
    )
    # Real bytes are kept here, unlike the single-document step above: the earlier documents
    # in this set are under the limit and must genuinely attach, so that the guard is proven
    # to fire on the accumulated total rather than on any one file. Only the reported size is
    # inflated, which is what attachment_allowed? reads.
    data = JSON.parse(doc.file_data)
    data["metadata"]["size"] = megabytes * 1024 * 1024
    doc.update_column(:file_data, data.to_json)
  end
end

# A document attached directly to the notification template, oversized. These go to EVERY
# recipient identically, which is why the controller can refuse the send synchronously.
And('the custom notification has an oversized document {string} of {int} MB') do |doc_name, megabytes|
  doc = Document.new(entity: @custom_notification.entity, name: doc_name,
                     owner: @custom_notification, folder: @custom_notification.document_folder,
                     user: @user)
  doc.file_data = {
    "id" => "size-guard/#{doc_name.parameterize}.pdf",
    "storage" => "store",
    "metadata" => { "filename" => "#{doc_name}.pdf", "size" => megabytes * 1024 * 1024, "mime_type" => "application/pdf" }
  }.to_json
  doc.save!(validate: false)
end

# The first commitment's investor must genuinely receive the email. Distinct from
# "all commitment investors receive..." which iterates every commitment and asserts nothing
# for one whose notification_users is empty - vacuously passing exactly where this matters.
Then('the first commitment investor receives the notification email') do
  first_cc = @fund.capital_commitments.order(:id).first
  recipients = first_cc.investor.notification_users(first_cc)
  expect(recipients).not_to be_empty, "notification_users is empty for the first commitment"
  recipients.each do |user|
    open_email(user.email)
    expect(current_email).not_to be_nil, "No email delivered to #{user.email}"
    expect(current_email.subject).to include @custom_notification.subject
  end
end

Then('the second commitment has no notification recipients') do
  second_cc = @fund.capital_commitments.order(:id).second
  msg = "expected the second commitment to have no recipients - otherwise this scenario does not test what it claims"
  expect(second_cc.investor.notification_users(second_cc)).to be_empty, msg
end

# Same as "the first commitment has document ..." but marks the document as generated
# (owner_tag: "Generated") and approved — proves an approved generated document still attaches
# normally, unlike its unapproved counterpart below. See Document#exclude_generated_unapproved.
And('the first commitment has a generated document {string} with file {string} that is approved') do |doc_name, file_name|
  cc = @fund.capital_commitments.order(:id).first
  Document.create!(
    entity: cc.entity,
    name: doc_name,
    owner: cc,
    folder: cc.document_folder,
    user: @user,
    owner_tag: "Generated",
    approved: true,
    file: File.new("public/sample_uploads/#{file_name}", "r")
  )
end

# Same as above but on the second commitment and left unapproved — proves
# documents_matching_attachment_name treats a generated-but-unapproved document as absent, so
# it can trigger missing_mandatory_attachment_names exactly like a genuinely missing document.
And('the second commitment has a generated document {string} with file {string} that is not approved') do |doc_name, file_name|
  cc = @fund.capital_commitments.order(:id).second
  Document.create!(
    entity: cc.entity,
    name: doc_name,
    owner: cc,
    folder: cc.document_folder,
    user: @user,
    owner_tag: "Generated",
    approved: false,
    file: File.new("public/sample_uploads/#{file_name}", "r")
  )
end

# Same as above but backdates created_at, so a scenario can deterministically control which of
# several matching documents is "the newest" (latest_doc_only picks by created_at desc)
And('the first commitment has document {string} with file {string} created {int} days ago') do |doc_name, file_name, days|
  cc = @fund.capital_commitments.order(:id).first
  doc = Document.create!(
    entity: cc.entity,
    name: doc_name,
    owner: cc,
    folder: cc.document_folder,
    user: @user,
    file: File.new("public/sample_uploads/#{file_name}", "r")
  )
  doc.update_column(:created_at, days.to_i.days.ago)
end

# Asserts each commitment investor's email has exactly `count` attachments — used to verify
# latest_doc_only=false attaches every matching document instead of just the newest
And('the notification email has {int} documents attached') do |count|
  @fund.capital_commitments.each do |cc|
    cc.investor.notification_users(cc).each do |user|
      open_email(user.email)
      filenames = current_email.attachments.map(&:filename)
      puts "## Attachments for #{user.email}: #{filenames.inspect}"
      expect(filenames.size).to eq(count), "Expected #{count} attachment(s) but got #{filenames.inspect}"
    end
  end
end

# Negative counterpart to "the notification email has the document {string} attached" — used to
# prove latest_doc_only=true excludes older matches, not just that the newer one happens to match
And('the notification email does not have the document {string} attached') do |doc_name|
  @fund.capital_commitments.each do |cc|
    cc.investor.notification_users(cc).each do |user|
      open_email(user.email)
      filenames = current_email.attachments.map(&:filename)
      puts "## Attachments for #{user.email}: #{filenames.inspect}"
      expect(filenames.any? { |f| f.include?(doc_name) }).to be(false),
                                                              "Expected no attachment containing '#{doc_name}' but got #{filenames.inspect}"
    end
  end
end

# Trigger with no commitment_ids → nil → FundNotificationJob sends to all commitments
# Deliberately WITHOUT triggered_by_user_id. "Skipped notification report falls back to the
# entity's company admins when no admin triggered the send" depends on that absence, and because
# @user is itself a company_admin the report reaches the same address either way - so passing a
# user here makes that scenario pass while testing nothing. Scenarios that need a trigger use
# "triggered by the admin for all commitments" below.
When('the adhoc notification is triggered for all commitments') do
  @fund.adhoc_notification(@custom_notification.id)
end

# Trigger with only the first commitment's id
When('the adhoc notification is triggered for the first commitment only') do
  first_cc = @fund.capital_commitments.order(:id).first
  @fund.adhoc_notification(@custom_notification.id, commitment_ids: [first_cc.id])
end

# Same as "for all commitments" but threads @user (the company_admin created via "there is a
# user ...") through as triggered_by_user_id — proves SkippedNotificationReportJob emails this
# specific admin instead of falling back to the entity's company admins.
When('the adhoc notification is triggered by the admin for all commitments') do
  @fund.adhoc_notification(@custom_notification.id, triggered_by_user_id: @user.id)
end

# Runs the report inline, scoped to the scenario's @custom_notification — mirrors how
# ApplicationMailer#record_notification_skip schedules it for real (Cucumber's :inline ActiveJob
# adapter already runs every enqueued job synchronously, so this just invokes the job directly
# like any other step) — see SkippedNotificationReportJob.
When('the skipped notification report runs') do
  SkippedNotificationReportJob.new.perform(@custom_notification.id)
end

# Trigger with no investor_kyc_ids → nil → FundNotificationJob (for an "adhoc_kyc_notification"
# email_method) sends to every unique investor_kyc linked to the fund
When('the adhoc notification is triggered for all investor kycs') do
  @fund.adhoc_notification(@custom_notification.id)
end

# Trigger with just the shared investor_kyc's id — proves the picker's selection also dedupes
When('the adhoc notification is triggered for the shared investor kyc only') do
  @fund.adhoc_notification(@custom_notification.id, investor_kyc_ids: [@shared_investor_kyc.id])
end

# Every commitment's notification_users should have received the email
Then('all commitment investors receive the notification email') do
  @fund.capital_commitments.each do |cc|
    recipients = cc.investor.notification_users(cc)
    puts "## Commitment #{cc} — #{recipients.count} recipient(s)"
    expect(recipients).not_to be_empty, "notification_users is empty for commitment #{cc} — check InvestorAccess / AccessRight setup"
    recipients.each do |user|
      open_email(user.email)
      puts "## Checking email for #{user.email}: #{current_email&.subject.inspect}"
      expect(current_email).not_to be_nil, "No email delivered to #{user.email}"
      expect(current_email.subject).to include @custom_notification.subject
    end
  end
end

# Every commitment's notification_users should have received the email, cc'd to the
# commitment-level cc address (proves FundCommitmentNotifier#email_data forwards
# CapitalCommitment#cc via additional_ccs, not just entity_setting.cc/InvestorAccess#cc).
Then('all commitment investors receive the notification email cc\'d to {string}') do |cc_email|
  @fund.capital_commitments.each do |cc|
    recipients = cc.investor.notification_users(cc)
    expect(recipients).not_to be_empty, "notification_users is empty for commitment #{cc}"
    recipients.each do |user|
      open_email(user.email)
      expect(current_email).not_to be_nil, "No email delivered to #{user.email}"
      expect(current_email.cc).to include(cc_email),
                                  "Expected cc #{cc_email} on email to #{user.email}, got #{current_email.cc.inspect}"
    end
  end
end

# Only the first commitment's users should have received the email
Then('only the first commitment investor receives the notification email') do
  first_cc = @fund.capital_commitments.order(:id).first
  recipients = first_cc.investor.notification_users(first_cc)
  puts "## First commitment #{first_cc} — #{recipients.count} recipient(s)"
  expect(recipients).not_to be_empty, "notification_users is empty for first commitment #{first_cc}"
  recipients.each do |user|
    open_email(user.email)
    puts "## Checking email for #{user.email}: #{current_email&.subject.inspect}"
    expect(current_email).not_to be_nil, "No email delivered to #{user.email}"
    expect(current_email.subject).to include @custom_notification.subject
  end
end

# The second commitment's users must NOT have received any email
And('the second commitment investor does not receive a notification email') do
  second_cc = @fund.capital_commitments.order(:id).second
  second_cc.investor.notification_users(second_cc).each do |user|
    open_email(user.email)
    puts "## Checking no email for #{user.email}: #{current_email&.subject.inspect}"
    expect(current_email).to be_nil, "Unexpected email '#{current_email&.subject}' delivered to #{user.email}"
  end
end

# Proves ApplicationMailer#record_notification_skip actually marked the Noticed::Notification
# for the second commitment's recipient(s), rather than just silently dropping the send.
And('the second commitment investor\'s notification is recorded as skipped with a reason mentioning {string}') do |doc_name|
  second_cc = @fund.capital_commitments.order(:id).second
  second_cc.investor.notification_users(second_cc).each do |user|
    notification = Noticed::Notification.where(recipient: user).where.not(skip_reason: nil).order(created_at: :desc).first
    expect(notification).not_to be_nil, "No skipped Notification found for #{user.email}"
    expect(notification.skip_reason).to include(doc_name)
  end
end

# Unlike the missing-attachment scenarios above (where only one commitment is affected), a
# blank body applies to every recipient of the custom notification - so this checks all of them.
Then('no commitment investor receives a notification email') do
  @fund.capital_commitments.each do |cc|
    cc.investor.notification_users(cc).each do |user|
      open_email(user.email)
      expect(current_email).to be_nil, "Unexpected email '#{current_email&.subject}' delivered to #{user.email}"
    end
  end
end

# Proves SkippedNotificationReportJob emailed the triggering admin (@user, set via
# "the adhoc notification is triggered by the admin for all commitments") a summary
# naming the skipped investor and the missing document, with a working link back into the
# app pre-filtered to the skipped notifications (SkippedNotificationReportJob#skipped_notifications_url,
# which relies on Noticed::Notification's skip_reason ransackable_attribute — config/initializers/noticed.rb).
Then('the triggering admin receives a skipped notification report mentioning {string}') do |doc_name|
  open_email(@user.email)
  expect(current_email).not_to be_nil, "No skipped-notification report delivered to #{@user.email}"
  expect(current_email.body.to_s).to include(doc_name)
  expect(current_email.body.to_s).to include("skip_reason_not_null")
end

# Fallback counterpart — no triggered_by_user_id was set, so the report should go to every
# company_admin of the fund's entity instead (here, just @user, who has that role).
Then('the entity\'s company admins receive a skipped notification report mentioning {string}') do |doc_name|
  open_email(@user.email)
  expect(current_email).not_to be_nil, "No skipped-notification report delivered to company admin #{@user.email}"
  expect(current_email.body.to_s).to include(doc_name)
  expect(current_email.body.to_s).to include("skip_reason_not_null")
end

# The blocked-send email must identify WHOSE document is oversized, not just the document.
#
# CapitalCommitment#to_s is what the message interpolates ("Delta Ventures, Folio: TEST-68484C"),
# so this asserts against the same string an operator would use to find the commitment in the
# app. A message that names only the file is unactionable on a real send: a fund with 137
# investors all holding a document called "Annual Report" gives the operator nowhere to start.
Then('the blocked-send email names the second commitment investor') do
  second_cc = @fund.capital_commitments.order(:id).second
  expect(current_email).not_to be_nil, "No blocked-send email to assert against — open_email must run first"
  # Unescaped before comparing: the body is HTML, so a factory-generated investor name like
  # "D'Amore LLC" is rendered as "D&#39;Amore LLC". Comparing raw passes or fails depending on
  # which names Faker happened to produce, which is how this assertion looked green on a
  # four-scenario run and red on the full suite.
  body = CGI.unescapeHTML(current_email.body.to_s)
  message = "Blocked-send email does not name #{second_cc} — the operator cannot tell which " \
            "investor's document is oversized. Body was: #{body}"
  expect(body).to include(second_cc.to_s), message
end

Then('the email body should not contain {string}') do |body_content|
  expect(current_email.body.to_s).not_to include(body_content)
end

# The email to each commitment investor should have the named document attached
And('the notification email has the document {string} attached') do |doc_name|
  @fund.capital_commitments.each do |cc|
    cc.investor.notification_users(cc).each do |user|
      open_email(user.email)
      filenames = current_email.attachments.map(&:filename)
      puts "## Attachments for #{user.email}: #{filenames.inspect}"
      expect(filenames.any? { |f| f.include?(doc_name) }).to be(true),
                                                             "Expected attachment containing '#{doc_name}' but got #{filenames.inspect}"
    end
  end
end

# Decodes the named attachment's actual bytes and opens it with the expected password via
# HexaPDF (already a Gemfile dependency) — proves pdftk actually encrypted it with THIS
# password, not just that some encryption dictionary is present.
And('the notification email attachment {string} is password protected with password {string}') do |doc_name, password|
  @fund.capital_commitments.each do |cc|
    cc.investor.notification_users(cc).each do |user|
      open_email(user.email)
      attachment = current_email.attachments.find { |a| a.filename.include?(doc_name) }
      expect(attachment).not_to be_nil, "No attachment containing '#{doc_name}' found"
      Tempfile.create(["attachment", ".pdf"]) do |tmp|
        tmp.binmode
        tmp.write(attachment.decoded)
        tmp.flush
        doc = HexaPDF::Document.open(tmp.path, decryption_opts: { password: password })
        expect(doc.encrypted?).to be(true), "Expected '#{doc_name}' to be password protected but it wasn't"
      end
    end
  end
end

# Negative counterpart — proves the flag being off (or unset) leaves the original,
# unencrypted PDF bytes untouched.
And('the notification email attachment {string} is not password protected') do |doc_name|
  @fund.capital_commitments.each do |cc|
    cc.investor.notification_users(cc).each do |user|
      open_email(user.email)
      attachment = current_email.attachments.find { |a| a.filename.include?(doc_name) }
      expect(attachment).not_to be_nil, "No attachment containing '#{doc_name}' found"
      Tempfile.create(["attachment", ".pdf"]) do |tmp|
        tmp.binmode
        tmp.write(attachment.decoded)
        tmp.flush
        expect(HexaPDF::Document.open(tmp.path).encrypted?).to be(false),
                                                                 "Expected '#{doc_name}' to NOT be password protected but it was"
      end
    end
  end
end

# Proves ApplicationMailer#adhoc_notification_link (overridden in CapitalCommitmentMailer)
# renders a "View Commitment" link, gated by CustomNotification#show_details_link
And('the notification email contains a link to view the commitment') do
  @fund.capital_commitments.each do |cc|
    cc.investor.notification_users(cc).each do |user|
      open_email(user.email)
      expect(current_email).not_to be_nil
      body = current_email.body.to_s
      expect(body).to include("View Commitment")
      expect(body).to include(capital_commitment_path(cc))
    end
  end
end

And('the notification email does not contain a link to view the commitment') do
  @fund.capital_commitments.each do |cc|
    cc.investor.notification_users(cc).each do |user|
      open_email(user.email)
      expect(current_email).not_to be_nil
      expect(current_email.body.to_s).not_to include("View Commitment")
    end
  end
end

# KYC-mode counterpart — proves FundInvestorKycMailer's own adhoc_notification_link override
And('the investor kyc notification email contains a link to view the kyc') do
  investor = @shared_investor_kyc.investor
  investor.notification_users(@shared_investor_kyc).each do |user|
    open_email(user.email)
    expect(current_email).not_to be_nil
    body = current_email.body.to_s
    expect(body).to include("View KYC")
    expect(body).to include(investor_kyc_path(@shared_investor_kyc))
  end
end

# Proves the dedup: two commitments share @shared_investor_kyc, but its investor should
# receive exactly one email with this subject — not two (one per commitment, the old behavior).
Then('exactly one notification email is sent for the shared investor kyc') do
  investor = @shared_investor_kyc.investor
  recipients = investor.notification_users(@shared_investor_kyc)
  expect(recipients).not_to be_empty, "notification_users is empty for shared investor kyc #{@shared_investor_kyc.id}"
  recipients.each do |user|
    matching = ActionMailer::Base.deliveries.select { |m| m.to.include?(user.email) && m.subject.include?(@custom_notification.subject) }
    puts "## Matching deliveries for #{user.email}: #{matching.size}"
    expect(matching.size).to eq(1), "Expected exactly 1 email to #{user.email} with subject '#{@custom_notification.subject}' but got #{matching.size}"
  end
end

# KYC-mode counterpart to "all commitment investors receive the notification email cc'd
# to {string}" — proves FundInvestorKycNotifier#email_data forwards the shared kyc's
# commitment-level cc via additional_ccs.
And('the investor kyc notification email is cc\'d to {string}') do |cc_email|
  investor = @shared_investor_kyc.investor
  investor.notification_users(@shared_investor_kyc).each do |user|
    open_email(user.email)
    expect(current_email).not_to be_nil, "No email delivered to #{user.email}"
    expect(current_email.cc).to include(cc_email),
                                "Expected cc #{cc_email} on email to #{user.email}, got #{current_email.cc.inspect}"
  end
end

# KYC-mode counterpart to "the notification email has the document {string} attached" —
# checks the shared investor kyc's recipient(s) instead of iterating every commitment.
And('the investor kyc notification email has the document {string} attached') do |doc_name|
  investor = @shared_investor_kyc.investor
  investor.notification_users(@shared_investor_kyc).each do |user|
    open_email(user.email)
    filenames = current_email.attachments.map(&:filename)
    puts "## Attachments for #{user.email}: #{filenames.inspect}"
    expect(filenames.any? { |f| f.include?(doc_name) }).to be(true),
                                                           "Expected attachment containing '#{doc_name}' but got #{filenames.inspect}"
  end
end

When('I open the actions menu on the first capital commitment') do
  first_cc = @fund.capital_commitments.order(:id).first
  visit(capital_commitment_path(first_cc))
  find("#commitment_actions").click
end

Then('I see a preview adhoc notification button') do
  expect(page).to have_css("[id^='capital_commitment_preview_adhoc_notification_']")
end

Then('I see {int} preview adhoc notification buttons') do |count|
  expect(page).to have_css("[id^='capital_commitment_preview_adhoc_notification_']", count: count)
end

Then('I do not see a preview adhoc notification button') do
  expect(page).not_to have_css("[id^='capital_commitment_preview_adhoc_notification_']")
end

When('I click the preview adhoc notification button for {string}') do |label|
  click_on("Preview Adhoc Fund Notification (#{label})")
end

Then('I see the adhoc notification preview with subject {string}') do |subject|
  expect(page).to have_content(subject)
end

Then('I see {string} listed as an attachment in the preview') do |doc_name|
  expect(page).to have_css("h6", text: "Attachments:")
  expect(page).to have_content(doc_name)
end

# The counterpart to the step above. An oversized document is refused by attachment_allowed?,
# so it never reaches mail.attachments - without the warning block the preview looks exactly
# like an attachment_names pattern that matched nothing, which is the opposite conclusion.
Then('I see {string} reported in the preview as over the size limit') do |doc_name|
  expect(page).to have_content("over the 7 MB limit"),
                  "Preview does not report the size problem, so an oversized document is " \
                  "indistinguishable from one that simply did not match."
  expect(page).to have_content(doc_name)
end

# Name-free on purpose: the three documents are created in the same second, so the
# created_at DESC order the resolver uses - and therefore WHICH of them tips the total - is
# not stable. What must be stable is that the preview says something at all.
Then('I see the preview report something over the size limit') do
  expect(page).to have_content("over the 7 MB limit"),
                  "Preview reports nothing, so a document dropped for the accumulated total is invisible."
end

Then('I see {int} attachments listed in the preview') do |count|
  expect(page).to have_css("h6", text: "Attachments:")
  within(:xpath, "//h6[contains(., 'Attachments:')]/following-sibling::ul[1]") do
    expect(page).to have_css("li", count: count)
  end
end

Then('I see no attachments listed in the preview') do
  expect(page).not_to have_css("h6", text: "Attachments:")
end

Then('the preview does not report anything over the size limit') do
  expect(page).not_to have_content("over the 7 MB limit")
end

# Placeholder substitution is verified per-commitment against CapitalCommitmentMailer::PLACEHOLDERS:
#   investor_name, fund_name, committed_amount, kyc_full_name, folio_id
#   + base placeholders: user_full_name, user_first_name, user_last_name, user_email, entity_name
Then('the adhoc notification placeholders are resolved correctly') do
  @fund.capital_commitments.each do |cc|
    cc.investor.notification_users(cc).each do |user|
      open_email(user.email)
      expect(current_email).not_to be_nil

      body = current_email.body.to_s

      # Known CapitalCommitmentMailer placeholders are resolved (token text gone)
      expect(body).to include(cc.investor.name)
      expect(body).not_to include("{{investor_name}}")

      expect(body).to include(@fund.name)
      expect(body).not_to include("{{fund_name}}")

      expect(body).to include(cc.committed_amount.format)
      expect(body).not_to include("{{committed_amount}}")

      expect(body).to include(cc.investor_kyc&.full_name || "")
      expect(body).not_to include("{{kyc_full_name}}")

      # Unknown placeholder is preserved as-is (catches typos)
      expect(body).to include("{{not_a_real_placeholder}}")
    end
  end
  clear_emails
end

# KYC-mode counterpart to "the adhoc notification placeholders are resolved correctly" —
# verifies FundInvestorKycMailer::PLACEHOLDERS: investor_name, fund_name, kyc_full_name
# + base placeholders, against the shared investor kyc's single recipient(s).
Then('the investor kyc notification placeholders are resolved correctly') do
  investor = @shared_investor_kyc.investor
  investor.notification_users(@shared_investor_kyc).each do |user|
    open_email(user.email)
    expect(current_email).not_to be_nil

    body = current_email.body.to_s

    expect(body).to include(@shared_investor_kyc.investor_name)
    expect(body).not_to include("{{investor_name}}")

    expect(body).to include(@fund.name)
    expect(body).not_to include("{{fund_name}}")

    expect(body).to include(@shared_investor_kyc.full_name)
    expect(body).not_to include("{{kyc_full_name}}")

    # Unknown placeholder is preserved as-is (catches typos)
    expect(body).to include("{{not_a_real_placeholder}}")
  end
  clear_emails
end
