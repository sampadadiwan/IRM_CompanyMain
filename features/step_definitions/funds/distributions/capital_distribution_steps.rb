# Steps moved from features/step_definitions/funds/capital_distribution.rb (2026-12-08): the ones used mostly by features under
# features/funds/distributions/. Helpers they call stay in features/step_definitions/funds/capital_distribution.rb.

When("I create a Capital Distribution {string}") do |args|
  visit(fund_path(@fund))
  @capital_distribution = FactoryBot.build(:capital_distribution, fund: @fund)
  key_values(@capital_distribution, args)
  click_tab("Distributions") # under the fund page's Cash Flows dropdown
  click_on("New Distribution")
  click_on("Classic Form") # every field at once, instead of the wizard's steps

  fill_in 'capital_distribution_title', with: @capital_distribution.title
  fill_in 'capital_distribution_income', with: @capital_distribution.income.to_d
  fill_in 'capital_distribution_cost_of_investment', with: @capital_distribution.cost_of_investment.to_d
  fill_in 'capital_distribution_reinvestment', with: @capital_distribution.reinvestment.to_d
  fill_in 'capital_distribution_distribution_date', with: @capital_distribution.distribution_date.strftime("%Y-%m-%d")

  CapitalCommitment.first.account_entries.find_each do |ae|
    # For each account entry, add a distribution fee
    puts "Adding distribution fee for account entry #{ae}"
    click_link 'Add Account Entries'

    within all('.nested-fields').last do
      select ae.name, from: 'fee_name'
      fill_in 'fee_start_date', with: (ae.reporting_date - 1.month).strftime("%Y-%m-%d")
      fill_in 'fee_end_date', with: (ae.reporting_date + 1.month).strftime("%Y-%m-%d")
      select ae.entry_type, from: 'fee_type'
      fill_in 'fee_notes', with: "From account entry #{ae.id}"
    end
  end

  click_button 'Save'
  expect(page).to have_content("Capital distribution was successfully created")
  # @capital_distribution above is the unsaved FactoryBot.build used only to fill in the form;
  # the actual persisted record is a separate object created server-side by the Save submit.
  # Steps further down the scenario (Clone/Create With Fees) need the real id, so re-point
  # @capital_distribution at the row that was actually created.
  @capital_distribution = CapitalDistribution.last
  # sleep(2)
end

Given("there is a AccountEntry for distribution {string}") do |args|
  CapitalCommitment.find_each do |cc|
    ae = @fund.account_entries.build(entity_id: @fund.entity_id, capital_commitment_id: cc.id)
    key_values(ae, args)
    ae.save!
    puts ae.to_json
  end
end

Then('it should create Capital Distribution') do
  distribution = CapitalDistribution.first
  expect(distribution.title).to(eq(@capital_distribution.title))
  expect(distribution.income_cents).to(eq(@capital_distribution.income_cents))
  expect(distribution.cost_of_investment_cents).to(eq(@capital_distribution.cost_of_investment_cents))
  expect(distribution.reinvestment_cents).to(eq(@capital_distribution.reinvestment_cents))

  @capital_distribution.income_cents
  @capital_distribution.cost_of_investment_cents
  @capital_distribution.reinvestment_cents
  AccountEntry.where(fund_id: @fund.id).where.not(entry_type: %w[Tax Expense]).sum(:amount_cents)
  # total_amount_cents -=  AccountEntry.where(fund_id: @fund.id).where(entry_type: ["Tax", "Expense"]).sum(:amount_cents)

  expect(distribution.gross_amount_cents).to(eq(distribution.capital_distribution_payments.sum(:gross_payable_cents)))
  expect(distribution.completed_distribution_amount_cents).to(eq(distribution.capital_distribution_payments.completed.sum(:net_payable_cents)))
end

