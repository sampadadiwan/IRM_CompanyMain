  When('I add a capital commitment {string} for investor {string}') do |amount, investor_name|
    @new_capital_commitment = FactoryBot.build(:capital_commitment, investor_name: investor_name, orig_folio_committed_amount_cents: (amount.to_d * 100), fund: @fund)
    @new_capital_commitment.fund_close ||= "First Close"

    visit(fund_url(@fund))
    click_on("Commitments")
    click_on("New Commitment")
    select(@new_capital_commitment.investor_name, from: "capital_commitment_investor_id")
    fill_in('capital_commitment_orig_folio_committed_amount', with: @new_capital_commitment.orig_folio_committed_amount.to_d)
    if @fund.capital_commitments.count > 0
      select(@new_capital_commitment.fund_close, from: "capital_commitment_fund_close")
    else
      fill_in('capital_commitment_fund_close', with: @new_capital_commitment.fund_close)
    end
    fill_in('capital_commitment_folio_id', with: rand(10**4))
    fill_in('capital_commitment_commitment_date', with: @new_capital_commitment.commitment_date)
    select(@new_capital_commitment.folio_currency, from: "capital_commitment_folio_currency")

    if @fund.entity.permissions.enable_units?
      unit_types = @fund.unit_types.split(",").map{|x| x.strip}
      @new_capital_commitment.unit_type = unit_types[rand(unit_types.length)]
      select(@new_capital_commitment.unit_type, from: 'capital_commitment_unit_type')
    end

    click_on "Save"

    expect(page).to have_content("Capital commitment was successfully")
  end

  # The commitment importer raises one persisted UserAlert (not a per-row note) for investors
  # with nobody subscribed to Capital Call notifications — see
  # ImportCapitalCommitment#warn_about_unsubscribed_investors. The name list is capped at 5, so
  # only the first few names (sorted) are asserted; the count in the message covers the rest.
  Then('the import should have raised a warning alert naming every imported investor without Capital Call subscribers') do
    alert = UserAlert.where(user_id: @user.id, level: "warning").order(:id).last
    expect(alert).not_to be_nil, "expected a warning UserAlert for the importing user, found none"
    expect(alert.message).to include("no investor contacts are subscribed to Capital Call notifications")

    names = ImportUpload.last.imported_data.includes(:investor).map { |cc| cc.investor.investor_name }.uniq.sort
    expect(alert.message).to include("#{names.size} investor(s)")
    names.first(ImportCapitalCommitment::MAX_NAMES_IN_ALERT).each { |name| expect(alert.message).to include(name) }
  end

  Then('I should see the capital commitment details') do
    # find(".show_details_link").click

    @capital_commitment = CapitalCommitment.last
    expect(@capital_commitment.investor_name).to eq(@new_capital_commitment.investor_name)
    expect(@capital_commitment.unit_type).to eq(@new_capital_commitment.unit_type)
    expect(@capital_commitment.orig_folio_committed_amount_cents).to eq(@new_capital_commitment.orig_folio_committed_amount_cents)

    expect(page).to have_content(@capital_commitment.investor_name)
    expect(page).to have_content(@capital_commitment.entity.name)
    expect(page).to have_content(@capital_commitment.fund_close)
    expect(page).to have_content(money_to_currency @capital_commitment.folio_committed_amount, {})
    expect(page).to have_content(money_to_currency @capital_commitment.committed_amount, {})
    expect(page).to have_content(@capital_commitment.fund.name)
    expect(page).to have_content(@capital_commitment.unit_type) if @fund.entity.permissions.enable_units?
  end

  Then('the fund total committed amount must be {string}') do |amount|
    @fund.reload
    expect((@fund.committed_amount_cents / 100)).to eq(amount.to_i)
  end

  Given('there are capital commitments of {string} from each investor') do |args|
    @fund.investors.each do |inv|
        commitment = FactoryBot.build(:capital_commitment, fund: @fund, investor: inv)
        key_values(commitment, args)
        CapitalCommitmentCreate.call(capital_commitment: commitment)
        puts "\n####CapitalCommitment####\n"
        puts commitment.to_json
    end
  end

  Given('there is a capital commitment of {string} for the last investor') do |args|
    @fund.reload
    inv = Investor.last
    @capital_commitment = FactoryBot.build(:capital_commitment, fund: @fund, investor: inv)
    key_values(@capital_commitment, args)
    result = CapitalCommitmentCreate.wtf?(capital_commitment: @capital_commitment)
    expect(result.success?).to eq(true)
    puts "\n####CapitalCommitment####\n"
    puts @capital_commitment.to_json
  end

  Then('the capital commitment percentages should be updated correctly') do
    expect(@capital_commitment.fund.reload.check_percentage_calcs).to eq([])
  end

