When('I create a Capital Call with percentage of commitment') do
  visit("/funds/1")
  # sleep(0.5)
  open_tab_pane('capital-calls-tab') # under the fund page's Cash Flows dropdown
  # sleep(0.2)
  click_on("New Call")
  click_on("Classic Form")
  # sleep(0.2)
  fill_in 'capital_call_name', with: 'Demo call'
  # sleep(1)
  fill_in "capital_call[close_percentages][First Close]", with: "10"
  fill_in "capital_call[close_percentages][Second Close]", with: "20"
  fill_in 'capital_call_call_date', with: '2024-09-13'
  fill_in 'capital_call_due_date',  with: '2024-11-13'
  allow(UpdateDocumentFolderPathJob).to receive(:perform_later).and_return(nil)
  click_on('Save')
  expect_capital_call_created("Demo call")
end

When("I create a Capital Call with upload call basis") do
  allow(UpdateDocumentFolderPathJob).to receive(:perform_later).and_return(nil)
  visit("/funds/1")
  # sleep(0.5)
  open_tab_pane('capital-calls-tab') # under the fund page's Cash Flows dropdown
  # sleep(0.2)
  click_on("New Call")
  click_on("Classic Form")
  # sleep(0.2)
  fill_in 'capital_call_name', with: 'Upload capital call'
  # sleep(1)
  select 'Upload', from: 'capital_call[call_basis]'
  fill_in 'Series A_price', with: '1'
  click_on('Save')
  expect_capital_call_created("Upload capital call")
end

When("I create a Capital Call with investable call basis") do
  visit("/funds/1")
  # sleep(0.5)
  open_tab_pane('capital-calls-tab') # under the fund page's Cash Flows dropdown
  # sleep(0.2)
  click_on("New Call")
  click_on("Classic Form")
  # sleep(0.2)
  fill_in 'capital_call_name', with: 'Investable capital call'
  # sleep(1)
  select 'Investable Capital Percentage', from: 'capital_call[call_basis]'
  # Scoped: step 3 also has the Excluded investors multi-select (capital-call-excluded-investors)
  within('#applicable-to-group') { find('span.select2-selection--multiple').click }
  find('ul.select2-results__options', visible: true)
  find('li.select2-results__option', text: 'Second Close').click
  click_on('Save')
  expect_capital_call_created("Investable capital call")
end

Given("it should create a Capital Call with given data") do
  capital_call = CapitalCall.last
  expect(capital_call.name).to(eq("Upload capital call"))
  expect(capital_call.call_basis).to(eq("Upload"))
  expect(capital_call.fund_closes).to_not be_present
end

Given("it should create a Investable Capital Call with given data") do
  capital_call = CapitalCall.last
  expect(capital_call.name).to(eq("Investable capital call"))
  expect(capital_call.call_basis).to(eq("Investable Capital Percentage"))
  expect(capital_call.fund_closes).to(eq(["Second Close"]))
end

Given("it should create Capital Remittances according to the close percentage") do
  expect(CapitalRemittance.pluck(:percentage)).to match_array([BigDecimal("10"), BigDecimal("20")])
end

Given('the remittances has some units already allocated') do
  capital_remittance = CapitalRemittance.last
  fund_unit = capital_remittance.fund_units.build(
    fund_id: capital_remittance.capital_commitment.fund_id,
    capital_commitment_id: capital_remittance.capital_commitment.id,
    investor_id: capital_remittance.capital_commitment.investor_id,
    entity_id: capital_remittance.entity_id,
    unit_type: capital_remittance.capital_commitment.unit_type,
    quantity: 10.0,
    price: 50.0,
    premium: 10.0,
    issue_date: Time.zone.today,
    reason: "Initial Allocation"
  )
  fund_unit.save!

  @pending_amount_for_units_allocation, @reason = capital_remittance.pending_amount_for_units_allocation
  puts "Pending amount for units allocation: #{@pending_amount_for_units_allocation}"
  puts "Reason: #{@reason}"
end

Then('it should generate only the remaining units') do
  capital_remittance = CapitalRemittance.last
  fund_unit = capital_remittance.fund_units.last
  puts "Fund Unit: #{fund_unit.inspect}"
  expect(fund_unit).to be_present
  expect(fund_unit.amount.cents).to eq(@pending_amount_for_units_allocation)
  expect(fund_unit.reason).to include(@reason)

  # Ensure that the new fund unit is created
  capital_remittance.fund_units.count.should == 2
end

And("error email for fund units already allocated should be sent") do
  current_email = open_email(User.first.email)
  expect(current_email).to have_content("Fund Units already allocated")
end

Given('I delete a remittance with no payments') do
  CapitalRemittance.find_each do |cr|
    if cr.capital_remittance_payments.blank?
      @capital_remittance = cr
      break
    end
  end
  visit capital_remittance_path(@capital_remittance)
  click_on "Delete"
  click_on "Proceed"
end

Then('the remittance is successfully deleted') do
  expect(page).to have_content("Capital remittance was successfully destroyed")
end

Given('I delete a remittance having payments with allocated units') do
  CapitalRemittance.find_each do |cr|
    next if cr.capital_remittance_payments.blank?

    cr.capital_remittance_payments.each do |payment|
      next unless payment.units_already_allocated?

      puts "Found a remittance with allocated units: #{cr.id}"
      @capital_remittance = cr
      break
    end
  end
  @user = User.first
  @user.add_role(:company_admin)
  visit capital_remittance_path(@capital_remittance)
  click_on "Delete"
  click_on "Proceed"
end

Then('I get the error {string}') do |string|
  expect(page).to have_content(string)
end

Given('there is a capital call {string}') do |arg|
  @capital_call = FactoryBot.build(:capital_call, fund: @fund, entity: @fund.entity)
  # TODO: Abhay Move this logic to env
  hash = arg.split('=').last
  hash = hash.tr("'", "\"")
  close_percentages = JSON.parse(hash)
  if close_percentages.is_a?(Hash) && close_percentages.key?("First Close")
    @capital_call.close_percentages = close_percentages
  else
    key_values(@capital_call, arg)
  end
  CapitalCallCreate.call(capital_call: @capital_call)
  puts "\n####CapitalCall####\n"
  puts @capital_call.to_json
end