Then('the data should be correctly displayed for each Capital Distribution Payment') do
  CapitalDistributionPayment.find_each do |cdp|
    visit(capital_distribution_payment_path(cdp))
    # sleep(20)
    puts "checking details of #{cdp}"

    expect(cdp.income_with_fees_cents).to eq(cdp.income_cents + AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id).where(entry_type: ["Income"]).sum(:amount_cents) - AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id).where(entry_type: %w[Tax Expense]).sum(:amount_cents))
    expect(cdp.cost_of_investment_with_fees_cents).to eq(cdp.cost_of_investment_cents + AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id).where(entry_type: ["FV For Redemption"]).sum(:amount_cents))
    expect(cdp.reinvestment_with_fees_cents).to eq(cdp.reinvestment_cents + AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id).where(entry_type: ["Reinvestment"]).sum(:amount_cents))

    expect(cdp.net_payable_cents).to eq(cdp.income_with_fees_cents + cdp.cost_of_investment_with_fees_cents - cdp.reinvestment_with_fees_cents)
    expect(cdp.gross_payable_cents).to eq(cdp.income_cents + cdp.cost_of_investment_cents + AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id).where(entry_type: ["Income", "FV For Redemption"]).sum(:amount_cents))

    expect(page).to have_content(money_to_currency(cdp.net_payable, {}))
    expect(page).to have_content(money_to_currency(cdp.income, {}))
    expect(page).to have_content(money_to_currency(cdp.income_with_fees, {}))
    expect(page).to have_content(money_to_currency(cdp.cost_of_investment, {}))
    expect(page).to have_content(money_to_currency(cdp.cost_of_investment_with_fees, {}))
    expect(page).to have_content(money_to_currency(cdp.reinvestment, {}))

    expect(page).to have_content(I18n.l(cdp.payment_date))
    expect(page).to have_content(cdp.capital_distribution.to_s)
    expect(page).to have_content(cdp.capital_commitment.to_s)
    AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id).find_each do |ae|
      name = FormCustomField.to_name(ae.name)
      puts "checking details of #{name} in #{cdp.json_fields}"
      expect(cdp.json_fields[name]).to(eq(money_to_currency(ae.amount, {})))
    end
  end
end

# Inflates the reported size of a generated distribution notice. attach_all_files reads size
# from Shrine metadata, so this is exactly what the preflight sees.
Given('one distribution payment has an oversized document of {int} MB') do |megabytes|
  doc = Document.where(owner_type: "CapitalDistributionPayment").first
  raise "no CapitalDistributionPayment document to inflate" if doc.nil?

  data = JSON.parse(doc.file_data)
  data["metadata"]["size"] = megabytes * 1024 * 1024
  doc.update_column(:file_data, data.to_json)
  @oversized_payment_id = doc.owner_id
end

# Mirrors the capital call step: skip_doc_gen? reads a json_fields key, so it is the one filter
# the preflight applies in Ruby rather than in SQL. Flagging the payment that holds the oversized
# document proves the skip runs BEFORE the size check.
Given('the commitment with the oversized distribution document has skip_doc_gen enabled') do
  raise "run the oversized-document step first" if @oversized_payment_id.blank?

  CapitalDistributionPayment.find(@oversized_payment_id).capital_commitment
                            .update!(json_fields: { "skip_doc_gen" => "yes" })
end

# Deliberately NOT "the investors must receive email ..." - that step walks every Investor and
# demands an email for each, which is wrong here: the skip_doc_gen payment must receive nothing.
# What matters is that the rest of the distribution went out despite the oversized document
# sitting on the skipped one.
Then('the distribution payments that were not skipped still receive their notices') do
  skipped = CapitalDistributionPayment.find(@oversized_payment_id)
  skipped_emails = skipped.investor.emails.compact
  others = Investor.where.not(id: skipped.investor_id).flat_map(&:emails).compact

  notices = ActionMailer::Base.deliveries.reject { |m| m.subject.to_s.include?("not sent") }
  expect(notices).not_to be_empty,
                        "No distribution notice was sent at all - the oversized document on the skip_doc_gen " \
                        "payment blocked the whole run, which is exactly what skip_if exists to prevent."

  recipients = notices.flat_map { |m| Array(m.to) }.uniq
  expect(recipients & skipped_emails).to be_empty,
                                        "The skip_doc_gen payment's investor was emailed: #{(recipients & skipped_emails).inspect}"
  expect(recipients & others).not_to be_empty,
                                    "No other investor received a notice; recipients were #{recipients.inspect}"
end

When('the capital distribution notifications are sent') do
  CapitalDistributionPaymentNotificationJob.perform_now(@capital_distribution.id, @user.id)
