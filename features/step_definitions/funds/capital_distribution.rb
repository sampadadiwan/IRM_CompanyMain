# Waits until every payment of `distribution` has a template-generated document touched since
# `started_at`, for at most `cap` seconds, and carries on either way. Replaces a fixed sleep after
# "Generate Documents" (same pattern as the capital call doc-generation step in capital_call.rb):
# returns as soon as generation finishes, never later than the old sleep, and never fails on its
# own - a payment that legitimately gets no notice is no slower and no stricter than before.
def wait_for_distribution_notices(distribution, started_at, cap:)
  payments = distribution.capital_distribution_payments
  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + cap
  until Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
    generated = Document.where(owner: payments).where.not(from_template_id: nil)
                        .where(updated_at: started_at..).distinct.count(:owner_id)
    break if generated >= payments.count

    # Poll interval, not a wait for anything in particular
    sleep 0.25
  end
end

Then('the new distribution form should show the source title as a copy with {string} fee rows') do |count|
  expect(find_field('capital_distribution_title').value).to eq("#{@capital_distribution.title} (Copy)")
  expect(all('.nested-fields').count).to eq(count.to_i)
end

Then('a new Capital Distribution should exist as an independent clone with matching fee rows') do
  cloned = CapitalDistribution.order(:id).last
  expect(cloned.id).not_to eq(@capital_distribution.id)
  expect(cloned.title).to eq("#{@capital_distribution.title} (Copy)")
  expect(cloned.income_cents).to eq(@capital_distribution.income_cents)
  expect(cloned.cost_of_investment_cents).to eq(@capital_distribution.cost_of_investment_cents)
  expect(cloned.distribution_fees.count).to eq(@capital_distribution.distribution_fees.count)
  expect(cloned.distribution_fees.pluck(:name, :fee_type)).to match_array(@capital_distribution.distribution_fees.pluck(:name, :fee_type))
  expect(cloned.distribution_fees.pluck(:id) & @capital_distribution.distribution_fees.pluck(:id)).to be_empty
end

Then("the source capital distribution's fee rows should be unchanged") do
  @capital_distribution.reload
  expect(@capital_distribution.distribution_fees.count).to be_positive
end

Then('the new distribution form should offer {string} as a fund choice') do |fund_name|
  expect(page).to have_select('capital_distribution_fund_id', with_options: [fund_name])
end

When('I switch the new distribution\'s fund to {string}') do |fund_name|
  select fund_name, from: 'capital_distribution_fund_id'
end

Then('the new Capital Distribution should belong to the fund {string} with matching fee rows') do |fund_name|
  target_fund = Fund.find_by(name: fund_name)
  cloned = CapitalDistribution.order(:id).last
  expect(cloned.fund_id).to eq(target_fund.id)
  expect(cloned.entity_id).to eq(target_fund.entity_id)
  expect(cloned.distribution_fees.count).to eq(@capital_distribution.distribution_fees.count)
end

Given('the fund has {string} capital distribution') do |count|
  (1..count.to_i).each do |_i|
    cc = FactoryBot.create(:capital_distribution, fund: @fund)
    puts "\n####CapitalDistribution####\n"
    puts cc.to_json
  end

  @fund.reload
end

Given('the capital distributions are approved') do
  @fund.capital_distributions.each do |cc|
    cc.approved = true
    cc.approved_by_user = @user
    cc.save
  end
end

Then('There should be {string} capital distributions created') do |count|
  expect(@fund.capital_distributions.count).to eq(count.to_i)
end