Given('the fund has capital commitments from each investor') do
  @entity.investors.each do |inv|
    if inv.investor_entity.entity_type != "Investor Advisor" # IAs cannot have commitments
      cc = FactoryBot.create(:capital_commitment, fund: @fund, investor: inv, esign_emails: "emp1@gmail.com,emp2@gmail.com")
      puts "\n####CapitalCommitment####\n"
      puts cc.to_json
    end
  end

  @fund.reload
end

Then('There should be {string} capital commitments created') do |count|
  expect(@fund.capital_commitments.count).to eq(count.to_i)
end

Then('the import upload must be updated correctly for capital commitments') do
  @import_upload = ImportUpload.last
  expect(@import_upload.failed_row_count).to eq(0)
  expect(@import_upload.processed_row_count).to eq(@fund.capital_commitments.count)
  expect(@import_upload.total_rows_count).to eq(@fund.capital_commitments.count)
  expect(@import_upload.status).to eq("Completed")
  expect(@import_upload.import_type).to eq("CapitalCommitment")
end

Then('the capital commitments must have the data in the sheet') do
  file = File.open("./public/sample_uploads/#{@import_file}", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  capital_commitments = @fund.capital_commitments.order(id: :asc).to_a
  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row


    # create hash from headers and cells
    user_data = [headers, row].transpose.to_h
    cc = capital_commitments[idx-1]
    puts "Checking import of #{cc.investor.investor_name}"
    expect(cc.investor.investor_name).to eq(user_data["Stakeholder"].strip)
    expect(cc.fund.name).to eq(user_data["Fund"])
    expect(cc.commitment_date).to eq(Date.local_parse(user_data["Commitment Date"].to_s))
    expect(cc.folio_currency).to eq(user_data["Folio Currency"])
    expect(cc.folio_committed_amount_cents).to eq(user_data["Committed Amount (Folio Currency)"].to_i * 100)
    expect(cc.committed_amount_cents).to eq(user_data["Committed Amount (Fund Currency)"].to_i * 100) if user_data["Committed Amount (Fund Currency)"].present?
    expect(cc.folio_id).to eq(user_data["Folio No"].to_s)
    expect(cc.esign_emails).to eq(user_data["Investor Signatory Emails"])
    expect(cc.import_upload_id).to eq(ImportUpload.last.id)
    exchange_rate = cc.get_exchange_rate(cc.folio_currency, cc.fund.currency, cc.commitment_date)
    puts "Using exchange_rate #{exchange_rate}"
    committed = cc.foreign_currency? ? (cc.folio_committed_amount_cents * exchange_rate.rate) : cc.folio_committed_amount_cents
    binding.pry if cc.committed_amount_cents != committed
    expect(cc.committed_amount_cents).to eq(committed)
  end
end

Then('the capital commitments must have the correct feeder fund data') do
  cc_with_feeder_fund = @fund.capital_commitments.find_by(folio_id: "201")
  expect(cc_with_feeder_fund.feeder_fund).to eq(@feeder_fund)
  expect(cc_with_feeder_fund.is_feeder_fund).to eq(true)

  cc_without_feeder_fund = @fund.capital_commitments.find_by(folio_id: "202")
  cc_without_feeder_fund.feeder_fund.should be_nil
  expect(cc_without_feeder_fund.is_feeder_fund).to eq(false)
end

Then('the capital commitments must keep their feeder fund data when the column is absent') do
  cc_with_feeder_fund = @fund.capital_commitments.find_by(folio_id: "201")
  cc_without_feeder_fund = @fund.capital_commitments.find_by(folio_id: "202")

  # The re-imported sheet has no Feeder Fund column at all, so the link set by the first
  # import has to survive - but the rest of the row must still have been applied.
  expect(cc_with_feeder_fund.notes).to eq("Updated by re-import")
  expect(cc_without_feeder_fund.notes).to eq("Updated by re-import")

  expect(cc_with_feeder_fund.feeder_fund).to eq(@feeder_fund)
  expect(cc_with_feeder_fund.is_feeder_fund).to eq(true)

  cc_without_feeder_fund.feeder_fund.should be_nil
  expect(cc_without_feeder_fund.is_feeder_fund).to eq(false)
end

Then('the capital commitments must have the percentages updated') do
  puts "### Checking capital commitments percentages"
  ap CapitalCommitment.all.pluck(:id, :percentage)
  expect(CapitalCommitment.where(percentage: 0).count).to eq(0)
end

Then('the capital commitments are updated with remittance numbers') do
  CapitalCommitment.all.each do |cc|
    cc.reload
    expect(cc.call_amount_cents).to eq(cc.capital_remittances.sum(:call_amount_cents))
    expect(cc.collected_amount_cents).to eq(cc.capital_remittances.verified.sum(:collected_amount_cents))
    expect(cc.folio_collected_amount_cents).to eq(cc.capital_remittances.verified.sum(:folio_collected_amount_cents))
    expect(cc.folio_call_amount_cents).to eq(cc.capital_remittances.sum(:folio_call_amount_cents))
  end
end

Then('I should be able to see my capital commitments') do
  @user.reload
  # click_on("Commitments")


  within("#capital_commitments") do
    CapitalCommitment.all.each do |cc|

      @investor = cc.entity.investors.joins(:investor_accesses).where("investor_accesses.user_id=?", @user.id).first

      puts "checking capital commitment for #{cc.investor.investor_name} against #{@investor.investor_name}"

      if cc.investor_id == @investor.id
        puts "Commitment Visible"
        expect(page).to have_content(@investor.investor_name) if @user.curr_role != "investor"
        # expect(page).to have_content(cc.fund.name)
        # The LP folio stats card prints compact units ("₹18.00 L"); the grid keeps the full word
        short_units = page.has_css?("#capital_commitment_stats_card_#{cc.id}", wait: 0)
        expect(page).to have_content( money_to_currency(cc.committed_amount, {force_units: "Lakhs"}, short_units:) )
      else
        puts "Commitment Not Visible"
        expect(page).not_to have_content(cc.investor.investor_name)
      end
    end
  end
end

Given('the fund has capital commitment template') do
  @commitment_template = Document.create!(name: "Fund Agreement", owner_tag: "Commitment Template",
    owner: @fund, entity_id: @fund.entity_id, user: @user,
    file: File.new("public/sample_uploads/Commitment Agreement Template.docx", "r"))
end

Then('when the capital commitment docs are generated') do
  CapitalCommitment.all.each do |cc|
    visit(capital_commitment_path(cc))
    find("#commitment_actions").click
    click_on("Generate All Documents")
    #sleep((1)
    click_on("Proceed")
    # With :inline job adapter the job runs synchronously and the completion flash
    # ("N documents generated successfully") replaces the async "started" flash
    # before this assertion could catch it. Accept either message.
    expect(page).to have_content(
      /Documentation generation started|Document generation has started|documents? generated/i,
      wait: 20
    )
    # No sleep(8): the only step that follows ("the generated doc must be attached to the capital
    # commitments") already retries for up to 30 s per commitment
    # expect(page).to have_content("generated successfully")
  end
end

Then('the generated doc must be attached to the capital commitments') do
  CapitalCommitment.all.each do |cc|
    # Same doc-gen race as "the ... is successfully generated for all intended
    # commitments" above: retry - the preceding "Generate All Documents" step no longer
    # sleeps, so this wait is what lets generation finish. The unit-fund example generates docs
    # for multiple commitments back to back, so give it more room than the plain-fund
    # case needs before giving up.
    eventually(timeout: 30) do
      expect(cc.documents.where(name: "#{@commitment_template.name} - #{cc}", owner_tag: "Generated").count).to eq(1)
    end
    visit(capital_commitment_path(cc))
    expect(page).to have_content(@commitment_template.name)
    expect(page).to have_content("Generated")
  end
end

Given('each investor has a {string} kyc') do |status|
  verified = status == "verified"
  Investor.all.each do |inv|
    kyc = FactoryBot.create(:investor_kyc, investor: inv, entity: @fund.entity, verified:)
  end
end

Given('each investor has a {string} kyc linked to the commitment') do |status|
  # submission_status must match verified/completed_by_investor booleans so the
  # sync_boolean_fields_from_status after_save callback does not overwrite them.
  valid_statuses = %w[not_sent link_sent draft_saved completed verified]
  submission_status = valid_statuses.include?(status) ? status : "verified"
  verified = %w[verified].include?(submission_status)
  completed_by_investor = %w[completed verified].include?(submission_status)

  Investor.all.each do |inv|
    kyc = FactoryBot.build(
      :investor_kyc,
      investor: inv,
      entity: @fund.entity,
      verified:,
      completed_by_investor:,
      submission_status:
    )
    kyc.save(validate: false)
    @fund.capital_commitments.where(investor_id: inv.id).update(investor_kyc_id: kyc.id)
  end
end

Then('the commitment amounts change correctly') do
  @fund.reload
  @fund.capital_commitments.each do |cc|
    expect(cc.committed_amount_cents).to eq(cc.orig_committed_amount_cents + cc.adjustment_amount_cents)
  end
end

Given('Given the commitments have a cc {string}') do |email|
  @cc_email = email
  CapitalCommitment.all.each do |cc|
    cc.properties[:cc] = email
    cc.save
  end
end

When('the capital commitment is resaved') do
  expect(CapitalCommitmentUpdate.wtf?(capital_commitment: @capital_commitment).success?).to eq(true)
  @capital_commitment.reload
end

Then('when the adjustment is destroyed') do
  expect(AdjustmentDestroy.wtf?(commitment_adjustment: @commitment_adjustment).success?).to eq(true)
end

When('a commitment adjustment {string} is created') do |args|
  @commitment_adjustment = CommitmentAdjustment.new(entity: @entity, capital_commitment: @capital_commitment, fund: @fund, as_of: Date.today, reason: "Test Adjustment")
  key_values(@commitment_adjustment, args)
  AdjustmentCreate.wtf?(commitment_adjustment: @commitment_adjustment)
end

Then('the capital commitment should have a orig commitment amount {string}') do |orig_committed_amount|
  @capital_commitment.reload
  puts "Checking orig_committed_amount  #{@capital_commitment.orig_committed_amount}"
  expect(@capital_commitment.orig_committed_amount).to eq(orig_committed_amount.to_i)
end

Then('the capital commitment should have a committed amount {string}') do |committed_amount_cents|
  @capital_commitment.reload
  puts "Checking committed amount #{@capital_commitment.committed_amount}"
  expect(@capital_commitment.committed_amount_cents).to eq(committed_amount_cents.to_i)
end

Then('the capital commitment should have a arrears amount {string}') do |arrear_amount_cents|
  @capital_commitment.reload
  expect(@capital_commitment.arrear_amount_cents).to eq(arrear_amount_cents.to_i)
end

When('a commitment adjustment {string} is created for the last remittance') do |args|
  @capital_remittance = @fund.capital_remittances.last
  @commitment_adjustment = CommitmentAdjustment.new(entity: @entity, capital_commitment: @capital_commitment, fund: @fund, as_of: Date.today, reason: "Test Adjustment", owner: @capital_remittance)
  key_values(@commitment_adjustment, args)
  AdjustmentCreate.wtf?(commitment_adjustment: @commitment_adjustment)
end

And('The commitments have investor kycs linked') do
  @fund.capital_commitments.each do |cc|
    p "Linking kyc for Commitment #{cc.id}"
    investor = cc.investor
    kyc = InvestorKyc.new(investor: investor, entity: @fund.entity, verified: true, completed_by_investor: true, submission_status: "verified", full_name: investor.investor_name)
    kyc.save(validate: false)
    cc.investor_kyc_id = kyc.id
    cc.save!
  end
end

Then('I can fetch the lp and gp commitments') do
  series_to_lp_gp = {
    "Series A" => "LP",
    "Series B" => "GP",
    "Series C" => "LP",
    "Series D" => "GP"
  }

  commitment_investors_fund_unit_settings = {
    "Investor 1" => "Series A",
    "Investor 2" => "Series A",
    "Investor 3" => "Series B",
    "Investor 4" => "Series B",
    "Investor 5" => "Series C",
    "Investor 6" => "Series D",
  }
  expect(@fund.capital_commitments.lp(@fund.id).pluck(:unit_type).uniq).to match_array(series_to_lp_gp.keys.select { |k| series_to_lp_gp[k] == "LP" })
  expect(@fund.capital_commitments.gp(@fund.id).pluck(:unit_type).uniq).to match_array(series_to_lp_gp.keys.select { |k| series_to_lp_gp[k] == "GP" })
  expect(@fund.capital_commitments.lp(@fund.id).count).to eq(3)
  expect(@fund.capital_commitments.gp(@fund.id).count).to eq(5)

  expect(@fund.capital_commitments.lp(@fund.id).pluck(:unit_type)).to match_array(["Series A", "Series A", "Series C"])
  expect(@fund.capital_commitments.gp(@fund.id).pluck(:unit_type)).to match_array(["Series B", "Series B", "Series B", "Series D", "Series D"])
  expect(@fund.capital_commitments.lp(@fund.id).pluck(:investor_name)).to match_array(["Investor 1", "Investor 2", "Investor 5"])
  expect(@fund.capital_commitments.gp(@fund.id).pluck(:investor_name)).to match_array(["Investor 3", "Investor 4", "Investor 4", "Investor 6", "Investor 6"])
end

Given('The multiple commitments have the same investor kycs linked') do
  investors = {}
  @fund.capital_commitments.each do |cc|
    p "Linking kyc for Commitment #{cc.id}"
    investor = cc.investor
    if investors.include?(investor.id)
      kyc = InvestorKyc.find investors[investor.id]
      puts "Reusing KYC #{kyc.id} for investor #{investor.id}"
      cc.investor_kyc_id = kyc.id
      cc.save!
    else
      kyc = InvestorKyc.new(investor: investor, entity: @fund.entity, verified: true, completed_by_investor: true, submission_status: "verified", full_name: investor.investor_name)
      kyc.save(validate: false)
      puts "Creating new KYC #{kyc.id} for investor #{investor.id}"
      investors[investor.id] = kyc.id
      cc.investor_kyc_id = kyc.id
      cc.save!
    end
  end
end


Then('the last remittance should have a arrears amount {string}') do |arrear_amount_cents|
  @capital_remittance.reload
  puts @capital_remittance.to_json
  expect(@capital_remittance.arrear_amount_cents).to eq(arrear_amount_cents.to_i)
end

Then('a reverse remittance payment must be generated for the remittance') do
  @capital_remittance.reload
  @reverse_payment = @capital_remittance.capital_remittance_payments.last
  expect(@reverse_payment.fund_id).to eq(@capital_remittance.fund_id)
  expect(@reverse_payment.amount_cents).to eq(@capital_remittance.arrear_amount_cents)
  expect(@reverse_payment.folio_amount_cents).to eq(@capital_remittance.arrear_folio_amount_cents)
  expect(@reverse_payment.amount_cents).to eq(@commitment_adjustment.amount_cents)
  expect(@reverse_payment.folio_amount_cents).to eq(@commitment_adjustment.folio_amount_cents)
  expect(@reverse_payment.payment_date).to eq(@commitment_adjustment.as_of)
end

Then('the collected amounts must be computed properly') do
  @capital_call.reload
  @capital_remittance.reload
  @capital_commitment.reload

  expect(@capital_call.collected_amount_cents).to eq(@capital_call.capital_remittances.sum(:collected_amount_cents))
  expect(@capital_commitment.collected_amount_cents).to eq(@capital_commitment.capital_remittances.sum(:collected_amount_cents))
  expect(@capital_commitment.folio_collected_amount_cents).to eq(@capital_commitment.capital_remittances.sum(:folio_collected_amount_cents))
end


Given('the fund has {string} capital commitments from each investor') do |string|
  Investor.all.each do |inv|
    puts "inv - \n\n#{inv.inspect}"
    next unless inv.entity_id == @entity.id
    if inv.investor_entity.entity_type != "Investor Advisor" # IAs cannot have commitments
      string.to_i.times do |i|

      cc = FactoryBot.create(:capital_commitment,
        fund: @fund,
        entity: @entity,
        investor: inv
      )
      puts "\n####CapitalCommitment ##{i + 1}####\n"
      puts cc.to_json

      ap cc.reload.investor = inv

      # cc.document_folder_id = Folder.create(name: "Commitment #{cc.id} Documents", entity: @entity, owner: cc,  folder_type: :regular).id

      # cc.soa_folder
      end
    end
  end
  # Every entity already has its settings row (created with the entity), and entity_id is unique on
  # entity_settings: update that row rather than adding a second one
  Entity.all.each do |e|
    (e.entity_setting || e.build_entity_setting).update!(from_email: "test@email.com")
  end
  @fund.reload
end

Given('the commitments from each investor have the same KYC') do
  @fund.capital_commitments.each do |cc|
    p "Linking kyc for Commitment #{cc.id}"
    investor = cc.investor
    kyc = InvestorKyc.find_or_initialize_by(investor: investor, entity: @fund.entity, verified: true, full_name: investor.investor_name)
    kyc.save(validate: false)
    kyc.update_columns(verified: true)
    puts "Assigning KYC #{kyc.id} to commitment #{cc.id} for investor #{investor.id}"
    cc.investor_kyc_id = kyc.id
    cc.save!
  end
end


Given('the {string} commitment from each investor has no KYC') do |ids|
  ids.split(",").map(&:strip).each do |id|
    cc = @fund.capital_commitments[id.to_i]
    puts "Removing KYC for Commitment #{cc.id}"
    cc.investor_kyc_id = nil
    cc.save!
  end
end


Given('the {string} commitment from each investor has unverified KYC') do |ids|
  ids.split(",").map(&:strip).each do |id|
    cc = @fund.capital_commitments[id.to_i]
    puts "Un verifying KYC for Commitment #{cc.id}"
    kyc = cc.investor_kyc
    kyc.verified = false
    kyc.save!(validate: false)
  end
end


Given('we Generate Investor Statements from commitments index page') do
  @doc_count = Document.count
  visit(fund_path(@fund))
  expect(page).to have_content("New Commitment", wait: 5)
  click_on("Generate")
  # find with visible: true waits for the Bootstrap dropdown to fully open before clicking.
  # click_on("Generate Investor Statement") is too broad and can click a hidden element, leaving the page empty.
  find("a", text: "Generate Investor Statement", visible: true, wait: 5).click
  expect(page).to have_content("Generate Investor Statements For : #{@fund.name}", wait: 10)
  # Was sleep(0.5): the execute_script calls below need the allocation form's hidden date inputs,
  # so wait for exactly that (hidden inputs, hence visible: :all)
  expect(page).to have_css("form[action*='allocate'] input[name='start_date']", visible: :all)
  @start_date = Time.zone.parse("01/01/2022")
  @end_date = Time.zone.parse("31/12/2022")
  start_iso = @start_date.to_date.iso8601
  end_iso   = @end_date.to_date.iso8601
  # Playwright blocks .set() on type="hidden" inputs (actionability check requires visibility).
  # LocaleDateFormBuilder renders a hidden ISO field for submission alongside a visible display input.
  # The "View Account Entries Report" form on the same page also has start_date/end_date hidden inputs,
  # so we disambiguate by scoping the querySelector to the allocation form action.
  page.execute_script("document.querySelector(\"form[action*='allocate'] input[name='start_date']\").value = '#{start_iso}'")
  page.execute_script("document.querySelector(\"form[action*='allocate'] input[name='end_date']\").value = '#{end_iso}'")
  select("Investing Entity", from: "fund_statement_for")
  @template = @fund.documents.templates.where(name: @template_name, owner_tag: "Investor Statement Template").last
  expect(@template).to be_present
  select(@template.name, from: "fund_template_name")
  click_on("Submit")
  # Use have_selector with visible: :all because Bootstrap's fade transition can briefly make the notice
  # element non-visible to Selenium; we just need to confirm the flash was set (redirect succeeded).
  # The wait is long because cucumber runs ActiveJob with the :inline adapter, so the allocation and
  # document generation happen synchronously inside this request before the redirect sets the flash.
  # 15s was enough on an idle box but timed out under the CPU contention of a parallel run.
  expect(page).to have_selector("#notice", text: "Allocation of fund account entries has started in the background. This can take a few minutes.", visible: :all, wait: 45)
end

Then('the {string} is successfully generated for all intended commitments') do |template_name|
  @errors = {skip_doc_gen: 0, no_kyc: 0, unverified_kyc: 0}
  @fund.capital_commitments.each do |cc|
    doc_name = "#{template_name} #{@start_date.strftime("%d %B,%Y")} to #{@end_date.strftime("%d %B,%Y")} - #{cc.to_s}"
    puts "Checking document #{doc_name} for commitment #{cc.id}"
    cc.reload

    should_skip =
      if cc.skip_doc_gen?
        puts "Commitment #{cc.id} is marked to SKIP"
        @errors[:skip_doc_gen] += 1
        true
      elsif cc.investor_kyc.nil?
        puts "Commitment #{cc.id} has no KYC, should be skipped for statement generation"
        @errors[:no_kyc] += 1
        true
      elsif !cc.investor_kyc.verified
        puts "Commitment #{cc.id} has unverified KYC, should be skipped for statement generation"
        @errors[:unverified_kyc] += 1
        true
      else
        puts "Commitment #{cc.id} should have the statement generated"
        false
      end

    # Same underlying gap fixed elsewhere in this file (see "the unapproved Investor
    # Statement is replaced" / "the original document is replaced"): under
    # parallel-worker load this process's read can briefly land on a DB snapshot from
    # before the bulk-generation request's write commits, so retry the query (a fresh
    # reload each attempt) rather than reading once.
    eventually(timeout: 20) do
      cc.documents.reload
      generated_count = cc.documents.where(owner_tag: "Generated", name: doc_name).count
      puts "All Commitment #{cc.id} DOCS - #{cc.documents.pluck(:name)}"
      if should_skip
        expect(generated_count).to eq(0)
      else
        expect(generated_count).not_to eq(0)
      end
    end
  end
end

Then('the investment statement email is sent') do
  if @errors.values.any?(&:positive?)
    @user ||= User.last
    current_email = nil
    subject = "Investor Statement"
    emails_sent_to(@user.email).each do |email|
      puts "#{email.subject} #{email.to} #{email.cc} #{email.bcc}"
      current_email = email if email.subject.downcase.include?(subject.downcase)
    end
    puts "No email found for #{@user.email} with subject '#{subject}'" if current_email.nil?
    @errors.each do |error_type, count|
      next if count.zero?
      puts "Error Type: #{error_type}, Count: #{count}"
      expect(current_email).not_to be_nil
      expect(current_email.body).to include("skip document generation") if error_type == :skip_doc_gen
      expect(current_email.body).to include("no associated investor KYC") if error_type == :no_kyc
      expect(current_email.body).to include("investor KYC that is not verified") if error_type == :unverified_kyc
    end
  end
end

Given('I update the {string} commitments belonging to the same kyc custom fields {string}') do |indices, custom_fields|
  indices.split(",").map(&:strip).each do |index|
    cc = @fund.capital_commitments[index.to_i]
    puts "Updating Commitment #{cc.id} with KYC fields: #{custom_fields}"
    # Here you would add the logic to update the custom fields for the KYC
    custom_fields.split(",").each do |cf|
      k, v = cf.split(":").map(&:strip)
      cc.json_fields[k] = v
    end
    cc.save!
  end
end