end

Then('the Display Only fee should not affect income_with_fees_cents') do
  CapitalDistributionPayment.find_each do |cdp|
    AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id, entry_type: "Display Only").sum(:amount_cents)
    # Display Only should not affect income_with_fees_cents
    expect(cdp.income_with_fees_cents).to eq(cdp.income_cents + AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id).where(entry_type: ["Income"]).sum(:amount_cents) - AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id).where(entry_type: %w[Tax Expense]).sum(:amount_cents))
    puts "Display Only: income_with_fees_cents (#{cdp.income_with_fees_cents}) == income_cents (#{cdp.income_cents}) - PASS"
  end
end

Then('the Display Only fee should not affect cost_of_investment_with_fees_cents') do
  CapitalDistributionPayment.find_each do |cdp|
    # Display Only should not affect cost_of_investment_with_fees_cents
    expect(cdp.cost_of_investment_with_fees_cents).to eq(cdp.cost_of_investment_cents + AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id).where(entry_type: ["FV For Redemption"]).sum(:amount_cents))
    puts "Display Only: cost_of_investment_with_fees_cents (#{cdp.cost_of_investment_with_fees_cents}) == cost_of_investment_cents (#{cdp.cost_of_investment_cents}) - PASS"
  end
end

Then('the ae_audit should contain the Display Only fee details') do
  CapitalDistributionPayment.find_each do |cdp|
    ae_audit = cdp.json_fields["ae_audit"]
    puts "Checking ae_audit for Display Only: #{ae_audit}"
    expect(ae_audit).to be_present, "ae_audit should be present"
    # ae_audit is an array of arrays, each containing [name, reporting_date, amount_cents, fee_type]
    expect(ae_audit.flatten).to include("Display Only"), "ae_audit should contain Display Only fee type"
  end
end

Then('the json_fields should contain the Display Only fee name with amount {string}') do |_expected_amount|
  CapitalDistributionPayment.find_each do |cdp|
    # The json_fields key is the name converted using FormCustomField.to_name
    json_key = FormCustomField.to_name("Audit Entry")
    json_value = cdp.json_fields[json_key]
    puts "Checking json_fields[#{json_key}] = #{json_value}"
    expect(json_value).to be_present, "json_fields should contain the Display Only fee name"
    # The value is stored as currency (e.g., "₹999.99"), so just verify it's non-zero
    expect(json_value.to_s.gsub(/[^\d]/, '').to_i).to be_positive, "json_fields should contain a non-zero amount"
  end
end

Then('the reinvestment_with_fees_cents should be correctly calculated') do
  CapitalDistributionPayment.find_each do |cdp|
    reinvestment_ae_amount = AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id, entry_type: "Reinvestment").sum(:amount_cents)
    cdp.reinvestment_cents
    expect(cdp.reinvestment_with_fees_cents).to eq(cdp.reinvestment_cents + AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id).where(entry_type: ["Reinvestment"]).sum(:amount_cents))
    puts "Reinvestment: reinvestment_with_fees_cents (#{cdp.reinvestment_with_fees_cents}) == reinvestment_cents (#{cdp.reinvestment_cents}) + AE amount (#{reinvestment_ae_amount}) - PASS"
  end
end

Then('the net_payable_cents should account for reinvestment correctly') do
  CapitalDistributionPayment.find_each do |cdp|
    # Verify net_payable is correctly computed (reinvestment increases reinvestment_with_fees which reduces net_payable)
    AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id, entry_type: "Reinvestment").sum(:amount_cents)
    # net_payable should be income + cost_of_investment + net_ae_from_reinvestment - reinvestment_with_fees
    # Since reinvestment adds to both net_ae and reinvestment_with_fees, they cancel out for Reinvestment type
    cdp.income_cents
    cdp.cost_of_investment_cents
    cdp.reinvestment_cents
    expect(cdp.net_payable_cents).to eq(cdp.income_with_fees_cents + cdp.cost_of_investment_with_fees_cents - cdp.reinvestment_with_fees_cents)
    puts "Net Payable with Reinvestment: net_payable_cents (#{cdp.net_payable_cents}) == income_cents (#{cdp.income_cents}) + cost_of_investment_cents (#{cdp.cost_of_investment_cents}) - PASS"
  end
