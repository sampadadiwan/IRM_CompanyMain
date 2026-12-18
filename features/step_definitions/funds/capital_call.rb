

Then('I get the error {string}') do |string|
  expect(page).to have_content(string)
end

Then('the capital call collected amount should be {string}') do |arg|
  # sleep((1)
  @capital_call.reload
  expect(@capital_call.collected_amount).to eq(Money.new(arg.to_i * 100, @capital_call.fund.currency))
  expect(@capital_call.fund.collected_amount).to eq(Money.new(arg.to_i * 100, @capital_call.fund.currency))
end

Then('the remittance rollups should be correct') do
  # Recalculate all counter caches from DB before asserting.
  # Needed because investor_kyc_id may be linked to commitments after remittances were
  # created, so the incremental counter_culture delta never ran for that KYC.
  CapitalRemittance.counter_culture_fix_counts
  # Call rollups
  CapitalCall.find_each do |capital_call|
    capital_call.reload
    puts "Checking rollups for #{capital_call.name}"
    expect(capital_call.capital_fee_cents).to eq(capital_call.capital_remittances.sum(:capital_fee_cents))
    expect(capital_call.other_fee_cents).to eq(capital_call.capital_remittances.sum(:other_fee_cents))
    expect(capital_call.collected_amount_cents).to eq(capital_call.capital_remittances.verified.sum(:collected_amount_cents))
    expect(capital_call.call_amount_cents).to eq(capital_call.capital_remittances.sum(:call_amount_cents))

    # Fund rollups
    fund = capital_call.fund
    puts "Checking rollups for fund #{fund.name}"
    expect(fund.capital_fee_cents).to eq(fund.capital_remittances.sum(:capital_fee_cents))
    expect(fund.other_fee_cents).to eq(fund.capital_remittances.sum(:other_fee_cents))
    expect(fund.call_amount_cents).to eq(fund.capital_remittances.sum(:call_amount_cents))
    expect(fund.collected_amount_cents).to eq(fund.capital_remittances.verified.sum(:collected_amount_cents))

    fund.capital_commitments.each do |cc|
      # Commitment rollups
      puts "Checking rollups for commitment #{cc}"
      expect(cc.collected_amount_cents).to eq(cc.capital_remittances.verified.sum(:collected_amount_cents))
      expect(cc.folio_collected_amount_cents).to eq(cc.capital_remittances.verified.sum(:folio_collected_amount_cents))
      expect(cc.call_amount_cents).to eq(cc.capital_remittances.sum(:call_amount_cents))
      expect(cc.folio_call_amount_cents).to eq(cc.capital_remittances.sum(:folio_call_amount_cents))

      # KYC rollups — aggregate through investor_kyc_id FK chain, matching counter_culture setup
      next unless cc.investor_kyc

      puts "Checking rollups for KYC #{cc.investor_kyc}"
      kyc_remittances = CapitalRemittance.joins(:capital_commitment).where(capital_commitments: { investor_kyc_id: cc.investor_kyc.id })
      cc.investor_kyc.reload
      expect(cc.investor_kyc.call_amount_cents).to eq(kyc_remittances.sum(:call_amount_cents))
      expect(cc.investor_kyc.collected_amount_cents).to eq(kyc_remittances.verified.sum(:collected_amount_cents))
      expect(cc.investor_kyc.other_fee_cents).to eq(kyc_remittances.sum(:other_fee_cents))
    end
  end
end

Given('the fund has {string} capital call') do |count|
  (1..count.to_i).each do |_i|
    cc = FactoryBot.build(:capital_call, fund: @fund)
    CapitalCallCreate.wtf?(capital_call: cc)
    puts "\n####CapitalCall####\n"
    puts cc.to_json
  end

  @fund.reload
end

Given('the capital calls are approved') do
  @fund.capital_calls.each do |cc|
    cc.approved = true
    cc.approved_by_user = @user
    CapitalCallUpdate.wtf?(capital_call: cc)
  end
end