When('I create a new capital call {string}') do |args|
  @capital_call = FactoryBot.build(:capital_call, fund: @fund)
  key_values(@capital_call, args)
  @capital_call.setup_defaults

  puts @capital_call.to_json

  visit(fund_url(@fund))

  click_tab("Calls")
  click_on "New Call"
  click_on "Classic Form"

  fill_in('capital_call_name', with: @capital_call.name)

  fill_in('capital_call_due_date', with: @capital_call.due_date)
  # Field only renders when the fund has commitments with a matching fund_close
  fill_in "capital_call[close_percentages][First Close]", with: "50" if page.has_field?("capital_call[close_percentages][First Close]", wait: 0)
  select(@capital_call.call_basis, from: 'capital_call_call_basis')

  if @capital_call.call_basis == "Percentage of Commitment"
    fill_in "capital_call[close_percentages][First Close]", with: @capital_call.percentage_called if page.has_field?("capital_call[close_percentages][First Close]", wait: 0)
  elsif @capital_call.call_basis != "Upload"
    find('#select2-capital_call_fund_closes-container', visible: false)
    select2_trigger = find('.select2-selection--multiple', match: :first)
    select2_trigger.click
    first_option = find(".select2-results__option", match: :first, visible: true)
    first_option.click
    fill_in('capital_call_amount_to_be_called', with: @capital_call.amount_to_be_called)
  end

  if @fund.entity.permissions.enable_units?
    @fund.unit_types.split(",").each do |unit_type|
      unit_type = unit_type.strip
      fill_in("#{unit_type}_price", with: @capital_call.unit_prices[unit_type]["price"])
      fill_in("#{unit_type}_premium", with: @capital_call.unit_prices[unit_type]["premium"])
    end
  end

  if @capital_call.call_basis == "Amount allocated on Investable Capital"
    @capital_call.fee_account_entry_names.each_with_index do |fee_name, _idx|
      click_on "Add Fees"
      # sleep((1)
      within all(".nested-fields").last do
        select(fee_name, from: "fee_name")
        fill_in("fee_start_date", with: Time.zone.today - 10.years)
        fill_in("fee_end_date", with: Time.zone.today)
        select(CapitalCall::FEE_TYPES[0], from: "call_fee_types")
      end
    end
  end
  allow(UpdateDocumentFolderPathJob).to receive(:perform_later).and_return(nil)
  click_on "Save"
  # sleep(2)
  expect_capital_call_created(@capital_call.name)
end

When('I create a new capital call {string} with fees') do |args|
  @capital_call = FactoryBot.build(:capital_call, fund: @fund)
  key_values(@capital_call, args)
  @capital_call.setup_defaults

  puts @capital_call.to_json

  visit(fund_url(@fund))

  click_tab("Calls")
  click_on "New Call"
  click_on "Classic Form"

  fill_in('capital_call_name', with: @capital_call.name)

  fill_in('capital_call_due_date', with: @capital_call.due_date)
  # Field only renders when the fund has commitments with a matching fund_close
  fill_in "capital_call[close_percentages][First Close]", with: "50" if page.has_field?("capital_call[close_percentages][First Close]", wait: 0)
  select(@capital_call.call_basis, from: 'capital_call_call_basis')

  if @capital_call.call_basis == "Percentage of Commitment"
    fill_in "capital_call[close_percentages][First Close]", with: @capital_call.percentage_called if page.has_field?("capital_call[close_percentages][First Close]", wait: 0)
  elsif @capital_call.call_basis != "Upload"
    find('#select2-capital_call_fund_closes-container', visible: false)
    select2_trigger = find('.select2-selection--multiple', match: :first)
    select2_trigger.click
    first_option = find(".select2-results__option", match: :first, visible: true)
    first_option.click
    fill_in('capital_call_amount_to_be_called', with: @capital_call.amount_to_be_called)
  end

  if @fund.entity.permissions.enable_units?
    @fund.unit_types.split(",").each do |unit_type|
      unit_type = unit_type.strip
      fill_in("#{unit_type}_price", with: @capital_call.unit_prices[unit_type]["price"])
      fill_in("#{unit_type}_premium", with: @capital_call.unit_prices[unit_type]["premium"])
    end
  end

  if (@capital_call.fee_account_entry_names - ["Other"]).present?
    (@capital_call.fee_account_entry_names - ["Other"]).each do |fee_name|
      click_on "Add Fees"
      # sleep((1)
      within all(".nested-fields").last do
        select(fee_name, from: "fee_name")
        fill_in("fee_start_date", with: Time.zone.today - 10.years)
        fill_in("fee_end_date", with: Time.zone.today)
        select(CapitalCall::FEE_TYPES[0], from: "call_fee_types")
      end
    end
  end
  allow(UpdateDocumentFolderPathJob).to receive(:perform_later).and_return(nil)
  click_on "Save"
  # sleep(2)
  expect_capital_call_created(@capital_call.name)
end

Then('The remittances should have the proper fees and call amount') do
  @capital_call.reload
  @remittance_fees = {}
  @remittance_call_amounts = {}
  if @capital_call.call_fees.present?
    @capital_call.capital_remittances.each_with_index do |remittance, _idx|
      fees_cents = 0
      @capital_call.call_fees.each do |fee|
        fee_cents = remittance.capital_commitment.account_entries.where("account_entries.reporting_date >=? and account_entries.reporting_date <=? and account_entries.name = ? and cumulative = ?", fee.start_date, fee.end_date, fee.name, false).sum(:amount_cents)
        puts "### Remittance #{remittance.id} - Fee #{fee.name}: #{fee_cents}"
        fees_cents += fee_cents
      end

      puts "### Expected fees_cents for remittance #{remittance.id} - commitment #{remittance.capital_commitment}: #{fees_cents}"
      puts "---------------------------------------------------------------------------------------------------"
      remittance.capital_fee_cents.should
      @remittance_fees[remittance.id] = fees_cents

      @remittance_call_amounts[remittance.id] = remittance.call_amount_cents
      expect(remittance.call_amount_cents).to eq(remittance.computed_amount_cents + remittance.capital_fee_cents + remittance.other_fee_cents)
    end
  end
end

