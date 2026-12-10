# Steps moved from features/step_definitions/shared/investor.rb (2026-12-08): the ones used mostly by features under
# features/documents/. Helpers they call stay in features/step_definitions/shared/investor.rb.

Given('each Investor has an approved Investor Kyc') do
  @investor_kycs = @entity.investors.each do |investor|
    kyc = FactoryBot.build(:investor_kyc, entity: @entity, investor: investor,
                                          verified: true, completed_by_investor: true, submission_status: "verified")
    kyc.save(validate: false)
  end
  InvestorKyc.find_each do |kyc|
    kyc.update_columns(verified: true, completed_by_investor: true, submission_status: "verified")
  end
end

Given('the fund has a template {string} of type {string}') do |name, owner_tag|
  @template_name = name
  visit(fund_path(Fund.last))
  expect(page).to have_button("Actions", wait: 15) # page fully loaded before interacting
  click_on("Actions")
  find('#fund_setup_action_menu', wait: 10).hover # wait for dropdown, then reveal submenu
  new_template_link = find_link("New Template", wait: 10) # wait for submenu to open
  # bypass Playwright's hover/stability checks: the link has a Bootstrap tooltip
  # (data-bs-toggle="tooltip") that fades in on real mouse hover and intermittently
  # blocks/destabilizes the click
  page.execute_script("arguments[0].click()", new_template_link.native)
  fill_in('document_name', with: name)

  select(owner_tag, from: "document_owner_tag")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{name}.docx"), make_visible: true)
  page.execute_script('window.scrollTo(0, document.body.scrollHeight);')
  wait_for_upload("./public/sample_uploads/#{name}.docx") # JS direct-upload to /upload; returns once it lands (was sleep 10)
  toggle_on('document_template')
  click_on("Save")
  expect(page).to have_content("successfully")
end

Given('we Generate Investor Statement for the first capital commitment') do
  @capital_commitment = CapitalCommitment.last
  @capital_commitment.investor_kyc = InvestorKyc.last
  @capital_commitment.save!
  visit(capital_commitment_path(@capital_commitment))
  find("#commitment_actions").click
  # sleep(1)
  click_on("Generate Investor Statement")
  @start_date = Date.local_parse "01/01/2020"
  @end_date = Date.local_parse "01/01/2021"
  fill_in('capital_commitment_start_date', with: @start_date)
  fill_in('capital_commitment_end_date',   with: @end_date)
  # sleep(1)
  click_on("Generate Investor Statement")
  # sleep(2)
end

Then('we Generate Investor Statement for the first capital commitment again') do
  @og_soa_created_at = @capital_commitment.documents.generated.last.created_at
  steps %(
    Given we Generate Investor Statement for the first capital commitment
  )
end

Then('we Generate Investor Statement for the first capital commitment with different time') do
  @og_soa_created_at = @capital_commitment.documents.generated.last.created_at
  @capital_commitment = CapitalCommitment.last
  @capital_commitment.investor_kyc = InvestorKyc.last
  @capital_commitment.save!
  visit(capital_commitment_path(@capital_commitment))
  find("#commitment_actions").click
  # sleep(1)
  click_on("Generate Investor Statement")
  @start_date = Date.local_parse "01/02/2020"
  @end_date = Date.local_parse "01/02/2021"
  fill_in('capital_commitment_start_date', with: @start_date)
  fill_in('capital_commitment_end_date',   with: @end_date)
  click_on("Generate Investor Statement")
end

Then('the unapproved Investor Statement is replaced') do
  # Same underlying gap as the doc-list check above: under parallel-worker load
  # the read can briefly see a pre-replacement snapshot. Retry the query itself
  # (no page visit needed here -- .last issues a fresh query each call).
  eventually(timeout: 20) do
    expect(@capital_commitment.documents.generated.last.created_at).to be > @og_soa_created_at
  end
end

Given('the generated Investor Statement is approved') do
  @generated_soa = @capital_commitment.documents.generated.last.reload # reload clears stale owner association cache
  @generated_soa.approved = true
  @generated_soa.save!
end