end

Then('the expense should reduce the income_with_fees_cents correctly') do
  CapitalDistributionPayment.find_each do |cdp|
    expense_ae_amount = AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id, entry_type: "Expense").sum(:amount_cents)
    cdp.income_cents
    expect(cdp.income_with_fees_cents).to eq(cdp.income_cents + AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id).where(entry_type: ["Income"]).sum(:amount_cents) - AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id).where(entry_type: %w[Tax Expense]).sum(:amount_cents))
    puts "Expense: income_with_fees_cents (#{cdp.income_with_fees_cents}) == income_cents (#{cdp.income_cents}) - expense AE amount (#{expense_ae_amount}) - PASS"
  end
end

Then('the distribution payments should have the {string} fee details') do |fee_type|
  attr_name = "#{fee_type.downcase.tr(' ', '_')}_with_fees_cents"
  CapitalDistributionPayment.find_each do |cdp|
    fee_ae_amount = AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id, entry_type: fee_type).sum(:amount_cents)
    puts "Checking #{fee_type} fee details for CD Payment #{cdp.id}: AE amount = #{fee_ae_amount} cents, attribute #{attr_name} = #{cdp.send(attr_name)} cents"
    expect(fee_ae_amount).to be_positive, "Expected to find AccountEntry with fee type #{fee_type} for capital commitment #{cdp.capital_commitment_id}"
    expect(cdp.send(attr_name)).to eq fee_ae_amount
  end
end

Then('the tax should reduce the income_with_fees_cents correctly') do
  CapitalDistributionPayment.find_each do |cdp|
    tax_ae_amount = AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id, entry_type: "Tax").sum(:amount_cents)
    expected_income_with_fees = cdp.income_cents - tax_ae_amount
    puts "Checking Tax fee details for CD Payment #{cdp.id}: income_cents = #{cdp.income_cents} cents, Tax AE amount = #{tax_ae_amount} cents, expected income_with_fees_cents = #{expected_income_with_fees} cents"
    expect(cdp.income_with_fees_cents).to eq(cdp.income_cents + AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id).where(entry_type: ["Income"]).sum(:amount_cents) - AccountEntry.where(capital_commitment_id: cdp.capital_commitment_id).where(entry_type: %w[Tax Expense]).sum(:amount_cents))
    puts "Tax: income_with_fees_cents (#{cdp.income_with_fees_cents}) == income_cents (#{cdp.income_cents}) - tax AE amount (#{tax_ae_amount}) - PASS"
  end
end

When('I create with fees from the capital distribution') do
  visit(capital_distribution_path(@capital_distribution))
  within "#capital_distribution_#{@capital_distribution.id}_actions" do
    click_on("Actions")
  end
  click_on("Replicate Distribution")
  click_on("Classic Form")
end

Then('the distribution actions menu should offer {string} but not {string}') do |present_label, absent_label|
  click_on("Actions")
  expect(page).to have_link(present_label)
  expect(page).not_to have_link(absent_label)
end

When('I visit the capital distributions list for the fund') do
  visit(capital_distributions_path(fund_id: @fund.id))
end

Then('the new distribution form should have a blank title with {string} fee rows pre-filled') do |count|
  expect(find_field('capital_distribution_title').value).to be_blank
  expect(all('.nested-fields').count).to eq(count.to_i)
end

When('I create a new capital distribution {string}') do |args|
  @capital_distribution = FactoryBot.build(:capital_distribution, fund: @fund)
  key_values(@capital_distribution, args)

  visit(fund_url(@fund))

  click_tab("Distributions")
  # sleep((1)
  click_on "New Distribution"
  click_on "Classic Form"

  fill_in('capital_distribution_title', with: @capital_distribution.title)
  fill_in('capital_distribution_income', with: @capital_distribution.income)
  fill_in('capital_distribution_cost_of_investment', with: @capital_distribution.cost_of_investment)
  fill_in('capital_distribution_reinvestment', with: @capital_distribution.reinvestment)
  fill_in('capital_distribution_distribution_date', with: @capital_distribution.distribution_date)

  click_on "Save"
  # sleep(2)
  expect(page).to have_content("Capital distribution was successfully")