# A BLOCKED send does not leave deliveries empty — the operator's "not sent" report is itself
# an email. Asserting emptiness would fail for the right reason while reading like the wrong
# one, so this separates the two: no investor may receive a notice, and the operator MUST
# receive the report. "Nothing was sent at all" would also pass if the preflight silently did
# nothing, which is the failure mode this whole feature exists to prevent.
Then('no {word} notice reaches an investor, only the blocked-send report') do |_kind|
  reports, others = ActionMailer::Base.deliveries.partition { |m| m.subject.to_s.include?("not sent") }
  # Only mail to the fund's investor contacts counts as a notice. Staff mail is not what this guards, and
  # some of it arrives late: the journey's "Needs your review" email to the step owner is delivered by
  # the browser's earlier request on the app server's thread, and can land after the deliveries were
  # cleared - which used to fail this step at random.
  investor_emails = InvestorAccess.where(entity_id: @fund.entity_id).pluck(:email).map(&:downcase)
  notices = others.select { |m| (Array(m.to) + Array(m.cc)).map(&:downcase).intersect?(investor_emails) }

  expect(notices).to be_empty,
                     "Expected the oversized attachment to stop every notice, but these were sent: " \
                     "#{notices.map(&:subject).inspect}"
  expect(reports).not_to be_empty,
                         "The send was stopped but nobody was told — no blocked-send report was delivered."

  # The report has to be actionable, which is the whole point of the table: which email, which
  # investor, which document, how big.
  body = reports.first.body.to_s
  expect(body).to include("Investor / Folio")
  expect(body).to include("Why it was blocked")
  expect(body).to include("NO emails were sent - the entire send was stopped")
end

Then('Given I upload {string} file for Call remittances of the fund') do |file|
  visit(capital_call_path(@capital_call))
  click_tab("Remittances")
  # sleep((2)
  click_on("Upload / Download")
  # The menu item, not the journey card's "Upload Remittances" button (shown while an Upload call has none)
  within(".dropdown-menu.show") { click_on("Upload Remittances") }
  fill_in('import_upload_name', with: "Test Upload")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{file}"), make_visible: true)
  # sleep((2)
  click_on("Save")
  # sleep(2)
  expect(page).to have_content("Import Upload:")
  ImportUploadJob.perform_now(ImportUpload.last.id)
  # sleep(4)
  expect(ImportUpload.last.failed_row_count).to eq(0)
  expect(ImportUpload.last.status).to eq("Completed")
end

Then('There should be {string} capital calls created') do |count|
  expect(@fund.capital_calls.count).to eq(count.to_i)
end