Given('we Generate Commitment Agreement for the first capital commitment') do
  @capital_commitment = CapitalCommitment.last
  @capital_commitment.investor_kyc = InvestorKyc.last
  @capital_commitment.save!

  visit(capital_commitment_path(@capital_commitment))
  find("#commitment_actions").click
  click_on("Generate #{@template_name}")
  # sleep(2)
  click_on("Proceed")
  # sleep(2)
end

Then('we Generate Commitment Agreement for the first capital commitment with corrupt {string}') do |_string|
  steps %(
    Then we Generate Commitment Agreement for the first capital commitment again
  )
  # No sleep 3: the step that follows ("we get the email with error") retries until the
  # generation job's error email arrives
end

Then('we Generate Commitment Agreement for the first capital commitment again') do
  @original_doc = Document.where(owner_tag: "Generated").last
  visit(capital_commitment_path(@capital_commitment))
  find("#commitment_actions").click
  click_on("Generate #{@template_name}")
  click_on("Proceed")
end

Given('the commitment has a corrupted footer for the template') do
  Document.create!(entity: @capital_commitment.entity, name: "#{@template_name} Footer",
                   text: Faker::Company.catch_phrase, user: @user, owner: @capital_commitment,
                   folder: @capital_commitment.document_folder, file: File.new("public/sample_uploads/corrupt.pdf", "r"))
end

Given('the commitment has a corrupted header for the template') do
  Document.create!(entity: @capital_commitment.entity, name: "#{@template_name} Header",
                   text: Faker::Company.catch_phrase, user: @user, owner: @capital_commitment,
                   folder: @capital_commitment.document_folder, file: File.new("public/sample_uploads/corrupt.pdf", "r"))
end

# Rewrites one merge field in the template's .docx so it references
# `investor_kyc.full_name.gsub`, a real method chain that exists but raises
# ArgumentError when called with no args (String#gsub requires a pattern).
# This simulates a template setup mistake and lets us assert that the error
# email names the exact broken field instead of a bare Ruby error message.
Given('the template {string} has a corrupted merge field') do |template_name|
  require "zip"

  template_doc = Document.template.where(name: template_name).last
  corrupt_path = Rails.root.join("tmp", "corrupted_merge_field_#{SecureRandom.hex(4)}.docx").to_s

  template_doc.file.download { |tempfile| FileUtils.cp(tempfile.path, corrupt_path) }

  Zip::File.open(corrupt_path) do |zip|
    xml = zip.read("word/document.xml")
    corrupted_xml = xml.sub("=investor_kyc.full_name", "=investor_kyc.full_name.gsub")
    raise "Merge field to corrupt not found in template #{template_name}" if corrupted_xml == xml

    zip.get_output_stream("word/document.xml") { |f| f.write(corrupted_xml) }
  end

  template_doc.file = File.open(corrupt_path, "rb")
  template_doc.save!
  FileUtils.rm_f(corrupt_path)
end

Then('the original document is replaced') do
  # Same underlying gap as the doc-list check above: under parallel-worker load
  # the read can briefly see a pre-replacement snapshot. Retry the query itself.
  eventually(timeout: 20) do
    @generated_doc = Document.where(owner_tag: "Generated").last
    expect(@generated_doc).not_to eq(@original_doc)
    expect(@generated_doc.created_at).to be > @original_doc.created_at
  end
end

Then('the last generated document is approved') do
  @doc = Document.where(owner_tag: "Generated").last
  @doc.approved = true
  @doc.save!
end

Given('we Generate All Documents for the first capital commitment') do
  @capital_commitment = CapitalCommitment.last
  @capital_commitment.investor_kyc = InvestorKyc.last
  @capital_commitment.save!

  visit(capital_commitment_path(@capital_commitment))
  find("#commitment_actions").click
  click_on("Generate All Documents")
  click_on("Proceed")
end

Then('we get the email with error {string}') do |error|
  @user = User.first
  # The error email is sent by the generation job, which can still be running when this step
  # starts: retry until it arrives (was a fixed sleep(1), which lost the race once the steps
  # before it stopped sleeping).
  eventually(timeout: 20) do
    current_email = nil
    emails_sent_to(@user.email).each do |email|
      puts "#{email.subject} #{email.to} #{email.cc} #{email.bcc}"
      current_email = email if email.subject.downcase.include?("errors")
    end
    expect(current_email).not_to be_nil, "No email found for #{@user.email} with subject 'Errors'"
    # The HTML body escapes the error (a Faker name like "O'Connell" arrives as O&#39;Connell)
    expect(CGI.unescapeHTML(current_email.body.to_s)).to include error
  end