When('I recompute the capital call fees') do
  visit(capital_call_url(@capital_call))
  within "#capital_call_#{@capital_call.id}_actions" do
    click_on("Actions")
  end
  click_on("Recompute Call")
  mark_page_before_submit
  click_on("Proceed")
  # Was sleep(2). recompute_fees runs its job (inline in tests) and redirects back to the call - wait
  # for that redirect to replace the page (capped at the old 2 s, never fails)
  wait_up_to(2) { page_replaced? }
end

Then('The remittances should have the updated proper fees and call amount') do
  @capital_call.reload
  if @capital_call.call_fees.present?
    @capital_call.capital_remittances.reload.each_with_index do |remittance, _idx|
      fees_cents = 0
      @capital_call.call_fees.each do |fee|
        fee_cents = remittance.capital_commitment.account_entries.where("account_entries.reporting_date >=? and account_entries.reporting_date <=? and account_entries.name = ? and cumulative = ?", fee.start_date, fee.end_date, fee.name, false).sum(:amount_cents)
        puts "### Remittance #{remittance.id} - NEW Fee #{fee.name}: #{fee_cents}"
        fees_cents += fee_cents
      end
      puts "### Expected NEW fees_cents for remittance #{remittance.id} - commitment #{remittance.capital_commitment}: #{fees_cents}"
      remittance.capital_fee_cents.should
      @remittance_fees[remittance.id].should_not
      puts "### CHANGE in fees for remittance #{remittance.id} - commitment #{remittance.capital_commitment}: #{@remittance_fees[remittance.id]} - #{fees_cents} = #{@remittance_fees[remittance.id] - fees_cents}"

      puts "###Call Amount - Before: #{@remittance_call_amounts[remittance.id]} | After: #{remittance.call_amount_cents}"
      expect(@remittance_call_amounts[remittance.id]).not_to eq(remittance.call_amount_cents)
      puts "### CHANGE in call amount for remittance #{remittance.id} - commitment #{remittance.capital_commitment}: #{@remittance_call_amounts[remittance.id]} - #{remittance.call_amount_cents} = #{@remittance_call_amounts[remittance.id] - remittance.call_amount_cents}"
      expect(remittance.call_amount_cents).to eq(remittance.computed_amount_cents + remittance.capital_fee_cents + remittance.other_fee_cents)
      puts "---------------------------------------------------------------------------------------------------"
    end
  end
end

When("I change the capital call's call date to {string}") do |new_date|
  visit(edit_capital_call_path(@capital_call))
  click_on("Classic Form")
  fill_in('capital_call_call_date', with: new_date)
  click_on('Save')
end

Then('I should see the call date change warning naming all the remittances') do
  expect(page).to have_css('#callDateChangeModal.show')
  expect(page).to have_content("#{@capital_call.capital_remittances.count} remittance")
end

When('I confirm the call date change') do
  within('#callDateChangeModal') do
    click_on('Change Call Date')
  end
  expect(page).to have_content('Capital call was successfully updated')
end

Then("every capital remittance's remittance date should be {string}") do |new_date|
  @capital_call.reload
  @capital_call.capital_remittances.each do |cr|
    cr.reload
    expect(cr.remittance_date).to eq(Date.parse(new_date))
  end
end

Then('I should see the capital call details') do
  find(".show_details_link").click
  @capital_call = CapitalCall.last
  expect(page).to have_content(@capital_call.name)
  expect(page).to have_content(@capital_call.close_percentages["First Close"].to_i) if @capital_call.call_basis == "Percentage of Commitment"
  expect(page).to have_content(money_to_currency(@capital_call.amount_to_be_called)) if @capital_call.amount_to_be_called_cents.positive?

  expect(page).to have_content(I18n.l(@capital_call.due_date))
end

Then('the remittances must be marked with notification sent') do
  @capital_call.capital_remittances.each do |remittance|
    remittance.notification_sent.should == true
  end
end

When('I mark the remittances as paid') do
  @capital_call.capital_remittances.each do |remittance|
    visit(capital_remittance_url(remittance))
    click_on "New Payment"
    fill_in('capital_remittance_payment_folio_amount', with: remittance.due_amount)
    click_on "Save"
    # sleep(2)
    expect(page).to have_content("Capital remittance payment was successfully")
  end
end

Then('I should see the remittance payments with investing entity names') do
  # The remittance's own show page lists its payments via the same
  # capital_remittance_payments/index row partial as the dedicated index page.
  @capital_call.capital_remittances.each do |remittance|
    visit(capital_remittance_url(remittance))
    remittance.capital_remittance_payments.each do |payment|
      within("#capital_remittance_payment_#{payment.id}") do
        expect(page).to have_content(payment.investor_kyc&.full_name || payment.investor.investor_name)
      end
    end
  end
end

When('I mark the remittances as verified') do
  @capital_call.capital_remittances.each do |remittance|
    visit(capital_call_url(@capital_call))
    # sleep((1)
    click_tab("Remittances")
    # sleep((1)
    within("#capital_remittance_#{remittance.id}") do
      click_on "Actions"
      click_on "Verify"
      # sleep((1)
    end
    click_on "Proceed"
    # sleep((1)
  end
end

Then('the capital call collected amount should be {string}') do |arg|
  # sleep((1)
  @capital_call.reload
  @capital_call.collected_amount.should
  Money.new(arg.to_i * 100, @capital_call.fund.currency)
  @capital_call.fund.collected_amount.should == Money.new(arg.to_i * 100, @capital_call.fund.currency)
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
    capital_call.capital_fee_cents.should
    capital_call.capital_remittances.sum(:capital_fee_cents)
    capital_call.other_fee_cents.should
    capital_call.capital_remittances.sum(:other_fee_cents)
    capital_call.collected_amount_cents.should
    capital_call.capital_remittances.verified.sum(:collected_amount_cents)
    capital_call.call_amount_cents.should
    capital_call.capital_remittances.sum(:call_amount_cents)

    # Fund rollups
    fund = capital_call.fund
    puts "Checking rollups for fund #{fund.name}"
    fund.capital_fee_cents.should
    fund.capital_remittances.sum(:capital_fee_cents)
    fund.other_fee_cents.should
    fund.capital_remittances.sum(:other_fee_cents)
    fund.call_amount_cents.should
    fund.capital_remittances.sum(:call_amount_cents)
    fund.collected_amount_cents.should
    fund.capital_remittances.verified.sum(:collected_amount_cents)

    fund.capital_commitments.each do |cc|
      # Commitment rollups
      puts "Checking rollups for commitment #{cc}"
      cc.collected_amount_cents.should == cc.capital_remittances.verified.sum(:collected_amount_cents)
      cc.folio_collected_amount_cents.should == cc.capital_remittances.verified.sum(:folio_collected_amount_cents)
      cc.call_amount_cents.should == cc.capital_remittances.sum(:call_amount_cents)
      cc.folio_call_amount_cents.should == cc.capital_remittances.sum(:folio_call_amount_cents)

      # KYC rollups — aggregate through investor_kyc_id FK chain, matching counter_culture setup
      next unless cc.investor_kyc

      puts "Checking rollups for KYC #{cc.investor_kyc}"
      kyc_remittances = CapitalRemittance.joins(:capital_commitment).where(capital_commitments: { investor_kyc_id: cc.investor_kyc.id })
      cc.investor_kyc.reload
      cc.investor_kyc.call_amount_cents.should == kyc_remittances.sum(:call_amount_cents)
      cc.investor_kyc.collected_amount_cents.should == kyc_remittances.verified.sum(:collected_amount_cents)
      cc.investor_kyc.other_fee_cents.should == kyc_remittances.sum(:other_fee_cents)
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