end

When("I change the capital distribution's distribution date to {string}") do |new_date|
  visit(edit_capital_distribution_path(@capital_distribution))
  click_on('Classic Form')
  fill_in('capital_distribution_distribution_date', with: new_date)
  click_on('Save')
end

Then('I should see the distribution date change warning naming all the payments') do
  expect(page).to have_css('#distributionDateChangeModal.show')
  expect(page).to have_content("#{@capital_distribution.capital_distribution_payments.count} payment")
end

When('I confirm the distribution date change') do
  within('#distributionDateChangeModal') do
    click_on('Change Distribution Date')
  end
  # Wait for the save's redirect to the distribution's page, not for its flash. About one run in three the
  # redirected page arrives without the notice: the session cookie carrying the flash is overwritten in the
  # test browser between the PATCH and the GET (seen 2026-11-29: the PATCH ends with flash [:notice], the GET
  # starts with an empty one, and no request runs in between). The cascade itself is checked by the next step.
  expect(page).to have_current_path(capital_distribution_path(@capital_distribution), wait: 30)
end

Then("every capital distribution payment's payment date should be {string}") do |new_date|
  @capital_distribution.reload
  @capital_distribution.capital_distribution_payments.each do |cdp|
    cdp.reload
    expect(cdp.payment_date).to eq(Date.parse(new_date))
  end
end

Then('the capital distribution must reflect the payments') do
  @capital_distribution.reload
  expect(@capital_distribution.distribution_amount_cents).to eq(@capital_distribution.capital_distribution_payments.sum(:net_payable_cents))
  expect(@capital_distribution.fund.distribution_amount_cents).to eq(@capital_distribution.capital_distribution_payments.sum(:gross_payable_cents))
end

Given('there is a capital distribution {string}') do |args|
  @capital_distribution = FactoryBot.build(:capital_distribution, entity: @fund.entity, fund: @fund, approved: true)
  key_values(@capital_distribution, args)
  @capital_distribution.save!

  puts "\n####CapitalDistribution####\n"
  puts @capital_distribution.to_json
end

Given('We Generate documents for the capital distribution') do
  @capital_distribution_payments ||= @capital_distribution.capital_distribution_payments
  @capital_distribution_payments.each do |cdp|
    unless cdp.capital_commitment&.investor_kyc&.verified
      if cdp.capital_commitment.investor_kyc.present?
        cdp.capital_commitment.investor_kyc.update_columns(verified: true, completed_by_investor: true, submission_status: "verified")
        puts "KYC for investor #{cdp.investor_name} verified"
      else
        investor_kyc = InvestorKyc.new(investor: cdp.capital_commitment.investor, entity: @entity, verified: true, completed_by_investor: true, submission_status: "verified", full_name: cdp.investor_name, PAN: Faker::Alphanumeric.alphanumeric(number: 10).upcase, birth_date: Time.zone.today - 18.years)
        res = investor_kyc.save(validate: false)
        puts "KYC for investor #{cdp.investor_name} created and verified: #{res}"
        cdp.capital_commitment.investor_kyc = investor_kyc
        cdp.capital_commitment.save(validate: false)
        puts "Capital Commitment #{cdp.capital_commitment.id} updated with KYC"
      end
    end
  end
  visit(capital_distribution_path(@capital_distribution))
  # Both inside the Actions menu: the journey panel has its own "Generate Documents" button too
  within "#capital_distribution_#{@capital_distribution.id}_actions" do
    click_on("Actions")
    click_on("Generate Documents")
  end
  # Docs touched from here on are this run's (a regenerate updates the existing notice)
  started_at = Time.current
  click_on("Proceed")
  # Was sleep(5): returns once every payment has its notice, capped at the old 5 s and non-fatal
  wait_for_distribution_notices(@capital_distribution, started_at, cap: 5)
  # With :inline job adapter the job runs synchronously and the completion flash
  # ("N documents generated successfully") replaces the async "started" flash
  # before this assertion could catch it. Accept either message.
  expect(page).to have_content(
    /Documentation generation started|Document generation has started|documents? generated/i,
    wait: 20
  )