end

Then('we get the email with approved document exists error') do
  error = "Approved document already exists for  #{@capital_commitment.investor_kyc.full_name} - #{@capital_commitment.folio_id} with template #{@template_name}"
  steps %(
    Then we get the email with error "#{error}"
  )
end

Then('the {string} is successfully generated') do |name|
  # With :inline job adapter the job runs synchronously and the completion flash
  # ("N document(s) generated successfully") replaces the async "started" flash
  # before this assertion could catch it. Accept either message, singular or plural.
  expect(page).to have_content(
    /Documentation generation started|Document generation has started|documents? generated/i,
    wait: 20
  )
  # The default name, unless the template sets its own name pattern (checked by its own step)
  template = Document.templates.find_by(name:)
  if template&.json_fields&.dig(GeneratedDocumentName::PATTERN_FIELD).blank?
    expected_name = if name.include?("Investor Statement")
                      "#{name} #{@start_date.strftime('%d %B,%Y')} to #{@end_date.strftime('%d %B,%Y')} - #{@capital_commitment}"
                    else
                      "#{name} - #{@capital_commitment}"
                    end
  end
  generated_doc = nil
  # current_url is racy here: the completion banner is delivered live over
  # ActionCable and can land on this (pre-redirect) form page before the
  # controller's redirect actually navigates the browser, so current_url can
  # still be the generate-form URL rather than the commitment page. Visit the
  # commitment's own page directly instead of trusting current_url.
  #
  # The Documents tab is rendered server-side on load (capital_commitment.documents
  # in _manager_details.html.erb), not lazy-loaded via a turbo_frame — so waiting
  # on the already-loaded DOM (have_content wait:) cannot help if the document
  # isn't in this response. Under parallel-worker load the read can briefly land
  # on a DB snapshot from before the write commits, so retry the whole visit
  # (forcing a fresh read each time) rather than just waiting on one page load.
  # wait: 1 keeps each attempt cheap -- eventually's own retries (fresh visits)
  # are what actually help here, not Capybara's default 15s intra-page poll.
  begin
    eventually(timeout: 40) do
      visit(capital_commitment_path(@capital_commitment))
      page.execute_script('window.scrollTo(0, document.body.scrollHeight);')
      expect(page).to have_content("Generated", wait: 1)
      # The "started" flash above arrives over ActionCable when the job begins, and the inline job keeps running
      # in Puma after the visit leaves the form. A step that generates again (a different period) already sees
      # "Generated" from the earlier document, so wait for THIS document, not for any generated one.
      generated_doc = Document.where(owner_tag: "Generated").last
      expect(generated_doc&.name).to eq(expected_name) if expected_name
    end
  rescue RSpec::Expectations::ExpectationNotMetError => e
    # Diagnostic-only: after 40s of genuine retries the doc still isn't showing.
    # Dump what actually happened server-side instead of guessing blind next time.
    @capital_commitment.reload
    puts "DEBUG [doc gen]: capital_commitment##{@capital_commitment.id} documents.count = #{@capital_commitment.documents.count}"
    puts "DEBUG [doc gen]: recent UserAlerts for entity##{@capital_commitment.entity_id} = " \
         "#{UserAlert.where(entity_id: @capital_commitment.entity_id).order(created_at: :desc).limit(5).pluck(:level, :message, :created_at).inspect}"
    puts "DEBUG [doc gen]: last mail delivered = #{ActionMailer::Base.deliveries.last&.subject.inspect}"
    raise e
  end
  expect(generated_doc.name.include?(name)).to eq(true)
  expect(generated_doc.name.include?(@capital_commitment.investor_kyc.full_name)).to eq(true)
end

Given('the first capital commitment has params {string}') do |string|
  @first_cc = CapitalCommitment.first
  key_values(@first_cc, string)
  @first_cc.save!
  puts @first_cc.to_json
end