Given('the remittance have a document {string} from {string} attached') do |name, path|
  CapitalRemittance.find_each do |remittance|
    Document.create(entity_id: remittance.entity_id, owner: remittance, name: name, file: File.open(path, "rb"), user_id: @user.id)
  end
end

Then('when the capital call is approved') do
  @capital_call.approved = true
  @capital_call.approved_by_user = @user
  result = CapitalCallApprove.wtf?(capital_call: @capital_call)
  puts result
  result.success?.should
  # sleep((1)
  @capital_call.reload
end

# Inflates the reported size of an existing remittance document rather than uploading a real
# large file. attach_all_files reads size from Shrine metadata, so this is what the preflight
# sees; the bytes on disk are irrelevant and a multi-MB fixture has no place in the repo.
Given('one remittance has an oversized document {string} of {int} MB') do |doc_name, megabytes|
  doc = Document.where(owner_type: "CapitalRemittance", name: doc_name).first
  doc ||= Document.where(owner_type: "CapitalRemittance").first
  raise "no CapitalRemittance document to inflate" if doc.nil?

  data = JSON.parse(doc.file_data)
  data["metadata"]["size"] = megabytes * 1024 * 1024
  doc.update_column(:file_data, data.to_json)
  @oversized_remittance_id = doc.owner_id
end

# The remittance carrying the oversized document has ALREADY been notified, so this run would
# never email it. It must therefore not block the remittances that have not been notified -
# otherwise one stale document silences every first-time notice on the call.
Given('the remittance with the oversized document is already notified') do
  raise "no oversized remittance recorded" if @oversized_remittance_id.nil?

  CapitalRemittance.where(id: @oversized_remittance_id).update_all(notification_sent: true)
end

Then('the remittances that were not yet notified still receive their notices') do
  pending_ids = CapitalRemittance.where(notification_sent: false).pluck(:id)
  expect(ActionMailer::Base.deliveries).not_to be_empty,
                                               "expected notices for the #{pending_ids.size} un-notified remittance(s), got none"
end

Then('the capital call notifications are sent') do
  # @user, exactly as CapitalCallsController#notify passes current_user.id - without it a
  # size-blocked run reports by email only and nothing appears on screen.
  @capital_call.send_notification(@user.id)
  @capital_call.reload
end

Given('the notification deliveries are cleared') do
  ActionMailer::Base.deliveries.clear
end

Then('no capital call notification emails should have been sent') do
  ActionMailer::Base.deliveries.should be_empty
end

# A BLOCKED send does not leave deliveries empty — the operator's "not sent" report is itself
# an email. Asserting emptiness would fail for the right reason while reading like the wrong
# one, so this separates the two: no investor may receive a notice, and the operator MUST
# receive the report. "Nothing was sent at all" would also pass if the preflight silently did
# nothing, which is the failure mode this whole feature exists to prevent.
Then('no {word} notice reaches an investor, only the blocked-send report') do |_kind|
  reports, notices = ActionMailer::Base.deliveries.partition { |m| m.subject.to_s.include?("not sent") }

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

Then('some capital call notification emails should have been sent') do
  ActionMailer::Base.deliveries.should_not be_empty
end

Then('the capital call reminder should be blocked because the call is not approved') do
  @capital_call.approved.should be_falsey
  ActionMailer::Base.deliveries.clear
  @capital_call.reminder_capital_call
  ActionMailer::Base.deliveries.should be_empty
end

Then('the capital call payment notification should be blocked because the call is not approved') do
  @capital_call.approved.should be_falsey
  cr = @capital_call.capital_remittances.first
  cr.update_columns(verified: true)
  crp = FactoryBot.create(:capital_remittance_payment, fund: cr.fund, entity: cr.entity, capital_remittance: cr)
  ActionMailer::Base.deliveries.clear
  crp.notify_capital_remittance_payment
  ActionMailer::Base.deliveries.should be_empty
end

Given('I visit the first capital remittance for the call') do
  @capital_remittance = @capital_call.capital_remittances.first
  visit(capital_remittance_path(@capital_remittance))
end

Then('I should see {string} as the notification action') do |label|
  click_on("Actions")
  expect(page).to have_button(label)
end

Given('I manually set Notification Sent to Yes on the remittance') do
  visit(edit_capital_remittance_path(@capital_remittance))
  check("Notification Sent")
  click_on("Save")
  @capital_remittance.reload
end

# CapitalRemittance#notification_blocked_reasons grey-out — the dropdown item renders as a
# disabled, tooltipped span (not a button) whenever any blocking reason applies.
Then('I should see the notification action disabled with reason {string}') do |reason_substring|
  click_on("Actions")
  item = find(".dropdown-item.disabled", text: /Send Call Notification|Send Call Reminder/)
  expect(item["data-bs-title"]).to include(reason_substring)
end

Given("the remittance's generated call notice is marked as pending approval again") do
  remittance = @capital_call.capital_remittances.first
  Document.where(owner_type: "CapitalRemittance", owner_id: remittance.id, owner_tag: "Generated").update_all(approved: false)
end

