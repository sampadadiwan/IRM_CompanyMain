include CurrencyHelper
include ActionView::Helpers::SanitizeHelper

# Then('{string} has {string} "{string}" access to the fund_ratios') do |arg1,truefalse, accesses|
#   args_temp = arg1.split(";").to_h { |kv| kv.split("=") }
#   @user = if User.exists?(args_temp)
#     User.find_by(args_temp)
#   else
#     FactoryBot.build(:user)
#   end
#   key_values(@user, arg1)
#   @user.save!
#   puts "##### Checking access to fund_ratios for funds with rights #{@fund.access_rights.to_json}"
#   accesses.split(",").each do |access|
#     @fund.fund_ratios.each do |fr|
#       puts "##Checking access #{access} on fund_ratios from #{@fund.name} for #{@user.email} as #{truefalse}"
#       Pundit.policy(@user, fr).send("#{access}?").to_s.should == truefalse
#     end
#   end
# end

# ── Transfer Fund Units: new step definitions ─────────────────────────────────

# Runs a transfer with an arbitrary integer ratio (as stored in the DB, i.e. 0–100 or out-of-range)
# and stores @result for the shared "I should get the error" assertion step.

# Performs a 100 % transfer to drain all units from the from-commitment so the
# next transfer attempt finds nothing to move.

# Verifies that no account entries on either commitment were touched by the transfer.

# Performs a 50 % transfer and excludes the first account entry on the from-commitment
# from pro-rating so we can assert full-copy vs. pro-rated behaviour separately.

# The excluded entry should be copied to the to-commitment at its full original amount,
# and the from-commitment entry should remain unchanged.

# All non-excluded entries should be split by the transfer ratio.

# Verifies that the counter-culture cached totals match the actual sum of fund unit records.

# Transfers through the Transfer Fund Units screen (CapitalCommitmentsController#transfer_fund_units), H3/X3 —
# openspec/changes/remove-capital-commitment-optimistic-lock/design.md#worked-examples
When("I open the transfer page for the fund's first commitment") do
  @fund.reload
  @from_cc = @fund.capital_commitments.first
  @to_cc = @fund.capital_commitments.last
  visit(transfer_fund_units_capital_commitment_path(@from_cc))
  expect(page).to have_button("Transfer")
end

# Unrelated activity on the folio after the screen was loaded: the commitment is changed (touched) by the upload
Given("a document is uploaded to the source commitment after the transfer page loads") do
  commitment = CapitalCommitment.find(@from_cc.id)
  Document.create!(entity: commitment.entity, user: @user, owner: commitment, name: "Transfer deed",
                   folder: commitment.document_folder, file: File.new("public/sample_uploads/rta_demo_fund_11_success.pdf", "r"))
end

When("I submit a transfer of {int} percent to the fund's last commitment") do |percent|
  @fund_unit_count_before = FundUnit.where(fund_id: @fund.id).count
  fill_in("transfer_ratio", with: percent)
  # The visible date box is display-only; the form submits the hidden ISO input (date_field_tag), which JS fills
  find("input[name='transfer_date']", visible: :all).set(Time.zone.today.iso8601)
  fill_in("price", with: 100)
  fill_in("premium", with: 0)
  select(@to_cc.to_s, from: "to_folio_id")
  click_on("Transfer")
end

Then("the transfer screen reports {string}") do |message|
  expect(page).to have_content(message)
  expect(page).to have_no_content("Another transfer is in progress")
end

Then("no fund units were moved") do
  expect(FundUnit.where(fund_id: @fund.id).count).to eq(@fund_unit_count_before)
end

# ── End Transfer Fund Units step definitions ───────────────────────────────────

# Given the distribution is approved

Given('I am at the funds page') do
  visit(funds_url)