Given('the template has esignatures {string}') do |string|
  @template ||= Document.where(template: true).last
  esigns = string.split(",")
  esigns.each_with_index do |label, idx|
    if label.ends_with?("signatories")
      FactoryBot.create(:e_signature, document: @template, label: label, entity: @template.entity, position: idx + 1)
    else
      # label is other
      email = label.split(":").last.strip
      FactoryBot.create(:e_signature, document: @template, label: "Other", entity: @template.entity, notes: email, position: idx + 1)
    end
  end
end

Then('The document generation fails with error {string}') do |error|
  doc = FactoryBot.build(:document, entity: @entity, user: @entity.employees.sample, owner: @first_cc, folder: @first_cc.document_folder, name: "Temp Doc", owner_tag: "Generated")
  doc.e_signatures = @template.e_signatures_for(@first_cc)
  expect(doc.valid?).to be false
  expect(doc.errors.full_messages.join(",")).to include error
end

Then('the document has {string} e_signatures') do |_string|
  allow_any_instance_of(DigioEsignHelper).to receive(:hit_digio_esign_api).and_return(sample_doc_esign_init_response)
  allow_any_instance_of(DigioEsignHelper).to receive(:retrieve_signed).and_return(retrieve_signed_response)
  # stub DigioEsignHelper's sign method to return
  @doc = Document.order(:created_at).last
  @esign1 = FactoryBot.create(:e_signature, document: @doc, entity: @doc.entity, email: "shrikantgour018@gmail.com", position: 1)
  @esign2 = FactoryBot.create(:e_signature, document: @doc, entity: @doc.entity, email: "aseemak56@yahoo.com", position: 2)
  visit(document_path(@doc))
  # sleep(2)
  click_on("Signatures")
  # sleep(1)
  click_on("Send For eSignatures")
  # Was sleep(4): the flash renders once the send request (its EsignJob runs inline) has committed
  wait_for_esign_flash(ESIGN_SENT_FLASH)
end

Then('the document has {string} e_signatures by Docusign') do |_string|
  allow_any_instance_of(DocusignEsignHelper).to receive(:get_envelope).and_return(docusign_get_envelope)
  allow_any_instance_of(ApiCreator).to receive(:create_envelope_api).and_return(docusign_envelope_api)
  allow_any_instance_of(DocusignEsignHelper).to receive(:send_document_for_esign).and_return(sample_docusign_esign_init_response)
  @doc = Document.order(:created_at).last
  @esign1 = FactoryBot.create(:e_signature, document: @doc, entity: @doc.entity, email: "shrikantgour018@gmail.com", position: 1)
  @esign2 = FactoryBot.create(:e_signature, document: @doc, entity: @doc.entity, email: "aseemak56@yahoo.com", position: 2)
  allow_any_instance_of(DocusignEsignHelper).to receive(:get_recipients).and_return(docusign_envelope_recipients_api(%w[sent sent], ESignature.pluck(:email)))
  # stub DigioEsignHelper's sign method to return
  visit(document_path(@doc))
  # sleep(2)
  click_on("Signatures")
  # sleep(1)
  click_on("Send For eSignatures")
  # Let the Send request finish before navigating away - visiting mid-flight raced it, which is
  # what the next step's sleep(5) used to cover for
  wait_for_esign_flash(ESIGN_SENT_FLASH)
  visit(document_path(@doc))
end

Then('when the document is approved') do
  @doc = Document.last
  @doc.approved = true
  @doc.save!
end

Then('the document has {string} e_signatures with status {string}') do |_string, string2|
  allow_any_instance_of(DigioEsignHelper).to receive(:hit_digio_esign_api).and_return(sample_doc_esign_init_response)
  allow_any_instance_of(DigioEsignHelper).to receive(:retrieve_signed).and_return(retrieve_signed_response)

  # stub DigioEsignHelper's sign method to return
  @doc = Document.order(:created_at).last
  string2 = nil if string2 == "nil"
  @esign1 = FactoryBot.create(:e_signature, document: @doc, entity: @doc.entity, email: "shrikantgour018@gmail.com", position: 1, status: string2)
  @esign2 = FactoryBot.create(:e_signature, document: @doc, entity: @doc.entity, email: "aseemak56@yahoo.com", position: 2, status: string2)
  visit(document_path(@doc))
  # sleep(2)
  click_on("Signatures")
  # sleep(1)
  click_on("Send For eSignatures")
  # Let the send finish here - the next step's sleep(3) used to cover this in-flight request
  wait_for_esign_flash(ESIGN_SENT_FLASH)