# The reminder button on the remittances tab. Runs INSIDE the request (no job), so it returns
# the BlockedSend rather than reporting through a broadcast only - CapitalCallsController#reminder
# turns that into a flash. Its preflight is wired separately from CapitalCallJob#notify's (see
# the comment on #blocked_by_attachment_size?), so notify passing proves nothing about this.
When('the capital call reminders are sent') do
  @blocked_reminder = @capital_call.reminder_capital_call(@user.id)
  @capital_call.reload
end

Then('the reminder run is blocked, naming the oversized document') do
  silent = "reminder_capital_call returned nothing, so the controller cannot tell the operator " \
           'anything and would report "Reminder sent" for a run that sent nothing.'
  expect(@blocked_reminder).to be_present, silent

  message = @blocked_reminder.to_s
  expect(message).to include("over the 7 MB limit for a single attachment")
  expect(message).to include("NO emails were sent - the entire send was stopped")

  # The flash form has to stay small: the session is a cookie store with a 4 KB budget for
  # everything, and the full message can name ten recipients. It must still name the investor.
  expect(@blocked_reminder.headline.length).to be < 600
  expect(@blocked_reminder.headline).to include("Nothing was sent to anyone")

  reminders = ActionMailer::Base.deliveries.reject { |m| m.subject.to_s.include?("not sent") }
  expect(reminders).to be_empty, "A reminder was emailed despite the oversized attachment: #{reminders.map(&:subject)}"
end

Then('the reminder run goes ahead') do
  expect(@blocked_reminder).to be_nil, "The reminder run was blocked: #{@blocked_reminder}"
end

# skip_doc_gen? reads a json_fields key, so it cannot be scoped into the relation - it is the
# one filter the preflight applies in Ruby, via skip_if. Setting it on the remittance holding
# the oversized document is what proves the skip is applied BEFORE the size check rather than
# after it.
Given('the commitment with the oversized document has skip_doc_gen enabled') do
  doc = Document.where(owner_type: "CapitalRemittance").order(:id).find { |d| d.file&.size.to_i > 7.megabytes }
  raise "no oversized CapitalRemittance document found" if doc.nil?

  CapitalRemittance.find(doc.owner_id).capital_commitment.update!(json_fields: { "skip_doc_gen" => "yes" })
end

Given('the first commitment has skip_doc_gen enabled') do
  @capital_call.capital_remittances.first.capital_commitment.update!(json_fields: { "skip_doc_gen" => "yes" })
end

# CapitalCallJob#notify silently skips remittances whose commitment has skip_doc_gen? true;
# the Send Notification confirm message calls this out instead of leaving it unexplained.
Then('I should see the skip doc gen warning when sending the call notification') do
  visit(capital_call_path(@capital_call))
  within "#capital_call_#{@capital_call.id}_actions" do
    click_on("Actions")
  end
  click_on("Send Notification")

  within "#ruleValidationModal.show" do
    expect(page).to have_content("will NOT be notified because its commitment has 'Skip Doc Gen' set to Yes")
  end
end

# rule_validation_controller.js suppresses confirmSection entirely once blockers fire, so the
# Approve modal shouldn't show "This will approve..." copy alongside a blocked state.
Then('I should see the approve blocker without the approval confirmation text') do
  visit(capital_call_path(@capital_call))
  within "#capital_call_#{@capital_call.id}_actions" do
    click_on("Actions")
  end
  click_on("Approve")

  within "#ruleValidationModal.show" do
    expect(page).to have_content("Cannot Approve")
    expect(page).to have_content("pending approval")
    expect(page).not_to have_content("No notification is sent to investors yet")
    expect(page).not_to have_button("Confirm & Save")
  end
end

Given('I open the unapprove confirmation for the capital call') do
  visit(capital_call_path(@capital_call))
  within "#capital_call_#{@capital_call.id}_actions" do
    click_on("Actions")
  end
  click_on("Unapprove")
end

Then('the unapprove confirmation popup should contain {string}') do |text|
  expect(page).to have_css('#confirmModal', visible: true)
  within('#confirmModal') do
    expect(page).to have_content(text)
  end
end

Given('I confirm the unapprove action') do
  click_on "Proceed"
  @capital_call.reload
end

Then('the capital call should no longer be approved') do
  @capital_call.reload
  expect(@capital_call.approved).to be_falsey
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
  ImportUpload.last.failed_row_count.should
  ImportUpload.last.status.should == "Completed"
end

Then('Given I upload {string} file for {string} of the fund with errors') do |file, tab|
  @import_file = file
  visit(fund_path(@fund))
  click_tab(tab)
  # Opens the Upload / Download menu only where the tab has one (upload_helpers.rb)
  click_upload_on_tab
  fill_in('import_upload_name', with: "Test Upload")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{@import_file}"), make_visible: true)
  wait_for_upload("./public/sample_uploads/#{@import_file}") # JS direct-upload to /upload; returns once it lands (was sleep 2)
  click_on("Save")
  expect(page).to have_content("Import Upload:")
  ImportUploadJob.perform_now(ImportUpload.last.id)
  expect(ImportUpload.last.failed_row_count).to be_positive
end

# Checks that the most recent import result file contains the given error message for at least one row
Then('the capital call should fail with error {string}') do |error_msg|
  import_upload = ImportUpload.last
  tempfile = import_upload.import_results.download
  data = Roo::Spreadsheet.open(tempfile.path)
  headers = ImportServiceBase.new.get_headers(data.row(1))
  error_col = headers.length # result column appended after all data columns
  error_found = false
  data.each_with_index do |row, idx|
    next if idx.zero?

    error_found = true if row[error_col]&.include?(error_msg)
  end
  expect(error_found).to be(true), "Expected error '#{error_msg}' not found in import results"
end

Then('There should be {string} capital calls created') do |count|
  @fund.capital_calls.count.should == count.to_i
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
    cc.name.should
    user_data["Name"].strip
    cc.fund.name.should
    user_data["Fund"]
    cc.close_percentages["First Close"]
    user_data["Percentage Called"].to_d
    cc.due_date.should
    Date.local_parse(user_data["Due Date"])
    user_data["Unit Price/Premium"].split(",").each do |unit_price|
      puts "Checking unit price #{unit_price}"
      unit_type, price, premium = unit_price.split(":")
      cc.unit_prices[unit_type.strip]["price"].should == price
      cc.unit_prices[unit_type.strip]["premium"].should == premium
    end
    cc.import_upload_id.should == ImportUpload.last.id
  end