end
When('I create a new fund {string}') do |arg1|
  @fund = FactoryBot.build(:fund)
  key_values(@fund, arg1)

  click_on("New Fund")
  fill_in('fund_name', with: @fund.name)
  select(@fund.currency, from: "fund_currency")
  # fill_in('fund_currency', with: @fund.currency)
  fill_in('fund_unit_types', with: @fund.unit_types) if @fund.entity.permissions.enable_units?
  click_on("Next")
  find('trix-editor').click.set(@fund.details)
  click_on("Save")
end
Then('an fund should be created') do
  db_fund = Fund.last
  expect(db_fund.name).to eq(@fund.name)
  strip_tags(db_fund.details)
  @fund.details

  @fund = db_fund
end
Then('I should see the fund details on the details page') do
  find(".show_details_link").click
  expect(page).to have_content(@fund.name)
  @fund.unit_types&.split(",")&.each do |unit_type|
    expect(page).to have_content(unit_type)
  end
  expect(page).to have_content(strip_tags(@fund.details))
end
Then('I should see the fund in all funds page') do
  visit(funds_path)
  expect(page).to have_content(@fund.name)
  # expect(page).to have_content(money_to_currency @fund.collected_amount)
end
Given('there is a feeder fund {string} of the fund') do |name|
  @feeder_fund = FactoryBot.create(:fund, entity_id: @fund.entity_id, name:, currency: @fund.currency, master_fund: @fund)
  puts "\n####Feeder Fund####\n"
  puts @feeder_fund.to_json
end
Given('the investors are added to the fund') do
  @user.entity.investors.each do |inv|
    ar = AccessRight.create(owner: @fund, access_type: "Fund", metadata: "Investor",
                            access_to_investor_id: inv.id, entity: @user.entity)

    puts "\n####Granted Access####\n"
    puts ar.to_json
  end
end
Then('the investors must receive email with subject {string} with the document {string} attached') do |subject, document_name|
  # sleep((2)
  Investor.find_each do |inv|
    next if inv.emails.blank?

    inv.emails.each do |email|
      puts "# checking email #{subject} sent for #{email} for investor #{inv}"
      open_email(email)
      puts "from #{current_email.from}, to #{current_email.to}, subject #{current_email.subject}"
      @custom_notification ||= nil
      if @custom_notification.present?
        expect(current_email.subject).to include @custom_notification.subject
        expect(current_email.body).to include @custom_notification.body
      else
        expect(current_email.subject).to include subject
      end

      @cc_email ||= nil
      if @cc_email
        puts " Checking cc email #{@cc_email} for #{email}"
        expect(current_email.cc).to include @cc_email
      end

      # ✅ Check for attachment
      next if document_name.blank?

      puts "Checking for attachment #{document_name} for #{email}"
      attachment_filenames = current_email.attachments.map(&:filename)
      expect(attachment_filenames.select { |filename| filename.include?(document_name) || filename.downcase.include?(document_name.downcase) }).to be_present, "Expected attachment #{document_name}, but got #{attachment_filenames.inspect}"
    end
  end
end
Given('Given I upload {string} file for {string} of the fund') do |file, tab|
  @import_file = file
  visit(fund_path(@fund))
  click_tab(tab)
  # sleep((0.5)
  # Opens the Upload / Download menu only where the tab has one (upload_helpers.rb)
  click_upload_on_tab

  fill_in('import_upload_name', with: "Test Upload")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{@import_file}"), make_visible: true)
  wait_for_upload(@import_file) # JS direct-upload to /upload; returns as soon as it lands (was sleep 8)
  click_on("Save")
  expect(page).to have_content("Import Upload:", wait: 15)
  ImportUploadJob.perform_now(ImportUpload.last.id)
  expect(ImportUpload.last.failed_row_count).to eq(0)
  expect(ImportUpload.last.status).to eq("Completed")
end
Then('the fund must have the counter caches updated') do
  @fund.reload
  expect(@fund.collected_amount_cents).to eq(CapitalCommitment.sum(:collected_amount_cents))
  expect(@fund.committed_amount_cents).to eq(CapitalCommitment.sum(:committed_amount_cents))