end

Then('the document is signed by the signatories') do
  allow_any_instance_of(DigioEsignHelper).to receive(:download).and_return(download_response)
  allow_any_instance_of(DigioEsignHelper).to receive(:download_audit_trail).and_return(download_response)
  allow_any_instance_of(DigioEsignHelper).to receive(:retrieve_signed).and_return(retrieve_signed_response_signed)

  # No sleep(3): the previous step now waits for its send request to finish
  visit(current_path)
  # sleep(2)
  click_on("Signatures")
  # sleep(1)
  click_on("Get eSignatures' updates")
  # DocumentEsignUpdateJob runs inside the request, so the flash means the signed statuses (and
  # the esign log the next step reads straight from the DB) are committed
  wait_for_esign_flash(ESIGN_UPDATES_FLASH)
end

Then('the document is signed by the docusign signatories') do
  allow_any_instance_of(DocusignEsignHelper).to receive(:get_envelope).and_return(docusign_get_envelope)
  allow_any_instance_of(ApiCreator).to receive(:create_envelope_api).and_return(docusign_envelope_api)
  allow_any_instance_of(DocusignEsignHelper).to receive(:get_recipients).and_return(docusign_envelope_recipients_api(%w[completed completed], ESignature.pluck(:email)))
  allow_any_instance_of(DocusignEsignHelper).to receive(:download).and_return(docusign_download_response)
  # No sleep(5): the previous step now waits for its Send request to finish
  visit(current_url)
  # sleep(3)
  click_on("Signatures")
  # sleep(2)
  # click_on("Get eSignatures' updates")
end

Then('the esign completed document is present') do
  # allow_any_instance_of(DigioEsignHelper).to receive(:download).and_return(download_response)
  @doc = Document.where(owner_tag: "Generated").last
  # No sleep(4)/sleep(1): the previous step now waits for its Get updates request to finish, and
  # the "Signed" assertions below wait for the page themselves
  visit(document_path(@doc))
  click_on("Signatures")
  expected_status = "Signed"
  expect(page).to have_content(expected_status)
  visit(capital_commitment_path(@capital_commitment))
  # click_on("Documents")
  # the signed document owner tag will be signed
  expect(page).to have_content("Signed").once
end

Then('the docusign esign completed document is present') do
  allow_any_instance_of(ApiCreator).to receive(:create_envelope_api).and_return(docusign_envelope_api)
  allow_any_instance_of(DocusignEsignHelper).to receive(:get_recipients).and_return(docusign_envelope_recipients_api(%w[completed completed], ESignature.pluck(:email), "completed"))
  allow_any_instance_of(DocusignEsignHelper).to receive(:download).and_return(docusign_download_response)
  click_on("Get eSignatures' updates")
  # Turbo submits the form asynchronously so click_on returns before the server
  # finishes the request.  DocumentEsignUpdateJob runs inline inside that request
  # (and EsignUpdateJob via the :inline adapter), so the "signed" statuses are
  # committed before the redirect response is sent.  Waiting for the redirect's
  # flash notice therefore guarantees the DB is ready before we reload below.
  # (The ActionCable "eSign status updated" toast is broadcast to the pre-redirect
  # page and is wiped by the navigation, so it is not a reliable wait target.)
  expect(page).to have_content("Fetching Updates for eSignatures", wait: 20)
  visit(document_path(@doc))
  click_on("Signatures")
  expected_status = "Signed"
  page.execute_script('window.scrollTo(0, document.body.scrollHeight);')
  expect(page).to have_content(expected_status, wait: 20)
  visit(capital_commitment_path(@capital_commitment))
  expect(page).to have_content("Signed", wait: 20).once
end