end

Then('the remittances are generated for the capital calls') do
  Fund.find_each do |fund|
    fund.capital_calls.each do |cc|
      commitments = fund.capital_commitments
      puts "Checking remittances for #{cc.name} #{commitments.count} #{cc.capital_remittances.count}"
      cc.capital_remittances.count.should == commitments.count
      cc.capital_remittances.sum(:call_amount_cents).should == cc.call_amount_cents
      cc.capital_remittances.verified.sum(:collected_amount_cents).should == cc.collected_amount_cents
      # Ensure status are set correctly post the import
      cc.capital_remittances.each do |cr|
        cr.status.should == cr.set_status if cr.verified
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

Given('the fund has capital call template') do
  # Idempotent: some scenarios invoke this step twice. Document now rejects a second live
  # template with the same owner/tag/name (that duplicate is exactly what made call-notice
  # generation render, delete and re-render every notice), so reuse the existing one.
  @call_template = @fund.documents.templates.find_by(name: "Call Doc", owner_tag: "Call Template") ||
                   Document.create!(name: "Call Doc", owner_tag: "Call Template",
                                    owner: @fund, entity_id: @fund.entity_id, user: @user,
                                    file: File.new("public/sample_uploads/Drawdown notice format.docx", "r"))
end

Then('when the capital call docs are generated') do
  CapitalCall.find_each do |cc|
    visit(capital_call_path(cc))
    # Both inside the Actions menu: the journey panel has its own "Generate Documents" button too
    within "#capital_call_#{cc.id}_actions" do
      click_on("Actions")
      click_on("Generate Documents")
    end
    # Docs touched from here on are this run's (a regenerate updates the existing notice)
    started_at = Time.current
    click_on("Proceed")
    # Wait until every remittance has a template-generated doc from this run, instead of the old
    # fixed sleep(2) per remittance (16 s for 8 remittances even when generation took 1 s). The
    # cap stays at that old total and running out is NOT a failure - exactly like the sleep, so a
    # scenario where some remittance legitimately gets no notice is no slower and no stricter.
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + (2 * cc.capital_remittances.count)
    until Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      generated = Document.where(owner: cc.capital_remittances).where.not(from_template_id: nil)
                          .where(updated_at: started_at..).distinct.count(:owner_id)
      break if generated >= cc.capital_remittances.count

      sleep 0.25 # poll interval of this wait loop - kept
    end
  end
end

Given('the generated call notices are approved') do
  # approve all generated docs so check_unapproved_docs in CapitalCallApprove does not block
  Document.generated.update_all(approved: true)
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
  CapitalRemittancePayment.count.should == count.to_i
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

    cc.fund.name.should
    user_data["Fund"]
    cc.capital_remittance.folio_id.should
    user_data["Folio No"].to_s
    cc.folio_amount_cents.should
    user_data["Amount (Folio Currency)"].to_i

    capital_commitment = cc.capital_remittance.capital_commitment
    capital_commitment.folio_currency.should
    user_data["Currency"]

    if user_data["Amount (Fund Currency)"].present?
      cc.amount_cents.should == user_data["Amount (Fund Currency)"].to_i * 100
    else
      amount = capital_commitment.foreign_currency? ? (cc.folio_amount_cents * capital_commitment.get_exchange_rate(capital_commitment.folio_currency, cc.fund.currency, cc.payment_date).rate) : cc.amount_cents
      cc.amount_cents.should == amount
    end

    cc.reference_no.should
    user_data["Reference No"].to_s
    cc.payment_date.should
    Date.local_parse(user_data["Payment Date"])
    cc.import_upload_id.should == ImportUpload.last.id

    # sleep(30)
  end
end

Given('the capital remittance whatsapp notification is sent to the first investor') do
  cr = CapitalRemittance.first
  cc = cr.capital_call
  cc.update_columns(approved: true, manual_generation: false)
  @resjob = cr.send_notification
end

Given('there is a custom notification for the capital call with subject {string} with email_method {string}') do |subject, email_method|
  @custom_notification = CustomNotification.create!(entity: @capital_call.entity, subject:, body: Faker::Lorem.paragraphs.join(". "), whatsapp: Faker::Lorem.sentences.join(". "), owner: @capital_call, email_method:)
end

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
  ImportUpload.last.failed_row_count.should_not == 0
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
    row[headers.length].include?("Success").should == true if idx < 7
    row[headers.length].include?("Fund not found").should == true if idx == 7
    row[headers.length].include?("Capital Call not found").should == true if idx == 8
    row[headers.length].include?("Folio No or Virtual Bank Account must be specified").should == true if idx == 9
    row[headers.length].include?("Commitment not found for folio C999").should == true if idx == 10
    row[headers.length].include?("Commitment not found for virtual bank account 99998888").should == true if idx == 11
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

    row[headers.length].include?("Success").should == true if [1, 2].include?(idx)
    row[headers.length].include?("Call Name must be specified for a Capital Call document").should == true if idx == 3
    row[headers.length].include?("Capital Call not found for Some capital call").should == true if idx == 4
    if idx == 5
      # row[headers.length].include?("Capital Remittance not found for SAAS Fund, Capital Call 25, 55 and Investor 6").should == true
    end
    row[headers.length].include?("Fund is blank").should == true if idx == 6
    if idx == 7
      # row[headers.length].include?("Investing Entity is blank").should == true
    end
    row[headers.length].include?("Folio No is blank").should == true if idx == 8
    row[headers.length].include?("file1.pdf cannot be uploaded again").should == true if idx == 9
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
    eventually(timeout: 20) { cr.documents.pluck(:name).include?(expected_name).should == true }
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