end
Then('the funds are updated with remittance numbers') do
  Fund.find_each do |f|
    f.reload
    expect(f.call_amount_cents).to eq(f.capital_remittances.sum(:call_amount_cents))
    expect(f.collected_amount_cents).to eq(f.capital_remittances.verified.sum(:collected_amount_cents))
  end
end
Then('the user goes to the fund e-signature report') do
  @template_dup = @commitment_template.dup
  @template_dup.assign_attributes(sent_for_esign: true, owner: @fund.capital_commitments.last)
  @template_dup.save!
  ESignature.create!(user: @user, entity: @fund.entity, document: @template_dup, status: "failed")
  visit(fund_path(@fund))
  click_on("Reports")
  # No sleeps: find waits for the menu, and click_on waits for the hovered item to be visible
  find("#basic_reports").hover
  click_on("eSignatures Report")
  # sleep((2)
end
Then('the user should see all esign report for all docs sent for esign') do
  esign = ESignature.last
  doc = esign.document
  expect(page).to have_content(doc.name)
  expect(page).to have_content(doc.owner_tag)
end
When('the fund document details must be setup right') do
  expect(@fund.data_room_folder.name).to eq("Data Room")
  expect(@fund.data_room_folder.owner).to eq(@fund)

  expect(@document.owner).to eq(@fund)
  expect(@document.folder.name).to eq("Data Room")
  expect(@document.folder.full_path).to eq("/Funds/#{@fund.name}/Data Room")
end
When('I click on fund documents tab') do
  # sleep((1)
  find("#documents_tab").click
end
Then('when the exchange rate changes') do
  foreign_currencies = @fund.capital_commitments.joins(:fund).where("folio_currency != funds.currency").pluck(:folio_currency).uniq
  foreign_currencies.each do |fc|
    # Change the exchange rate for the foreign_currencies randomly
    exchange_rate = ExchangeRate.where(from: fc, to: @fund.currency, latest: true).last.dup
    exchange_rate.rate += (rand(10) - rand(10) + 0.1)
    exchange_rate.save
  end
end
Given('the last investor has a user {string}') do |args|
  cr = CapitalRemittance.first
  investor = cr.investor
  user = FactoryBot.create(:user, entity: investor.investor_entity, whatsapp_enabled: true)
  user1 = FactoryBot.create(:user, entity: investor.investor_entity)
  # A dialable number, not "321" — User#phone_must_be_dialable rejects the latter on
  # create. The digits are arbitrary; only that there is a third user matters here.
  FactoryBot.create(:user, entity: investor.investor_entity, phone: "9000000321")

  key_values(user, args)
  user.save!

  [user, user1].each do |u|
    user.add_role :investor_advisor
    AccessRight.create(entity_id: investor.investor_entity_id, owner: @fund, access_to_investor_id: investor.id, metadata: "Investor", user_id: u.id)
    ia = InvestorAccess.create(entity: investor.entity, investor: investor,
                               first_name: u.first_name, last_name: u.last_name,
                               email: u.email, granter: u, approved: true)
    ia.update_columns(approved: true)
  end
end
Then('the imported data must have the form_type updated') do
  @import_upload = ImportUpload.last
  @import_upload.imported_data.find_each do |row|
    form_type = @import_upload.entity.form_types.where(name: row.class.name).first
    next if form_type.blank?

    puts "Checking form_type for #{row.class.name}"
    expect(row.form_type_id).to eq(form_type.id)
    form_type.form_custom_fields.each do |fcf|
      # Ensure that the data json fields are exactly the same as the form custom fields name
      puts "Checking #{fcf.name} in imported data #{row.custom_fields[fcf.name]}"
      row.custom_fields[fcf.name].should_not be_nil
    end
  end