Given('the template has esigns setup') do
  @fund.esign_emails = "shrikantgour018@gmail.com,aseemak56@yahoo.com"
  @fund.save!

  @doc = Document.where(template: true).last
  @template_esign1 = FactoryBot.create(:e_signature, document: @doc, entity: @doc.entity, label: "Fund Signatories", position: 1, status: "")
  @template_esign2 = FactoryBot.create(:e_signature, document: @doc, entity: @doc.entity, label: "Investor Signatories", position: 2, status: "")
end

Then('the document has esignatures based on the template') do
  visit(capital_commitment_path(@capital_commitment))
  # click_on("Documents")
  # expect generated Document
  expect(page).to have_content(@template_name)
  # visit the document page
  click_on(@template_name)
  click_on("Signatures")
  # page should contain emails of all Signatories
  @fund.esign_emails.split(",").each do |email|
    expect(page).to have_content(email)
  end
  @capital_commitment.esign_emails.split(",").each do |email|
    expect(page).to have_content(email)
  end
end

Then('the document get digio callbacks') do
  allow_any_instance_of(DigioEsignHelper).to receive(:download).and_return(download_response)
  allow_any_instance_of(DigioEsignHelper).to receive(:download_audit_trail).and_return(download_response)

  @doc = Document.last
  # @doc.update_column(:provider_doc_id, "DID2312191801389959UDGNBWGRGCSC1")
  ap @doc.e_signatures.pluck(:status)
  callbacks = [digio_callback_first_signed, digio_callback_second_signed, digio_callback_first_signed, digio_callback_both_signed, digio_callback_second_signed, digio_callback_both_signed]
  # Fire the callbacks concurrently (out-of-order, duplicate webhooks are the point of the test),
  # then wait for all of them: the next step used to sleep(4) to cover these unjoined threads
  threads = callbacks.map do |cb|
    Thread.new do
      hit_signature_progress(cb)
      ap @doc.e_signatures.pluck(:status)
    end
  end
  threads.each(&:join)
end

Then('the document is partially signed') do
  allow_any_instance_of(DigioEsignHelper).to receive(:hit_digio_esign_api).and_return(sample_doc_esign_init_response)
  allow_any_instance_of(DigioEsignHelper).to receive(:retrieve_signed).and_return(retrieve_signed_response_first_signed)

  visit(document_path(@doc))
  click_on("Signatures")
  # sleep(1)
  click_on("Send For eSignatures")
  # Was sleep(3)
  wait_for_esign_flash(ESIGN_SENT_FLASH)
  visit(current_path)
  click_on("Signatures")
  # sleep(1)
  click_on("Get eSignatures' updates")
  # The visit below used to race this request with no wait at all
  wait_for_esign_flash(ESIGN_UPDATES_FLASH)
  visit(current_path)
  click_on("Signatures")
  # sleep(2)
  # page should contain status requested
  expect(page).to have_content("Requested")
  expect(page).to have_content("Signed")
end

Then('the document is partially signed by Docusign') do
  allow_any_instance_of(DocusignEsignHelper).to receive(:get_envelope).and_return(docusign_get_envelope)
  allow_any_instance_of(ApiCreator).to receive(:create_envelope_api).and_return(docusign_envelope_api)
  allow_any_instance_of(DocusignEsignHelper).to receive(:send_document_for_esign).and_return(sample_docusign_esign_init_response)
  @doc = Document.order(:created_at).last
  @esign1 = FactoryBot.create(:e_signature, document: @doc, entity: @doc.entity, email: "shrikantgour018@gmail.com", position: 1)
  @esign2 = FactoryBot.create(:e_signature, document: @doc, entity: @doc.entity, email: "aseemak56@yahoo.com", position: 2)
  allow_any_instance_of(DocusignEsignHelper).to receive(:get_recipients).and_return(docusign_envelope_recipients_api(%w[completed sent], ESignature.pluck(:email)))
  visit(document_path(@doc))
  # sleep(2)
  click_on("Signatures")
  # sleep(1)
  click_on("Send For eSignatures")
  # Was sleep(2): the flash renders once the request (its EsignJob runs inline) has committed
  wait_for_esign_flash(ESIGN_SENT_FLASH)
  visit(document_path(@doc))
  visit(current_path)
  click_on("Signatures")
  # sleep(1)
  click_on("Get eSignatures' updates")
  # Was sleep(8): DocumentEsignUpdateJob runs inside the request, so the flash means it is done
  wait_for_esign_flash(ESIGN_UPDATES_FLASH)
  visit(current_path)
  click_on("Signatures")
  # page should contain status requested
  expect(page).to have_content("Requested")
  expect(page).to have_content("Signed")