Then('I should see the sandbox warning when sending the call notification') do
  expect(page).to have_no_css("#ruleValidationModal.show")
  expect(page).to have_no_css(".modal-backdrop")

  within "#capital_call_#{@capital_call.id}_actions" do
    click_on("Actions")
  end
  click_on("Send Notification")

  within "#ruleValidationModal.show" do
    expect(page).to have_content("Sandbox is enabled")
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
      eventually(timeout: 20) { cr.documents.pluck(:name).include?("#{call_template_name} - #{cr.investor_kyc} - #{cr.folio_id}").should == true }
      next
    end

    # Take all except the latest (last in the sorted group)
    group[0..-2].each do |cr|
      puts "Checking remittance #{cr.id} for KYC #{cr.capital_commitment.investor_kyc_id} is NOT generated"
      cr.documents.pluck(:name).include?("#{call_template_name} - #{cr.investor_kyc} - #{cr.folio_id}").should == false
    end
    group.last.tap do |cr|
      puts "Checking remittance #{cr.id} for KYC #{cr.capital_commitment.investor_kyc_id} IS generated"
      eventually(timeout: 20) { cr.documents.pluck(:name).include?("#{call_template_name} - #{cr.investor_kyc} - #{cr.folio_id}").should == true }
    end
  end
end

Then('no capital remittances should be created') do
  @capital_call = CapitalCall.last
  CapitalRemittance.where(capital_call: @capital_call).count.should == 0
end

Then('the generated call notices have as_of set to the remittance date') do
  CapitalRemittance.find_each do |cr|
    doc = cr.documents.where(from_template_id: @call_template.id).last
    puts "Checking call notice as_of for remittance #{cr.id}: doc.as_of=#{doc&.as_of}, remittance_date=#{cr.remittance_date}"
    expect(doc).to be_present, "Expected a generated document for remittance #{cr.id}"
    expect(doc.as_of).to eq(cr.remittance_date)
  end
end

Then('the no remittances should be created') do
  @capital_call = CapitalCall.last
  @capital_call.capital_remittances.count.should == 0
end

Then('the corresponding remittances should be created') do
  @capital_call = CapitalCall.last
  @capital_call.capital_remittances.count.should == @fund.capital_commitments.count if @capital_call.call_basis != "Upload"

  @capital_call.capital_remittances.each_with_index do |remittance, idx|
    ap remittance
    cc = remittance.capital_commitment
    case @capital_call.call_basis
    when "Amount allocated on Investable Capital"
      ((@capital_call.amount_to_be_called * remittance.percentage / 100.0) + remittance.capital_fee - remittance.collected_amount).should == remittance.due_amount
    when "Percentage of Commitment"
      ((cc.committed_amount * @capital_call.close_percentages["First Close"].to_f / 100.0) + remittance.capital_fee - remittance.collected_amount).should == remittance.due_amount
    when "Upload"
      file = File.open("./public/sample_uploads/capital_remittances.xlsx", "r")
      data = Roo::Spreadsheet.open(file.path) # open spreadsheet
      headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row
      row = data.row(idx + 2)
      # create hash from headers and cells
      user_data = [headers, row].transpose.to_h

      puts "Checking import of #{user_data}"
      # The investor is now derived from the folio's commitment, so check the folio instead of the Stakeholder column
      remittance.folio_id.should
      user_data["Folio No"].to_s
      remittance.fund.name.should
      user_data["Fund"]
      remittance.capital_call.name.should
      user_data["Capital Call"]

      remittance.folio_call_amount_cents.should
      user_data["Call Amount (Inclusive Of Capital Fees, Folio Currency)"].to_f
      remittance.folio_capital_fee_cents.should
      user_data["Capital Fees (Folio Currency)"].to_f
      remittance.folio_other_fee_cents.should
      user_data["Other Fees (Folio Currency)"].to_f

      remittance.call_amount_cents.should == user_data["Call Amount (Inclusive Of Capital Fees, Fund Currency)"].to_f * 100 if user_data["Call Amount (Inclusive Of Capital Fees, Fund Currency)"].present?
      remittance.capital_fee_cents.should == user_data["Capital Fees (Fund Currency)"].to_f * 100 if user_data["Capital Fees (Fund Currency)"].present?
      remittance.other_fee_cents.should == user_data["Other Fees (Fund Currency)"].to_f * 100 if user_data["Other Fees (Fund Currency)"].present?

      remittance.status.should
      remittance.verified.should == (user_data["Verified"] == "Yes")
    end

    # Check the fees
    next if @capital_call.call_fees.blank?

    @capital_call.call_fees.each do |fee|
      binding.pry if remittance.capital_fee_cents.zero?
      remittance.capital_fee_cents.should be_positive
      # remittance.other_fee_cents.should > 0
    end
  end
end

Then('I should see the remittances') do
  @capital_call.reload
  # @fund.capital_commitments.count.should == @fund.investors.count
  @capital_call.capital_remittances.count.should
  @fund.capital_commitments.count

  visit(capital_call_url(@capital_call))
  # sleep((2)
  click_tab("Remittances")

  @capital_call.capital_remittances.each do |remittance|
    within("#capital_remittance_#{remittance.id}") do
      # The Investing Entity column shows the linked KYC's full_name once one exists,
      # falling back to the plain investor_name until then.
      expect(page).to have_content(remittance.investor_kyc&.full_name || remittance.investor.investor_name)
      expect(page).to have_content(remittance.verified ? "Yes" : "No")
      expect(page).to have_content(remittance.status)
      expect(page).to have_content(money_to_currency(remittance.due_amount))
      expect(page).to have_content(money_to_currency(remittance.collected_amount))
    end
  end
end

