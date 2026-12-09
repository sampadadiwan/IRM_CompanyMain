# Steps moved from features/step_definitions/funds/capital_call.rb (2026-12-08): the ones used mostly by features under
# features/funds/capital_calls/. Helpers they call stay in features/step_definitions/funds/capital_call.rb.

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
  expect(capital_remittance.fund_units.count).to eq(2)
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
      expect(remittance.capital_fee_cents).to eq(fees_cents)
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
      expect(remittance.capital_fee_cents).to eq(fees_cents)
      expect(@remittance_fees[remittance.id]).not_to eq(fees_cents)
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
    expect(remittance.notification_sent).to eq(true)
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
  expect(result.success?).to eq(true)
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

Given('there is a custom notification for the capital call with subject {string} with email_method {string}') do |subject, email_method|
  @custom_notification = CustomNotification.create!(entity: @capital_call.entity, subject:, body: Faker::Lorem.paragraphs.join(". "), whatsapp: Faker::Lorem.sentences.join(". "), owner: @capital_call, email_method:)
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

Then('the generated call notices have as_of set to the remittance date') do
  CapitalRemittance.find_each do |cr|
    doc = cr.documents.where(from_template_id: @call_template.id).last
    puts "Checking call notice as_of for remittance #{cr.id}: doc.as_of=#{doc&.as_of}, remittance_date=#{cr.remittance_date}"
    expect(doc).to be_present, "Expected a generated document for remittance #{cr.id}"
    expect(doc.as_of).to eq(cr.remittance_date)
  end
end

Then('the corresponding remittances should be created') do
  @capital_call = CapitalCall.last
  expect(@capital_call.capital_remittances.count).to eq(@fund.capital_commitments.count) if @capital_call.call_basis != "Upload"

  @capital_call.capital_remittances.each_with_index do |remittance, idx|
    ap remittance
    cc = remittance.capital_commitment
    case @capital_call.call_basis
    when "Amount allocated on Investable Capital"
      expect(((@capital_call.amount_to_be_called * remittance.percentage / 100.0) + remittance.capital_fee - remittance.collected_amount)).to eq(remittance.due_amount)
    when "Percentage of Commitment"
      expect(((cc.committed_amount * @capital_call.close_percentages["First Close"].to_f / 100.0) + remittance.capital_fee - remittance.collected_amount)).to eq(remittance.due_amount)
    when "Upload"
      file = File.open("./public/sample_uploads/capital_remittances.xlsx", "r")
      data = Roo::Spreadsheet.open(file.path) # open spreadsheet
      headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row
      row = data.row(idx + 2)
      # create hash from headers and cells
      user_data = [headers, row].transpose.to_h

      puts "Checking import of #{user_data}"
      # The investor is now derived from the folio's commitment, so check the folio instead of the Stakeholder column
      expect(remittance.folio_id).to eq(user_data["Folio No"].to_s)
      expect(remittance.fund.name).to eq(user_data["Fund"])
      expect(remittance.capital_call.name).to eq(user_data["Capital Call"])

      expect(remittance.folio_call_amount_cents).to eq(user_data["Call Amount (Inclusive Of Capital Fees, Folio Currency)"].to_f * 100)
      expect(remittance.folio_capital_fee_cents).to eq(user_data["Capital Fees (Folio Currency)"].to_f * 100)
      expect(remittance.folio_other_fee_cents).to eq(user_data["Other Fees (Folio Currency)"].to_f * 100)

      expect(remittance.call_amount_cents).to eq(user_data["Call Amount (Inclusive Of Capital Fees, Fund Currency)"].to_f * 100) if user_data["Call Amount (Inclusive Of Capital Fees, Fund Currency)"].present?
      expect(remittance.capital_fee_cents).to eq(user_data["Capital Fees (Fund Currency)"].to_f * 100) if user_data["Capital Fees (Fund Currency)"].present?
      expect(remittance.other_fee_cents).to eq(user_data["Other Fees (Fund Currency)"].to_f * 100) if user_data["Other Fees (Fund Currency)"].present?

      expect(remittance.status).to eq("Pending")
      expect(remittance.verified).to eq((user_data["Verified"] == "Yes"))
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
  expect(@capital_call.capital_remittances.count).to eq(@fund.capital_commitments.count)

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
  expect(@capital_call.capital_remittances.count).to eq(@fund.capital_commitments.count) if @capital_call.call_basis != "Upload"

  @capital_call.capital_remittances.each_with_index do |remittance, idx|
    cc = remittance.capital_commitment
    case @capital_call.call_basis
    when "Amount allocated on Investable Capital"
      expect(((@capital_call.amount_to_be_called * remittance.percentage / 100.0) + remittance.capital_fee - remittance.collected_amount)).to eq(remittance.due_amount)
    when "Percentage of Commitment"
      expect(((cc.committed_amount * @capital_call.close_percentages["First Close"].to_f / 100.0) + remittance.capital_fee - remittance.collected_amount)).to eq(remittance.due_amount)
    when "Upload"
      file = File.open("./public/sample_uploads/capital_remittances.xlsx", "r")
      data = Roo::Spreadsheet.open(file.path) # open spreadsheet
      headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row
      row = data.row(idx + 2)
      # create hash from headers and cells
      user_data = [headers, row].transpose.to_h

      puts "Checking import of #{user_data}"
      # The investor is now derived from the folio's commitment, so check the folio instead of the Stakeholder column
      expect(remittance.folio_id).to eq(user_data["Folio No"].to_s)
      expect(remittance.fund.name).to eq(user_data["Fund"])
      expect(remittance.capital_call.name).to eq(user_data["Capital Call"])

      expect(remittance.folio_call_amount_cents).to eq(user_data["Call Amount (Inclusive Of Capital Fees, Folio Currency)"].to_f * 100)
      expect(remittance.folio_capital_fee_cents).to eq(user_data["Capital Fees (Folio Currency)"].to_f * 100)
      expect(remittance.folio_other_fee_cents).to eq(user_data["Other Fees (Folio Currency)"].to_f * 100)

      expect(remittance.call_amount_cents).to eq(user_data["Call Amount (Inclusive Of Capital Fees, Fund Currency)"].to_f * 100) if user_data["Call Amount (Inclusive Of Capital Fees, Fund Currency)"].present?
      expect(remittance.capital_fee_cents).to eq(user_data["Capital Fees (Fund Currency)"].to_f * 100) if user_data["Capital Fees (Fund Currency)"].present?
      expect(remittance.other_fee_cents).to eq(user_data["Other Fees (Fund Currency)"].to_f * 100) if user_data["Other Fees (Fund Currency)"].present?

      expect(remittance.status).to eq("Pending")
      expect(remittance.verified).to eq((user_data["Verified"] == "Yes"))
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

    expect(remittance.capital_fee_cents).to eq(fees_cents)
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
  find('#fund_setup_action_menu', wait: 10).hover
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