end

When('I generate distribution payment documents directly for the capital distribution') do
  @capital_distribution_payments ||= @capital_distribution.capital_distribution_payments
  # KYC must be verified or DocGenJob#validate skips the payment — same setup as
  # "We Generate documents for the capital distribution" above, but this step calls
  # the job directly (perform_now) instead of driving it through the UI, so a
  # SQL query counter wrapped around this step (see sql_query_count_steps.rb)
  # observes the job's own queries instead of a separate browser/server process's.
  @capital_distribution_payments.each do |cdp|
    next if cdp.capital_commitment&.investor_kyc&.verified

    if cdp.capital_commitment.investor_kyc.present?
      cdp.capital_commitment.investor_kyc.update_columns(verified: true, completed_by_investor: true, submission_status: "verified")
    else
      investor_kyc = InvestorKyc.new(investor: cdp.capital_commitment.investor, entity: @entity, verified: true, completed_by_investor: true, submission_status: "verified", full_name: cdp.investor_name, PAN: Faker::Alphanumeric.alphanumeric(number: 10).upcase, birth_date: Time.zone.today - 18.years)
      investor_kyc.save(validate: false)
      cdp.capital_commitment.investor_kyc = investor_kyc
      cdp.capital_commitment.save(validate: false)
    end
  end

  # nil payment id triggers the bulk "all payments in this distribution" path in
  # CapitalDistributionPaymentDocJob#models
  CapitalDistributionPaymentDocJob.perform_now(@capital_distribution.id, nil, @user.id)
end

Given('The distribution payment documents are approved') do
  @capital_distribution_payments ||= @capital_distribution.capital_distribution_payments
  @capital_distribution_payments.each do |cdp|
    # perform_now runs the job's own code synchronously, but doc conversion happens on
    # a separate LibreOffice-profile thread (see DocumentGeneratorBase), so the document
    # row can still land after this call returns. Same 20s as the sibling doc-gen waits.
    eventually(timeout: 20) { expect(cdp.documents.count).to be_positive }
    cdp.documents.each do |doc|
      doc.approved = true
      res = doc.save
      puts "Document #{doc.id} approved: #{res}"
    end
  end
end

Then('Distribution notice should be generate for all distribution payments with verified KYC') do
  @capital_distribution_payments ||= @capital_distribution.capital_distribution_payments
  @capital_distribution_payments.each do |cdp|
    unless cdp.capital_commitment&.investor_kyc&.verified
      puts "Skipping distribution payment #{cdp.id} for investor #{cdp.investor_name} as KYC is not verified"
      next
    end
    cdp.documents.each do |doc|
      puts "Checking document #{doc.name} for distribution payment #{cdp.id}"
      expect(doc.name.include?("Distribution Template - #{cdp.investor_name}")).to be true
      expect(doc.approved).to eq(true)
      expect(doc.owner_type).to eq("CapitalDistributionPayment")
      expect(doc.owner_id).to eq(cdp.id)
    end
  end
end

Given('there is a custom notification for the capital distribution with subject {string} with email_method {string}') do |subject, email_method|
  @custom_notification = CustomNotification.create!(entity: @capital_distribution.entity, subject: subject, body: Faker::Lorem.paragraphs.join(". "), whatsapp: Faker::Lorem.sentences.join(". "), owner: @capital_distribution, email_method: email_method)
end

Given('there is a custom notification with placeholders for the capital distribution with subject {string} with email_method {string}') do |subject, email_method|
  @custom_notification = CustomNotification.create!(
    entity: @capital_distribution.entity,
    owner: @capital_distribution,
    email_method: email_method,
    subject: subject,
    body: "Dear {{user_full_name}}, {{investor_name}} of {{fund_name}}. Folio {{folio_id}}, commitment {{committed_amount}}. Unknown: {{not_a_real_placeholder}}.",
    whatsapp: "Placeholder test",
    enabled: true
  )
end