end
Then('I should get the error {string}') do |message|
  if message.present? && message != "nil"
    expect(@result.success?).to eq(false)
    expect(@result[:error]).to eq(message)
  else
    expect(@result.success?).to eq(true)
  end
end
Given('I upload fund documents {string}') do |zip|
  @import_file = zip
  visit(fund_path(@fund))
  click_on("Import")
  # sleep((2)
  click_on("Import Documents")
  # sleep((2)
  fill_in('import_upload_name', with: "Commitments and Distribution Docs Upload")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{@import_file}"), make_visible: true)
  click_on("Save")
  expect(page).to have_content("Import Upload:")
  # sleep((2)
  ImportUploadJob.perform_now(ImportUpload.last.id)
  # sleep((4)
end
# Same as the step above, but for imports where we expect row failures (eg fail fast tests), so no assertion on failed_row_count
Given('Given import file {string} for {string} expecting failures') do |file, type|
  @import_file = file
  owner = @fund || @entity
  @import_upload = ImportUpload.create!(entity: @entity, owner:, import_type: type, name: "Import #{type}", user_id: @user.id, import_file: File.open(File.absolute_path("./public/sample_uploads/#{file}")))
  ImportUploadJob.perform_now(@import_upload.id)
  @import_upload.reload
end
Then('the import upload should be stopped with {string} processed and {string} failed rows') do |processed, failed|
  expect(@import_upload.processed_row_count).to eq(processed.to_i)
  expect(@import_upload.failed_row_count).to eq(failed.to_i)
  # The fail fast status message must be preserved, not overwritten with Completed
  @import_upload.status.should include("stopped")
end
Given('the fund snapshot is created') do
  # Need to ensure that the fund has the entity permission to enable snapshots
  es = @fund.entity
  es.permissions.set(:enable_snapshots)
  es.save
  # Create the fund snapshot
  FundSnapshotJob.perform_now(fund_id: @fund.id)
  puts "Checking fund snapshot for #{@fund.id}"
  expect(Fund.with_snapshots.where(orignal_id: @fund.id).count).to eq(2)
  fs = Fund.with_snapshots.where(orignal_id: @fund.id, snapshot: true).first
  expect(fs).not_to eq(nil)
  expect(fs.snapshot_date).to eq(Time.zone.today)

  @fund.aggregate_portfolio_investments.each do |api|
    expect(AggregatePortfolioInvestment.with_snapshots.where(orignal_id: api.id).count).to eq(2)
    puts "Checking aggregate portfolio investment snapshot for #{api.id}"
    api_s = AggregatePortfolioInvestment.with_snapshots.where(orignal_id: api.id, snapshot: true).first
    api_s.should_not be_nil
    expect(api_s.snapshot_date).to eq(Time.zone.today)

    api.portfolio_investments.each do |pi|
      expect(PortfolioInvestment.with_snapshots.where(orignal_id: pi.id).count).to eq(2)
      puts "Checking portfolio investment snapshot for #{pi.id}"
      pi_s = PortfolioInvestment.with_snapshots.where(orignal_id: pi.id, snapshot: true).first
      pi_s.should_not be_nil
      expect(pi_s.snapshot_date).to eq(Time.zone.today)
    end
  end
end
Given('I log in as the first user') do
  @user = User.first
  steps %(
    And I am signed in as the current user
  )