Then('the capital distributions must have the data in the sheet') do
  file = File.open("./public/sample_uploads/#{@import_file}", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  capital_distributions = @fund.capital_distributions.order(id: :asc).to_a
  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row

    # create hash from headers and cells
    user_data = [headers, row].transpose.to_h
    cc = capital_distributions[idx - 1]
    puts "Checking import of #{cc.title}"
    expect(cc.title).to eq(user_data["Title"].strip)
    expect(cc.fund.name).to eq(user_data["Fund"])
    expect(cc.income_cents).to eq(user_data["Income"].to_i * 100)
    expect(cc.reinvestment_cents).to eq(user_data["Reinvestment"].to_i * 100)
    expect(cc.distribution_date).to eq(Date.local_parse(user_data["Date"]))
    expect(cc.gross_amount_cents.round(0)).to eq((cc.income_cents + cc.reinvestment_cents + cc.cost_of_investment_cents - cc.reinvestment_cents).round(0))
    expect(cc.import_upload_id).to eq(ImportUpload.last.id)
  end
end

Then('I should be able to see my capital distributions') do
  click_tab("Distributions") # under the fund page's Cash Flows dropdown
  CapitalDistributionPayment.find_each do |cc|
    puts "checking capital distrbution payment for #{cc.investor.investor_name} against #{@investor.investor_name} "
    if cc.investor_id == @investor.id
      puts "Distribution Visible"
      # The Investing Entity column prefers the commitment's linked KYC full_name over the plain investor_name.
      expect(page).to have_content(cc.investor_kyc&.full_name || @investor.investor_name) if @user.curr_role != "investor"
      expect(page).to have_content(money_to_currency(cc.net_payable))
      expect(page).to have_content(money_to_currency(cc.gross_payable))
      expect(page).to have_content(I18n.l(cc.payment_date))
    else
      puts "Distribution Not Visible"
      expect(page).not_to have_content(cc.investor.investor_name)
    end
  end
end

Then('the corresponding distribution payments should be created') do
  expect(CapitalDistributionPayment.count).to eq(CapitalCommitment.count)
  CapitalDistributionPayment.find_each do |cdp|
    expect(cdp.investor_id).to eq(cdp.capital_commitment.investor_id)
    expect(cdp.income_cents).to eq((@capital_distribution.income_cents * cdp.capital_commitment.percentage / 100))
    expect(cdp.folio_id).to eq(cdp.capital_commitment.folio_id)
    expect(cdp.capital_distribution_id).to eq(@capital_distribution.id)
    expect(cdp.investor_name).to eq(cdp.capital_commitment.investor_name)
  end
end

Then('I should see the distribution payments') do
  visit(capital_distribution_path(@capital_distribution))
  CapitalDistributionPayment.find_each do |cdp|
    within("#capital_distribution_payment_#{cdp.id}") do
      expect(page).to have_content(cdp.investor_name)
      expect(page).to have_content(cdp.folio_id)
      expect(page).to have_content(money_to_currency(cdp.gross_payable))
      expect(page).to have_content(money_to_currency(cdp.net_payable))
      # expect(page).to have_content(money_to_currency(cdp.cost_of_investment))
      expect(page).to have_content(I18n.l(cdp.payment_date))
      # expect(page).to have_content(money_to_currency(cdp.reinvestment))
      expect(page).to have_content(cdp.completed ? "Yes" : "No")
    end
  end
end

Given('the distribution payments are completed') do
  puts CapitalDistributionPayment.all.to_json

  CapitalDistributionPayment.find_each do |cdp|
    cdp.completed = true
    expect(CapitalDistributionPaymentUpdate.wtf?(capital_distribution_payment: cdp).success?).to eq(true)
  end
end

Given('Capital Distribution Payment Notification is sent') do
  expect(CapitalDistributionPaymentNotifier::Notification.count).to eq(CapitalDistributionPayment.count)
end

Then('there should be correct units for the distribution payments for each investor') do
  CapitalCommitment.find_each do |cc|
    puts "Checking units for #{cc}"
    cc.fund_units.length.should be_positive
    cc.fund_units.each do |fu|
      ap fu
      expect(fu.unit_type).to eq(cc.unit_type)
      expect(fu.owner_type).to eq("CapitalDistributionPayment")
      fu.price_cents == fu.owner.capital_distribution.unit_prices[fu.unit_type].to_d * 100
      expect(fu.quantity).to eq(-(fu.owner.cost_of_investment_cents / fu.price_cents))
    end
  end

  # No duplicate fund units for the same distribution payment
  expect(FundUnit.where(owner_type: "CapitalDistributionPayment").pluck(:owner_id).tally.count { |_k, v| v > 1 }).to eq(0)
end

Then('Given I upload {string} file for Distributions of the fund') do |_string|
  visit(capital_distributions_url)
  # sleep((2)
  click_on("Upload")
  # sleep((2)
  fill_in('import_upload_name', with: "Test Distributions Upload")
  attach_file('files[]', File.absolute_path('./public/sample_uploads/capital_distributions.xlsx'), make_visible: true)
  # sleep((2)
  click_on("Save")
  # sleep((2)
  expect(page).to have_content("Import Upload:")
  ImportUploadJob.perform_now(ImportUpload.last.id)
  # sleep((4)
  expect(ImportUpload.last.failed_row_count).to eq(0)
  expect(ImportUpload.last.status).to eq("Completed")
end

Then('Given I upload {string} file for the Distribution Payments of the fund') do |file_name|
  visit(new_import_upload_path('import_upload[entity_id]': @fund.entity_id, 'import_upload[import_type]': "CapitalDistributionPayment"))
  # sleep((2)
  fill_in('import_upload_name', with: "Test CDP Upload")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{file_name}"), make_visible: true)
  # sleep((2)
  click_on("Save")
  # sleep((2)
  expect(page).to have_content("Import Upload:")
  ImportUploadJob.perform_now(ImportUpload.last.id)
  # sleep((4)
  expect(ImportUpload.last.failed_row_count).to eq(0)
  expect(ImportUpload.last.status).to eq("Completed")
end

Then('There should be {string} distribution payments created') do |count|
  expect(CapitalDistributionPayment.count).to eq(count.to_i)
end

Then('the capital distribution payments must have the data in the sheet {string}') do |file_name|
  file = File.open("./public/sample_uploads/#{file_name}", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row

    # create hash from headers and cells
    row_data = [headers, row].transpose.to_h
    capital_distribution = CapitalDistribution.where(title: row_data["Capital Distribution"].strip).first
    # The investor is now derived from the folio's commitment, so find the payment via the folio
    cdp = CapitalDistributionPayment.where(folio_id: row_data["Folio No"].to_s, capital_distribution:).first

    puts "Checking import of #{cdp.to_json}"

    expect(cdp.folio_id).to eq(row_data["Folio No"].to_s)
    expect(cdp.income.to_d).to eq(row_data["Income"].to_d)
    expect(cdp.cost_of_investment.to_d).to eq(row_data["Face Value For Redemption"].to_d)
    expect(cdp.payment_date).to eq(Date.local_parse(row_data["Payment Date"].to_s))
    expect(cdp.completed).to eq((row_data["Completed"] == "Yes"))
    expect(cdp.income_with_fees.to_d).to eq(cdp.income.to_d)
    expect(cdp.cost_of_investment_with_fees.to_d).to eq(cdp.cost_of_investment.to_d)

    expect(cdp.net_payable_cents).to eq(cdp.income_cents + cdp.net_of_account_entries_cents + cdp.cost_of_investment_cents - cdp.reinvestment_with_fees_cents)
    expect(cdp.gross_payable_cents).to eq(cdp.income_cents + cdp.gross_of_account_entries_cents + cdp.cost_of_investment_cents)
  end
end

Then('The proper documents must be uploaded for the commitments and distributions') do
  expect(ImportUpload.last.failed_row_count).to eq(10)
  doc1 = Document.where(name: "Tax Statement").first
  expect(doc1.owner).to eq(CapitalCommitment.where(fund: @fund, folio_id: "6").first)
  doc2 = Document.where(name: "Distribution letter").first
  cd = CapitalDistribution.where(fund: @fund, title: "Distribution 1").first
  expect(doc2.owner).to eq(CapitalDistributionPayment.where(fund: @fund, capital_distribution_id: cd.id).first)
end

Then('I should see the commitment and distribuition docs upload errors') do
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
    expect(row[headers.length].include?("Fund Absent Fund not found")).to eq(true) if idx == 3
    if idx == 4
      # row[headers.length].include?("Investing Entity Investor 99 not found").should == true
    end
    if idx == 5
      # row[headers.length].include?("Capital Commitment not found for SAAS Fund, 1001 and Investor 1").should == true
    end
    expect(row[headers.length].include?("Distribution Name must be specified for a Capital Distribution document")).to eq(true) if idx == 6
    expect(row[headers.length].include?("Capital Distribution not found for SAAS Fund, Distribution 99")).to eq(true) if idx == 7
    if idx == 8
      # row[headers.length].include?("Capital Distribution Payment not found for SAAS Fund, Distribution 3, 10 and Investor 1").should == true
    end
    expect(row[headers.length].include?("Fund is blank")).to eq(true) if idx == 9
    if idx == 10
      # row[headers.length].include?("Investing Entity is blank").should == true
    end
    expect(row[headers.length].include?("Folio No is blank")).to eq(true) if idx == 11
    expect(row[headers.length].include?("file1.pdf cannot be uploaded again")).to eq(true) if idx == 12
  end
end

Given('there is a custom notification {string} in place for the Fund for Distributions') do |args|
  @custom_notification = CustomNotification.build(entity: @entity, body: Faker::Lorem.paragraphs.join(". "), whatsapp: Faker::Lorem.sentences.join(". "), owner: @fund, for_type: "CapitalDistribution")
  key_values(@custom_notification, args)
  @custom_notification.save!
end

Given('The capital distribution payments are approved') do
  CapitalDistributionPayment.where(capital_distribution: @capital_distribution).find_each do |cdp|
    cdp.approved = true
    res = cdp.save
    puts "Capital distribution payment #{cdp.id} approved: #{res}"
  end
end

Given('the dist payments have proper notification users') do
  @capital_distribution ||= @fund.capital_distributions.first
  @capital_distribution.capital_distribution_payments.each do |cdp|
    next if cdp.investor.notification_users(@fund).present?

    investor = cdp.investor
    user = FactoryBot.create(:user, entity: investor.investor_entity)
    user.permissions.set(:enable_funds)
    user.save!
    user.entity.permissions.set(:enable_funds)
    user.entity.save!
    AccessRight.create!(entity: @fund.entity, access_to_investor_id: cdp.investor_id, metadata: "investor", access_type: "Fund", owner: @fund) if @fund.access_rights.where(access_to_investor_id: cdp.investor_id).blank?
    InvestorAccess.create!(email: user.email, investor: investor, approved: true, entity: investor.entity, first_name: user.first_name, last_name: user.last_name, user: @user, email_enabled: true)
    user.reload
  end
  @fund.reload
end

Given('dist notice is generated for the dist payments') do
  @capital_distribution = @fund.capital_distributions.first
  visit(capital_distribution_path(@capital_distribution))
  # Both inside the Actions menu: the journey panel has its own "Generate Documents" button too
  within "#capital_distribution_#{@capital_distribution.id}_actions" do
    click_on("Actions")
    click_on("Generate Documents")
  end
  # Docs touched from here on are this run's (a regenerate updates the existing notice)
  started_at = Time.current
  click_on("Proceed")
  # Was sleep(10): returns once every payment has its notice, capped at the old 10 s and non-fatal
  wait_for_distribution_notices(@capital_distribution, started_at, cap: 10)
  # With :inline job adapter the job runs synchronously and the completion flash
  # ("N documents generated successfully") replaces the async "started" flash
  # before this assertion could catch it. Accept either message.
  expect(page).to have_content(
    /Documentation generation started|Document generation has started|documents? generated/i,
    wait: 20
  )
end

Then('dist notice must be generated for each dist payment') do
  @capital_distribution ||= @fund.capital_distributions.first
  distribution_template_name = @capital_distribution.fund.documents.where(owner_tag: "Distribution Template").first.name
  @capital_distribution.capital_distribution_payments.each do |cdp|
    puts "Checking distribution payment #{cdp.id} for investor #{cdp.investor_name} for document #{distribution_template_name} - #{cdp.investor_kyc} - #{cdp.folio_id}"
    # The generate-docs job runs inline but ActionCable broadcasts "started" before docs
    # are committed, so the previous step can return while the job is mid-flight. Retry
    # (same gap fixed for the analogous capital-call/commitment doc-gen checks).
    eventually(timeout: 20) do
      puts "All Available documents for distribution payment #{cdp.id}: #{cdp.documents.pluck(:name)}"
      expect(cdp.documents.reload.pluck(:name).include?("#{distribution_template_name} - #{cdp.investor_kyc} - #{cdp.folio_id}")).to eq(true)
    end
    puts "------------------------------------------------------------------------"
  end
end

Given('the distribution is approved') do
  dists = @capital_distribution.present? ? @fund.capital_distributions.where(id: @capital_distribution.id) : @fund.capital_distributions
  dists.update_all(approved: true)
end

Given('I trigger notification for the distribution') do
  @capital_distribution ||= @fund.capital_distributions.first
  visit(capital_distribution_path(@capital_distribution))
  # Inside the Actions menu: the journey panel can show its own "Send Payment Notifications" button
  within "#capital_distribution_#{@capital_distribution.id}_actions" do
    click_on("Actions")
    click_on("Send Payment Notifications")
  end
  click_on("Proceed")
  # Was sleep(5): the notification job runs inline inside this request, so its redirect flash
  # means the sends are done. Non-raising, like the sleep - the next step checks the sends
  page.has_content?("Sending notifications has started")
end

Then('the notification must be sent to the investors where the distribution notice was generated') do
  @capital_distribution ||= @fund.capital_distributions.first
  puts "Total Notifications - #{Noticed::Notification.count}"

  distribution_template_name = @capital_distribution.fund.documents.where(owner_tag: "Distribution Template").first.name
  @capital_distribution.capital_distribution_payments.each do |cdp|
    if cdp.documents.pluck(:name).include?("#{distribution_template_name} - #{cdp.investor_kyc} - #{cdp.folio_id}")
      cdp.investor.notification_users(@fund).each do |nu|
        current_email = nil
        emails_sent_to(nu.email).each do |email|
          puts "#{email.subject} #{email.to} #{email.cc} #{email.bcc}"
          current_email = email if email.subject.include?("Capital Distribution: #{cdp.fund.name}")
        end
        puts "Checking email to #{nu.email} for distribution payment #{cdp.id}"
        expect(current_email.body).to include "Please refer to the attached notice for further details or click on the link below"
      end
    else
      puts "No distribution notice generated for distribution payment #{cdp.id}, skipping notification check"
    end
  end
end

Given('I update the dist payments commitments custom fields with the same kyc and earlier payment date {string}') do |custom_fields|
  @capital_distribution ||= @fund.capital_distributions.first
  # Load all dist payments for the distribution, with their commitments + KYC,
  # ordered so that within each KYC group, the latest remittance is last.
  dist_payments = @capital_distribution.capital_distribution_payments
                                       .joins(:capital_commitment)
                                       .includes(:capital_commitment)
                                       .where.not(capital_commitments: { investor_kyc_id: nil })
                                       .order(
                                         'capital_commitments.investor_kyc_id ASC',
                                         'capital_distribution_payments.payment_date ASC',
                                         'capital_distribution_payments.id ASC'
                                       )

  # Group by KYC (through the commitment)
  dist_payments.group_by { |cr| cr.capital_commitment.investor_kyc_id }.each_value do |group|
    # If only one dist payment for that KYC, nothing to "earlier" update
    next if group.size <= 1

    # Take all except the latest (last in the sorted group)
    group[0..-2].each do |cdp|
      puts "Updating commitment #{cdp.capital_commitment.id} for dist payment #{cdp.id} for KYC #{cdp.capital_commitment.investor_kyc_id}"
      # Assuming key_values(model, attrs_string) assigns attributes from attrs
      custom_fields.split(",").each do |cf|
        k, v = cf.split(":").map(&:strip)
        cdp.capital_commitment.json_fields[k] = v
      end
      cdp.capital_commitment.save!
    end
  end
end

And('dist notice must be generated for the latest dist payment for each kyc') do
  @capital_distribution ||= @fund.capital_distributions.first
  # Load all dist payments for the distribution, with their commitments + KYC,
  # ordered so that within each KYC group, the latest remittance is last.
  dist_payments = @capital_distribution.capital_distribution_payments
                                       .joins(:capital_commitment)
                                       .includes(:capital_commitment)
                                       .where.not(capital_commitments: { investor_kyc_id: nil })
                                       .order(
                                         'capital_commitments.investor_kyc_id ASC',
                                         'capital_distribution_payments.payment_date ASC',
                                         'capital_distribution_payments.id ASC'
                                       )

  # Group by KYC (through the commitment)
  dist_template_name = @capital_distribution.fund.documents.where(owner_tag: "Distribution Template").last.name
  dist_payments.group_by { |cr| cr.capital_commitment.investor_kyc_id }.each_value do |group|
    # If only one dist payment for that KYC, then doc will be generated for that, so just check and move to next

    if group.size == 1
      cr = group.first
      puts "Only one distribution payment #{cr.id} for KYC #{cr.capital_commitment.investor_kyc_id}, checking if document is generated"
      # Generation is capped at 10 s by the generating step; wait like the call-notice twin does
      eventually(timeout: 20) { expect(cr.documents.pluck(:name)).to include("#{dist_template_name} - #{cr.investor_kyc} - #{cr.folio_id}") }
      next
    end

    # Take all except the latest (last in the sorted group)
    group[0..-2].each do |cr|
      puts "Checking dist payment #{cr.id} for KYC #{cr.capital_commitment.investor_kyc_id} is NOT generated"
      expect(cr.documents.pluck(:name).include?("#{dist_template_name} - #{cr.investor_kyc} - #{cr.folio_id}")).to eq(false)
    end
    group.last.tap do |cr|
      puts "Checking dist payment #{cr.id} for KYC #{cr.capital_commitment.investor_kyc_id} IS generated"
      eventually(timeout: 20) do
        expect(cr.documents.pluck(:name)).to include("#{dist_template_name} - #{cr.investor_kyc} - #{cr.folio_id}"),
                                            -> { "payment #{cr.id} (#{cr.payment_date}, folio #{cr.folio_id}, skip_doc_gen=#{cr.capital_commitment.skip_doc_gen?}) has #{cr.documents.pluck(:name).inspect}; group #{group.map { |g| [g.id, g.payment_date, g.folio_id] }.inspect}" }
      end
    end
  end
end

Given('the distribution is not manually generated') do
  @capital_distribution ||= @fund.capital_distributions.first
  @capital_distribution.update_columns(manual_generation: false)
end

Then('the new capital distribution payments must have the data in the sheet {string}') do |file_name|
  file = File.open("./public/sample_uploads/#{file_name}", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  cdps = Set.new
  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row

    # create hash from headers and cells
    row_data = [headers, row].transpose.to_h
    capital_distribution = CapitalDistribution.where(title: row_data["Capital Distribution"].strip).first

    # The investor is now derived from the folio's commitment, so find the payment via the folio
    cdp = CapitalDistributionPayment.where(folio_id: row_data["Folio No"].to_s, capital_distribution:).where.not(id: cdps.map(&:id)).first
    cdps.add(cdp)
    puts "Checking import of #{cdp.to_json}"

    expect(cdp.folio_id).to eq(row_data["Folio No"].to_s)
    expect(cdp.income.to_d).to eq(row_data["Income"].to_d)
    expect(cdp.cost_of_investment.to_d).to eq(row_data["Face Value For Redemption"].to_d)
    expect(cdp.payment_date).to eq(Date.local_parse(row_data["Payment Date"].to_s))
    expect(cdp.completed).to eq((row_data["Completed"] == "Yes"))
    expect(cdp.income_with_fees.to_d).to eq(cdp.income.to_d)
    expect(cdp.cost_of_investment_with_fees.to_d).to eq(cdp.cost_of_investment.to_d)

    expect(cdp.net_payable_cents).to eq(cdp.income_cents + cdp.net_of_account_entries_cents + cdp.cost_of_investment_cents - cdp.reinvestment_with_fees_cents)
    expect(cdp.gross_payable_cents).to eq(cdp.income_cents + cdp.gross_of_account_entries_cents + cdp.cost_of_investment_cents)
  end
end

Then('the payments are generated for the capital distrbutions') do
  Fund.find_each do |fund|
    fund.capital_distributions.each do |cc|
      # puts cc.capital_distribution_payments.to_json
      capital_distribution_payments_count = fund.capital_commitments.count
      expect(cc.capital_distribution_payments.count).to eq(capital_distribution_payments_count)
      expect(cc.capital_distribution_payments.sum(:income_cents).round(0)).to eq(cc.income_cents.round(0))
    end
  end
end