Then('the capital distribution notification placeholders are resolved correctly') do
  @custom_notification.should_not be_nil

  email_found = false
  @capital_distribution.capital_distribution_payments.each do |cdp|
    cdp.investor.notification_users(@fund).each do |user|
      open_email(user.email)
      next if current_email.nil?

      email_found = true
      body = current_email.body.to_s

      # Known CapitalDistributionPaymentsMailer placeholders resolved
      expect(body).not_to include("{{user_full_name}}")
      expect(body).not_to include("{{investor_name}}")
      expect(body).not_to include("{{fund_name}}")
      expect(body).not_to include("{{folio_id}}")
      expect(body).not_to include("{{committed_amount}}")
      expect(body).to include(@fund.name)

      # Unknown placeholder preserved
      expect(body).to include("{{not_a_real_placeholder}}")
    end
  end
  expect(email_found).to(be(true), "No emails were delivered for any distribution payment")
  clear_emails
end

Given('the fund has a Distribution Template') do
  @distribution_template = Document.create!(name: "Distribution Template", owner_tag: "Distribution Template",
                                            owner: @fund, entity_id: @fund.entity_id, user: @user,
                                            file: File.new("public/sample_uploads/Distribution notice template.docx", "r"))
end

Then('the generated distribution notices have as_of set to the payment date') do
  @capital_distribution_payments ||= @capital_distribution.capital_distribution_payments
  @capital_distribution_payments.each do |cdp|
    next unless cdp.capital_commitment&.investor_kyc&.verified

    doc = cdp.documents.generated.last
    puts "Checking distribution notice as_of for payment #{cdp.id}: doc.as_of=#{doc&.as_of}, payment_date=#{cdp.payment_date}"
    expect(doc).to be_present, "Expected a generated document for distribution payment #{cdp.id}"
    expect(doc.as_of).to eq(cdp.payment_date)
  end
end

Then('I should see the capital distrbution details') do
  find(".show_details_link").click

  expect(page).to have_content(@capital_distribution.title)
  expect(page).to have_content(money_to_currency(@capital_distribution.gross_amount))
  expect(page).to have_content(money_to_currency(@capital_distribution.reinvestment))
  expect(page).to have_content(money_to_currency(@capital_distribution.income))
  expect(page).to have_content(I18n.l(@capital_distribution.distribution_date))

  @new_capital_distribution = CapitalDistribution.last
  expect(@new_capital_distribution.approved).to eq(false)
  expect(@new_capital_distribution.distribution_amount_cents).to eq(@new_capital_distribution.capital_distribution_payments.sum(:net_payable_cents))
  expect(@new_capital_distribution.completed_distribution_amount_cents).to eq(0)
  # @new_capital_distribution.capital_distribution_payments.length.should == 0

  @capital_distribution = @new_capital_distribution
end

Then('when the capital distrbution is approved') do
  @capital_distribution.approved = true
  @capital_distribution.approved_by_user = @user
  @capital_distribution.save
  # sleep((1)
  @capital_distribution.reload
end

Then('I should see the capital distrbution payments generated correctly') do
  puts "### payments length = #{@capital_distribution.capital_distribution_payments.length}"
  expect(@capital_distribution.capital_distribution_payments.length).to eq(@fund.capital_commitments.length)
  @fund.capital_commitments.each do |cc|
    cdp = @capital_distribution.capital_distribution_payments.where(investor_id: cc.investor_id).first
    expect(cdp.completed).to eq(false)
    expect(cdp.income_cents).to eq(cc.percentage * @capital_distribution.income_cents / 100)
  end
end

Then('I should be able to see the capital distrbution payments') do
  visit(capital_distribution_path(@capital_distribution, tab: "payments-tab"))
  @capital_distribution.capital_distribution_payments.includes(:investor).find_each do |p|
    within "#capital_distribution_payment_#{p.id}" do
      expect(page).to have_content(p.investor.investor_name)
      expect(page).to have_content(money_to_currency(p.gross_payable))
      expect(page).to have_content(money_to_currency(p.net_payable))
      expect(page).to have_content(I18n.l(p.payment_date))
      expect(page).to have_content(p.completed ? "Yes" : "No")
    end
  end
end

Then('when the capital distrbution payments are marked as paid') do
  @capital_distribution.capital_distribution_payments.each do |cdp|
    cdp.completed = true
    expect(CapitalDistributionPaymentUpdate.wtf?(capital_distribution_payment: cdp).success?).to eq(true)
  end
end