end
Given('the dashboard widgets must have the data in the sheet') do
  file = File.open("./public/sample_uploads/dashboard_widgets.xlsx", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row

    # create hash from headers and cells
    row_data = [headers, row].transpose.to_h

    widget = DashboardWidget.where(dashboard_name: row_data["Dashboard Name"].strip, widget_name: row_data["Widget Name"].strip, tags: row_data["Tags"].strip).first
    binding.pry if widget.nil?
    puts "Checking import of #{widget.widget_name} in dashboard #{widget.dashboard_name} at position #{widget.position}"

    expect(widget.dashboard_name).to eq(row_data["Dashboard Name"].strip)
    expect(widget.widget_name).to eq(row_data["Widget Name"].strip)
    # widget.position.should == row_data["Position"].to_i
    expect(widget.tags).to eq(row_data["Tags"].strip)
    expect(widget.metadata).to eq(row_data["Metadata"].strip.delete("\t")) if row_data["Metadata"].present?
    expect(widget.size).to eq(row_data["Size"])
    expect(widget.enabled).to eq((row_data["Enabled"].to_s.strip.downcase == "true"))
    expect(widget.display_name).to eq(row_data["Display Name"])
    expect(widget.display_tag).to eq(row_data["Display Tag"])
    expect(widget.name).to eq(row_data["Name"])
    expect(widget.show_menu).to eq((row_data["Show Menu"].to_s.strip.downcase == "true"))
  end
end
Given('I update the fund custom fields {string}') do |custom_fields|
  @fund ||= @capital_call.fund
  custom_fields.split(",").each do |cf|
    k, v = cf.split(":").map(&:strip)
    @fund.json_fields[k] = v
  end
  @fund.save!
end
Given('I go to fund page with debug mode enabled') do
  @fund ||= Fund.last
  visit(fund_url(@fund, debug: true))
end

# ── Fund Commitment Adhoc Notification steps ─────────────────────────────────

def create_investor_kyc_document(investor_kyc, doc_name, file_name)
  Document.create!(
    entity: investor_kyc.entity,
    name: doc_name,
    owner: investor_kyc,
    folder: investor_kyc.document_folder,
    user: @user,
    file: File.new("public/sample_uploads/#{file_name}", "r")
  )
end

# Links the first commitment to a freshly-created InvestorKyc with a distinct full_name/folio_id,
# so DocumentMailer's kyc_full_name/folio_id/committed_amount placeholders (which fall back to
# document.capital_commitment.investor_kyc when a document is owned by the commitment rather
# than the KYC directly) resolve to real, assertable values.
And('the first commitment has an investor kyc with full_name {string} and folio_id {string}') do |full_name, folio_id|
  @capital_commitment = @fund.capital_commitments.order(:id).first
  kyc = InvestorKyc.new(
    investor: @capital_commitment.investor, entity: @fund.entity, verified: true,
    completed_by_investor: true, submission_status: "verified", full_name: full_name
  )
  kyc.save(validate: false)
  @capital_commitment.update!(investor_kyc_id: kyc.id, folio_id: folio_id)
end

# In-app alerts for a blocked send are broadcast from an UNSAVED UserAlert (the message is
# longer than the 255-char user_alerts.message column, so it is never persisted). That makes
# them invisible to a table query, which is how the capital-call paths went live with no
# on-screen alert at all: they simply never passed a user_id, and nothing failed. Capturing the
# broadcast is the only way to assert it.
# UserAlertSpy (features/support/user_alert_spy.rb) records every broadcast; start from an empty list here and
# keep a reference to it, so the alerts sent after this step are the ones asserted.
Given('in-app alerts are captured') do
  UserAlertSpy.sent.clear
  @captured_alerts = UserAlertSpy.sent
end

Then('the triggering user gets a danger in-app alert mentioning {string}') do |text|
  expect(@captured_alerts).not_to be_nil, "Add 'Given in-app alerts are captured' before the send"
  missing = "No in-app alert was broadcast, so a blocked send leaves nothing on screen - the " \
            "operator would only ever learn about it by email."
  expect(@captured_alerts).not_to be_empty, missing

  alert = @captured_alerts.last
  expect(alert[:level]).to eq("danger")
  wrong_user = "Alert went to user #{alert[:user_id].inspect}, not the triggering admin #{@user.id}."
  expect(alert[:user_id]).to eq(@user.id), wrong_user
  expect(alert[:message]).to include(text)
end

# ── End Fund Commitment Adhoc Notification steps ──────────────────────────────