end

Then('the document esign is cancelled') do
  allow_any_instance_of(DigioEsignHelper).to receive(:hit_cancel_esign_api).and_return(cancel_api_success_response)

  visit(document_path(@doc))
  click_on("Signatures")
  # sleep(1)
  click_on("Cancel eSignatures")
  # Wait for the cancel PATCH to finish. button_to submits via Turbo (a fetch, not a page navigation),
  # so the click returns while the request is still in flight; the next step's visit then raced it -
  # the show page loaded the document before the cancel committed (status "Requested") and its
  # signatures after it ("Cancelled"), so "Re-Send for eSignatures" never rendered.
  expect(page).to have_content("Document's eSignature(s) was cancelled")
  expect(@doc.reload.esign_status.downcase).to eq("cancelled")
end

Then('the docusign document esign is cancelled') do
  allow_any_instance_of(DocusignEsignHelper).to receive(:cancel_docusign_api).and_return(cancel_docusign_api_response)

  visit(document_path(@doc))
  click_on("Signatures")
  # sleep(1)
  click_on("Cancel eSignatures")
  # Was sleep(3): cancel_esign redirects with one of these once the cancel has committed
  wait_for_esign_flash(ESIGN_CANCEL_FLASH)
  expect(@doc.reload.esign_status.downcase).to(eq("cancelled"))
end

Then('the document can be resent for esign') do
  allow_any_instance_of(DigioEsignHelper).to receive(:hit_digio_esign_api).and_return(sample_doc_esign_init_response)
  allow_any_instance_of(DigioEsignHelper).to receive(:retrieve_signed).and_return(retrieve_signed_response_first_signed)

  # sleep(2)
  expect(page).to have_content("Re-Send for eSignatures")
  click_on("Re-Send for eSignatures")
  # Was sleep(2)
  wait_for_esign_flash(ESIGN_SENT_FLASH)
  visit(current_path)
  click_on("Signatures")
  # sleep(1)
  click_on("Get eSignatures' updates")
  # The visit below used to race this request with no wait at all
  wait_for_esign_flash(ESIGN_UPDATES_FLASH)
  visit(current_path)
  click_on("Signatures")
  # sleep(2)
  # page should contain status requested
  expect(page).to have_content("Requested")
  expect(page).to have_content("Signed")
end

Then('the docusign document can be resent for esign') do
  allow_any_instance_of(DocusignEsignHelper).to receive(:get_envelope).and_return(docusign_get_envelope)
  allow_any_instance_of(ApiCreator).to receive(:create_envelope_api).and_return(docusign_envelope_api)
  allow_any_instance_of(DocusignEsignHelper).to receive(:send_document_for_esign).and_return(sample_docusign_esign_init_response)
  allow_any_instance_of(DocusignEsignHelper).to receive(:get_recipients).and_return(docusign_envelope_recipients_api(%w[completed sent], ESignature.pluck(:email)))

  # sleep(2)
  expect(page).to have_content("Re-Send for eSignatures")
  click_on("Re-Send for eSignatures")
  # Was sleep(3). The page still shows the cancel step's flash, which ESIGN_SENT_FLASH cannot match
  wait_for_esign_flash(ESIGN_SENT_FLASH)
  visit(current_path)
  click_on("Signatures")
  # sleep(1)
  click_on("Get eSignatures' updates")
  # Was sleep(4)
  wait_for_esign_flash(ESIGN_UPDATES_FLASH)
  visit(current_path)
  click_on("Signatures")
  # page should contain status requested
  expect(page).to have_content("Requested")
  expect(page).to have_content("Signed")
end

Then('the document and esign status is cancelled') do
  visit(document_path(@doc))
  click_on("Signatures")
  # sleep(1)
  expect(page).to have_content("Cancelled", minimum: 3)
end

Then('the esign log is present') do
  @doc = Document.where(owner_tag: "Generated").last
  expect(@doc.esign_log.present?).to(eq(true))
end