Then('the capital calls must have the data in the sheet') do
  file = File.open("./public/sample_uploads/#{@import_file}", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  capital_calls = @fund.capital_calls.order(id: :asc).to_a
  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row

    # create hash from headers and cells
    user_data = [headers, row].transpose.to_h
    cc = capital_calls[idx - 1]
    puts "Checking import of #{cc.name}"
    expect(cc.name).to eq(user_data["Name"].strip)
    expect(cc.fund.name).to eq(user_data["Fund"])
    expect(cc.close_percentages["First Close"].to_d).to eq(user_data["Percentage Called"].to_d) # json: stored as a string
    expect(cc.due_date).to eq(Date.local_parse(user_data["Due Date"]))
    user_data["Unit Price/Premium"].split(",").each do |unit_price|
      puts "Checking unit price #{unit_price}"
      unit_type, price, premium = unit_price.split(":")
      expect(cc.unit_prices[unit_type.strip]["price"]).to eq(price)
      expect(cc.unit_prices[unit_type.strip]["premium"]).to eq(premium)
    end
    expect(cc.import_upload_id).to eq(ImportUpload.last.id)
  end
end

Then('the remittances are generated for the capital calls') do
  Fund.find_each do |fund|
    fund.capital_calls.each do |cc|
      commitments = fund.capital_commitments
      puts "Checking remittances for #{cc.name} #{commitments.count} #{cc.capital_remittances.count}"
      expect(cc.capital_remittances.count).to eq(commitments.count)
      expect(cc.capital_remittances.sum(:call_amount_cents)).to eq(cc.call_amount_cents)
      expect(cc.capital_remittances.verified.sum(:collected_amount_cents)).to eq(cc.collected_amount_cents)
      # Ensure status are set correctly post the import
      cc.capital_remittances.each do |cr|
        expect(cr.status).to eq(cr.set_status) if cr.verified
      end
    end
  end
end

Then('if the last remittance payment is deleted') do
  CapitalRemittancePayment.last&.destroy
end

Then('if the first remittance is deleted') do
  CapitalRemittance.first&.destroy
end

Then('Given I upload {string} file for the remittances of the capital call') do |file|
  @import_file = file
  visit(capital_call_path(@fund.capital_calls.first))
  click_tab("Remittances")
  # sleep((2)
  click_on("Upload / Download")
  click_on("Upload Payments")
  # sleep((2)
  fill_in('import_upload_name', with: "Test Upload")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{@import_file}"), make_visible: true)
  # sleep((2)
  click_on("Save")
  expect(page).to have_content("Import Upload:")
  # sleep((2)
  ImportUploadJob.perform_now(ImportUpload.last.id)
  # sleep((4)
  # binding.pry if ImportUpload.last.failed_row_count > 0
  # ImportUpload.last.failed_row_count.should == 0
end

Then('There should be {string} remittance payments created') do |count|
  expect(CapitalRemittancePayment.count).to eq(count.to_i)
end

Then('the capital remittance payments must have the data in the sheet') do
  file = File.open("./public/sample_uploads/#{@import_file}", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  capital_remittance_payments = @fund.capital_remittance_payments.order(id: :asc).to_a
  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row

    # create hash from headers and cells
    user_data = [headers, row].transpose.to_h

    cc = capital_remittance_payments[idx - 1]

    expect(cc.fund.name).to eq(user_data["Fund"])
    expect(cc.capital_remittance.folio_id).to eq(user_data["Folio No"].to_s)
    expect(cc.folio_amount_cents).to eq(user_data["Amount (Folio Currency)"].to_i * 100)

    capital_commitment = cc.capital_remittance.capital_commitment
    expect(capital_commitment.folio_currency).to eq(user_data["Currency"])

    if user_data["Amount (Fund Currency)"].present?
      expect(cc.amount_cents).to eq(user_data["Amount (Fund Currency)"].to_i * 100)
    else
      amount = capital_commitment.foreign_currency? ? (cc.folio_amount_cents * capital_commitment.get_exchange_rate(capital_commitment.folio_currency, cc.fund.currency, cc.payment_date).rate) : cc.amount_cents
      expect(cc.amount_cents).to eq(amount)
    end

    expect(cc.reference_no).to eq(user_data["Reference No"].to_s)
    expect(cc.payment_date).to eq(Date.local_parse(user_data["Payment Date"]))
    expect(cc.import_upload_id).to eq(ImportUpload.last.id)

    # sleep(30)
  end
end

Given('the capital remittance whatsapp notification is sent to the first investor') do
  cr = CapitalRemittance.first
  cc = cr.capital_call
  cc.update_columns(approved: true, manual_generation: false)
  @resjob = cr.send_notification
end

Then('Given I upload {string} file for the remittances of the capital call with errors') do |file|
  @import_file = file
  visit(capital_call_path(@fund.capital_calls.first))
  click_tab("Remittances")
  # sleep((2)
  click_on("Upload / Download")
  click_on("Upload Payments")
  # sleep((2)
  fill_in('import_upload_name', with: "Test Upload")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{@import_file}"), make_visible: true)
  # sleep((2)
  click_on("Save")
  expect(page).to have_content("Import Upload:")
  # sleep((2)
  ImportUploadJob.perform_now(ImportUpload.last.id)
  # sleep(10)
  expect(ImportUpload.last.failed_row_count).not_to eq(0)
end

Then('I should see the remittance payments upload errors') do
  import_upload = ImportUpload.last
  tempfile = import_upload.import_results.download
  file = File.open(tempfile.path, "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row

    puts "row[headers.length] = #{row[headers.length]}"
    expect(row[headers.length].include?("Success")).to eq(true) if idx < 7
    expect(row[headers.length].include?("Fund not found")).to eq(true) if idx == 7
    expect(row[headers.length].include?("Capital Call not found")).to eq(true) if idx == 8
    expect(row[headers.length].include?("Folio No or Virtual Bank Account must be specified")).to eq(true) if idx == 9
    expect(row[headers.length].include?("Commitment not found for folio C999")).to eq(true) if idx == 10
    expect(row[headers.length].include?("Commitment not found for virtual bank account 99998888")).to eq(true) if idx == 11
  end
end

Then('The proper documents must be uploaded for the remittances') do
  expect(ImportUpload.last.failed_row_count).to eq(6)
  doc1 = Document.where(name: "Remittance doc 1").first
  cc = CapitalCall.find_by(fund: @fund, name: "Capital Call 4")
  investor = Investor.find_by(investor_name: "Investor 1", entity: @fund.entity)
  expect(doc1.owner).to eq(CapitalRemittance.where(fund: @fund, folio_id: "6", investor_id: investor.id, capital_call_id: cc.id).first)
  doc2 = Document.where(name: "Remittance doc 2").first
  cc = CapitalCall.find_by(fund: @fund, name: "Capital Call 8")
  investor = Investor.find_by(investor_name: "Investor 2", entity: @fund.entity)
  expect(doc2.owner).to eq(CapitalRemittance.where(fund: @fund, folio_id: "7", investor_id: investor.id, capital_call_id: cc.id).first)
end

Then('I should see the remittance docs upload errors') do
  import_upload = ImportUpload.last
  tempfile = import_upload.import_results.download
  file = File.open(tempfile.path, "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  # The commented out checks are for errors that are no longer generated due to changes in the import which does not check the kyc now.
  data.each_with_index do |row, idx|
    p row[headers.length]
    next if idx.zero? # skip header row

    expect(row[headers.length].include?("Success")).to eq(true) if [1, 2].include?(idx)
    expect(row[headers.length].include?("Call Name must be specified for a Capital Call document")).to eq(true) if idx == 3
    expect(row[headers.length].include?("Capital Call not found for Some capital call")).to eq(true) if idx == 4
    if idx == 5
      # row[headers.length].include?("Capital Remittance not found for SAAS Fund, Capital Call 25, 55 and Investor 6").should == true
    end
    expect(row[headers.length].include?("Fund is blank")).to eq(true) if idx == 6
    if idx == 7
      # row[headers.length].include?("Investing Entity is blank").should == true
    end
    expect(row[headers.length].include?("Folio No is blank")).to eq(true) if idx == 8
    expect(row[headers.length].include?("file1.pdf cannot be uploaded again")).to eq(true) if idx == 9
  end
end

Then('call notice is generated for the remittances') do
  @capital_call = @fund.capital_calls.first
  visit(capital_call_path(@capital_call))
  within "#capital_call_#{@capital_call.id}_actions" do
    click_on("Actions")
  end
  click_on("Generate Documents")
  click_on("Proceed")
  # With :inline job adapter the job runs synchronously and the completion flash
  # ("N documents generated successfully") replaces the async "started" flash
  # before any fixed sleep could catch it.  Accept either message.
  expect(page).to have_content(
    /Documentation generation started|Document generation has started|documents? generated/i,
    wait: 20
  )
end

Then('remittance notice must be generated for each remittance') do
  @capital_call ||= @fund.capital_calls.first
  call_template_name = @capital_call.fund.documents.where(owner_tag: "Call Template").last.name
  @capital_call.capital_remittances.each do |cr|
    expected_name = "#{call_template_name} - #{cr.investor_kyc} - #{cr.folio_id}"
    # The generate-docs job runs inline but ActionCable broadcasts "started" before
    # docs are committed, so the previous step can return while the job is mid-flight.
    # Retry until this remittance's document lands in the DB. The default 15s wait
    # is too tight when many parallel workers are all driving LibreOffice conversions
    # at once; give it the same 20s used elsewhere for this exact race.
    eventually(timeout: 20) { expect(cr.documents.pluck(:name).include?(expected_name)).to eq(true) }
  end
end

Given('I approve the capital call') do
  @user.add_role :approver
  @user.save!
  @capital_call.remittance_documents.update_all(approved: true)
  @capital_call.update_columns(send_call_notice_flag: true, manual_generation: false)

  visit(capital_call_path(@capital_call))
  within "#capital_call_#{@capital_call.id}_actions" do
    click_on("Actions")
  end
  click_on("Approve")
  click_on("Confirm & Save")
  # Wait for the redirect back to the approved call. Without this the next step can open the Actions
  # menu on the old page, which the redirect then replaces — so its links vanish under parallel load.
  expect(page).to have_content("Capital call was successfully approved.")
end

Then('I send the capital call notification') do
  # The Approve confirmation modal (shared #ruleValidationModal, reused for every rule-validation
  # button on the page) and its backdrop may still be closing from the previous step's submit —
  # wait for both to fully clear before opening the next one, otherwise a leftover backdrop or
  # a not-yet-closed modal can intercept clicks on the new one.
  expect(page).to have_no_css("#ruleValidationModal.show")
  expect(page).to have_no_css(".modal-backdrop")

  # The previous step's approve submission can still be re-rendering this actions
  # panel (e.g. a Turbo Stream update after "Confirm & Save"), detaching the "Actions"
  # button between when Capybara finds it and when Playwright clicks it. Same
  # retry-once pattern as "I switch to becoming the advisor for" above.
  attempts = 0
  begin
    within "#capital_call_#{@capital_call.id}_actions" do
      click_on("Actions")
    end
    click_on("Send Notification")
  rescue Playwright::Error => e
    attempts += 1
    raise if attempts > 1 || !e.message.include?("not attached to the DOM")

    retry
  end

  # Wait for the fade-in transition to finish (Bootstrap adds "show" once shown.bs.modal fires)
  # before clicking inside it, otherwise the click can race the animation.
  expect(page).to have_css("#ruleValidationModal.show")
  within "#ruleValidationModal.show" do
    click_on("Confirm & Save")
  end
end

Given('the remittances have proper notification users') do
  @capital_call ||= @fund.capital_calls.first
  @capital_call.capital_remittances.each do |cr|
    next if cr.investor.notification_users(@fund).present?

    investor = cr.investor
    user = FactoryBot.create(:user, entity: investor.investor_entity)
    user.permissions.set(:enable_funds)
    user.save!
    user.entity.permissions.set(:enable_funds)
    user.entity.save!
    AccessRight.create!(entity: @fund.entity, access_to_investor_id: cr.investor_id, metadata: "investor", access_type: "Fund", owner: @fund) if @fund.access_rights.where(access_to_investor_id: cr.investor_id).blank?
    InvestorAccess.create!(email: user.email, investor: investor, approved: true, entity: investor.entity, first_name: user.first_name, last_name: user.last_name, user: @user, email_enabled: true)
    user.reload
  end
  @fund.reload
end

Then('the notification must be sent to the investors where the call notice was generated') do
  @capital_call ||= @fund.capital_calls.first
  puts "Total Notifications - #{Noticed::Notification.count}"
  call_template_name = @capital_call.fund.documents.where(owner_tag: "Call Template").last.name
  @capital_call.capital_remittances.each do |cr|
    next unless cr.documents.pluck(:name).include?("#{call_template_name} - #{cr.investor_kyc} - #{cr.folio_id}")

    cr.investor.notification_users(@fund).each do |nu|
      # The approve action submits via Turbo (requestSubmit), which Capybara's
      # load-state wait doesn't block on, so CapitalCallJob may still be
      # in-flight when this step runs. Retry until the notification email lands.
      # This scenario (multiple KYC-level remittances/notices) has repeatedly shown
      # up as the last one still timing out under parallel load even after the
      # doc-gen and stale-element races earlier in the same flow were fixed, so it
      # gets more headroom than the plain single-remittance case.
      current_email = nil
      eventually(timeout: 30) do
        current_email = nil
        emails_sent_to(nu.email).each do |email|
          current_email = email if email.subject.include?("#{cr.fund.name}: #{cr.capital_call.name}")
        end
        current_email.should_not be_nil
      end
      expect(current_email.body).to include "Please refer to the attached notice for further details or click on the link below"
    end
  end
end

Given('I update the remittances commitments custom fields with the same kyc and earlier remittance date {string}') do |custom_fields|
  @capital_call ||= @fund.capital_calls.first

  # Load all remittances for the call, with their commitments + KYC,
  # ordered so that within each KYC group, the latest remittance is last.
  remittances = @capital_call.capital_remittances
                             .joins(:capital_commitment)
                             .includes(:capital_commitment)
                             .where.not(capital_commitments: { investor_kyc_id: nil })
                             .order(
                               'capital_commitments.investor_kyc_id ASC',
                               'capital_remittances.remittance_date ASC',
                               'capital_remittances.id ASC'
                             )

  # Group by KYC (through the commitment)
  remittances.group_by { |cr| cr.capital_commitment.investor_kyc_id }.each_value do |group|
    # If only one remittance for that KYC, nothing to "earlier" update
    next if group.size <= 1

    # Take all except the latest (last in the sorted group)
    group[0..-2].each do |cr|
      puts "Updating commitment #{cr.capital_commitment.id} for remittance #{cr.id} for KYC #{cr.capital_commitment.investor_kyc_id}"
      # Assuming key_values(model, attrs_string) assigns attributes from attrs
      custom_fields.split(",").each do |cf|
        k, v = cf.split(":").map(&:strip)
        cr.capital_commitment.json_fields[k] = v
      end
      cr.capital_commitment.save!
    end
  end
end

Then('remittance notice must be generated for the latest remittance for each kyc') do
  @capital_call ||= @fund.capital_calls.first

  # Load all remittances for the call, with their commitments + KYC,
  # ordered so that within each KYC group, the latest remittance is last.
  remittances = @capital_call.capital_remittances
                             .joins(:capital_commitment)
                             .includes(:capital_commitment)
                             .where.not(capital_commitments: { investor_kyc_id: nil })
                             .order(
                               'capital_commitments.investor_kyc_id ASC',
                               'capital_remittances.remittance_date ASC',
                               'capital_remittances.id ASC'
                             )

  # Group by KYC (through the commitment)
  call_template_name = @capital_call.fund.documents.where(owner_tag: "Call Template").last.name
  remittances.group_by { |cr| cr.capital_commitment.investor_kyc_id }.each_value do |group|
    # If only one remittance for that KYC, then it should have the notice generated, so we will check that in the loop itself. We only need this "earlier remittance" logic if there are multiple remittances for the same KYC

    if group.size == 1
      cr = group.first
      puts "Only one remittance #{cr.id} for KYC #{cr.capital_commitment.investor_kyc_id}, checking if notice is generated"
      eventually(timeout: 20) { expect(cr.documents.pluck(:name).include?("#{call_template_name} - #{cr.investor_kyc} - #{cr.folio_id}")).to eq(true) }
      next
    end

    # Take all except the latest (last in the sorted group)
    group[0..-2].each do |cr|
      puts "Checking remittance #{cr.id} for KYC #{cr.capital_commitment.investor_kyc_id} is NOT generated"
      expect(cr.documents.pluck(:name).include?("#{call_template_name} - #{cr.investor_kyc} - #{cr.folio_id}")).to eq(false)
    end
    group.last.tap do |cr|
      puts "Checking remittance #{cr.id} for KYC #{cr.capital_commitment.investor_kyc_id} IS generated"
      eventually(timeout: 20) { expect(cr.documents.pluck(:name).include?("#{call_template_name} - #{cr.investor_kyc} - #{cr.folio_id}")).to eq(true) }
    end
  end
end

Then('no capital remittances should be created') do
  @capital_call = CapitalCall.last
  expect(CapitalRemittance.where(capital_call: @capital_call).count).to eq(0)
end

Then('the no remittances should be created') do
  @capital_call = CapitalCall.last
  expect(@capital_call.capital_remittances.count).to eq(0)
end

# ---------------------------------------------------------------------------
# Duplicate call template regression (features/funds/capital_calls/call_notice_duplicate_template.feature)
# ---------------------------------------------------------------------------