Then('the corresponding remittances should be created with fees') do
  @capital_call = CapitalCall.last
  @capital_call.capital_remittances.count.should == @fund.capital_commitments.count if @capital_call.call_basis != "Upload"

  @capital_call.capital_remittances.each_with_index do |remittance, idx|
    cc = remittance.capital_commitment
    case @capital_call.call_basis
    when "Amount allocated on Investable Capital"
      ((@capital_call.amount_to_be_called * remittance.percentage / 100.0) + remittance.capital_fee - remittance.collected_amount).should == remittance.due_amount
    when "Percentage of Commitment"
      ((cc.committed_amount * @capital_call.close_percentages["First Close"].to_f / 100.0) + remittance.capital_fee - remittance.collected_amount).should == remittance.due_amount
    when "Upload"
      file = File.open("./public/sample_uploads/capital_remittances.xlsx", "r")
      data = Roo::Spreadsheet.open(file.path) # open spreadsheet
      headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row
      row = data.row(idx + 2)
      # create hash from headers and cells
      user_data = [headers, row].transpose.to_h

      puts "Checking import of #{user_data}"
      # The investor is now derived from the folio's commitment, so check the folio instead of the Stakeholder column
      remittance.folio_id.should
      user_data["Folio No"].to_s
      remittance.fund.name.should
      user_data["Fund"]
      remittance.capital_call.name.should
      user_data["Capital Call"]

      remittance.folio_call_amount_cents.should
      user_data["Call Amount (Inclusive Of Capital Fees, Folio Currency)"].to_f
      remittance.folio_capital_fee_cents.should
      user_data["Capital Fees (Folio Currency)"].to_f
      remittance.folio_other_fee_cents.should
      user_data["Other Fees (Folio Currency)"].to_f

      remittance.call_amount_cents.should == user_data["Call Amount (Inclusive Of Capital Fees, Fund Currency)"].to_f * 100 if user_data["Call Amount (Inclusive Of Capital Fees, Fund Currency)"].present?
      remittance.capital_fee_cents.should == user_data["Capital Fees (Fund Currency)"].to_f * 100 if user_data["Capital Fees (Fund Currency)"].present?
      remittance.other_fee_cents.should == user_data["Other Fees (Fund Currency)"].to_f * 100 if user_data["Other Fees (Fund Currency)"].present?

      remittance.status.should
      remittance.verified.should == (user_data["Verified"] == "Yes")
    end

    # Check the fees
    next if @capital_call.call_fees.blank?

    fees_cents = 0
    @capital_call.call_fees.each do |fee|
      fees_cents += remittance.capital_commitment.account_entries.where("account_entries.reporting_date >=? and account_entries.reporting_date <=? and account_entries.name = ? and cumulative = ?", fee.start_date, fee.end_date, fee.name, false).sum(:amount_cents)
      # remittance.other_fee_cents.should > 0
    end
    puts "### Expected fees_cents for remittance #{remittance.id} - commitment #{remittance.capital_commitment}: #{fees_cents}"
    puts "---------------------------------------------------------------------------------------------------"

    remittance.capital_fee_cents.should == fees_cents
  end
end

Then('the generated doc must be attached to the capital remittances') do
  @capital_call.capital_remittances.each do |cc|
    # The generate-docs job runs inline but ActionCable broadcasts "started" before docs
    # are committed, so the previous step can return while the job is mid-flight. Retry
    # until this remittance's document lands in the DB (same gap as elsewhere in this file).
    docs = nil
    eventually(timeout: 20) do
      docs = cc.documents.where(from_template_id: @call_template.id)
      expect(docs.count).to eq(1)
    end
    puts "Checking documents for remittance #{cc.id}. Got #{docs.first.name}"
    visit(capital_remittance_path(cc))
    within("#remittance_details") do
      click_on("Documents")
      expect(page).to have_content(@call_template.name)
      expect(page).to have_content("Generated")
    end
  end
end

# ---------------------------------------------------------------------------
# Duplicate call template regression (features/funds/capital_calls/call_notice_duplicate_template.feature)
# ---------------------------------------------------------------------------

Given('the fund also has a legacy duplicate of the capital call template') do
  # Mimic a row created before Document validated template uniqueness: create it under a
  # throwaway name so every callback (folder, entity, template flag) runs normally, then
  # rename it past the validation with update_column. It is the newer of the two (higher id),
  # so it is the one the de-duplicated lookup must pick.
  @legacy_duplicate_template = Document.create!(name: "Call Doc (legacy duplicate)", owner_tag: "Call Template",
                                                owner: @fund, entity_id: @fund.entity_id, user: @user,
                                                file: File.new("public/sample_uploads/Drawdown notice format.docx", "r"))
  @legacy_duplicate_template.update_column(:name, @call_template.name)
  # Both are live and identical on (entity, owner, tag, name) - the exact production shape
  expect(@fund.documents.templates.where(owner_tag: "Call Template", name: @call_template.name).count).to eq(2)
end

Then('each remittance must have exactly one call notice from the newest call template and no deleted notices') do
  @capital_call ||= @fund.capital_calls.first
  newest_template = @fund.documents.templates.where(owner_tag: "Call Template", name: @call_template.name).order(:id).last
  expect(newest_template.id).to eq(@legacy_duplicate_template.id)

  @capital_call.capital_remittances.each do |cr|
    expected_name = "#{@call_template.name} - #{cr.investor_kyc} - #{cr.folio_id}"
    # The job runs inline but its "started" broadcast fires before docs are committed; retry.
    eventually(timeout: 20) { expect(cr.documents.where(name: expected_name).count).to eq(1) }

    notice = cr.documents.find_by(name: expected_name)
    # Rendered once, from the newest of the two same-named templates
    expect(notice.from_template_id).to eq(newest_template.id)
    # Nothing was generated-then-destroyed: Document soft-deletes (paranoia), so a
    # delete-and-regenerate cycle would leave a deleted_at row behind for this remittance.
    expect(Document.unscoped.where(owner: cr).where.not(deleted_at: nil)).to be_none
  end
end

When('I try to upload another template {string} of type {string} from {string} for the fund') do |name, owner_tag, file|
  # Same UI path as "the fund has a template ... of type ..." but without expecting success
  visit(fund_path(@fund))
  expect(page).to have_button("Actions", wait: 15)
  click_on("Actions")
  find('#misc_action_menu', wait: 10).hover
  new_template_link = find_link("New Template", wait: 10)
  # bypass Playwright's hover/stability checks: the link carries a Bootstrap tooltip that
  # fades in on real mouse hover and intermittently blocks the click
  page.execute_script("arguments[0].click()", new_template_link.native)
  fill_in('document_name', with: name)
  select(owner_tag, from: "document_owner_tag")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{file}"), make_visible: true)
  page.execute_script('window.scrollTo(0, document.body.scrollHeight);')
  wait_for_upload("./public/sample_uploads/#{file}") # JS direct-upload to /upload; returns once it lands (was sleep 10)
  toggle_on('document_template')
  click_on("Save")
end

Then('the template upload must be rejected as a duplicate') do
  # Server-side uniqueness error rendered by documents/_form's error list
  expect(page).to have_content("already exists as a template with this tag here", wait: 15)
  expect(page).not_to have_content("successfully")
end

Then('the fund must still have exactly one {string} template named {string}') do |owner_tag, name|
  expect(@fund.documents.templates.where(owner_tag:, name:).count).to eq(1)
end
