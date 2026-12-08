Given("there are Fund Formulas are added to the fund") do
	AllocationRun.delete_all
	fund_formula = @fund.fund_formulas.build(
														name: "Test Allocation",
														description: "Some random description",
														formula:
														# Arrear readers are on the formula allowlist (config/formula_sandbox.yml) since 2026-12-07
														"capital_commitment.arrear_folio_amount_cents + capital_commitment.arrear_amount_cents",
														sequence: 31,
														rule_type: "GenerateAccountEntry",
														enabled: true,
														entry_type: "Accounting",
														roll_up: false,
														rule_for: "Accounting",
													)
	fund_formula.save!
end

Given("there are chained Fund Formulas relying on a computed field without the cache flag set") do
	AllocationRun.delete_all
	# Deliberately leaves add_to_commitment_cache at its default (false, since
	# 20260829090000_default_add_to_commitment_cache_to_false.rb) on both formulas.
	# The second formula only computes correctly if AccountEntryAllocation::CommitmentCache
	# caches "net_income" because the second formula's source references @net_income
	# (FundFormula#referenced_field_names), not because a formula author remembered to
	# flip the flag -- that's the whole point of this regression test.
	base_formula = @fund.fund_formulas.build(
															name: "Net Income",
															description: "Base value the next formula depends on",
															formula: "100000",
															sequence: 10,
															rule_type: "GenerateAccountEntry",
															enabled: true,
															entry_type: "Accounting",
															roll_up: false,
															rule_for: "Accounting",
														)
	base_formula.save!

	dependent_formula = @fund.fund_formulas.build(
															name: "Net Income Times Two",
															description: "Depends on @net_income from the formula above",
															formula: "@net_income * 2",
															sequence: 20,
															rule_type: "GenerateAccountEntry",
															enabled: true,
															entry_type: "Accounting",
															roll_up: false,
															rule_for: "Accounting",
														)
	dependent_formula.save!
end

Then("the dependent formula's account entry reflects the earlier formula's computed value") do
	ae = AccountEntry.find_by(name: "Net Income Times Two", fund_id: @fund.id)
	expect(ae).to(be_present)
	expect(ae.amount_cents.to_i).to(eq(200_000))
end

Given("that Account Entries are allocated") do
	visit allocate_form_fund_path(@fund.id, run_allocations: true)
	# No sleeps: click_on waits for the form, and every step that follows waits for the run's own
	# result (eventually on AllocationRun, or the locked-period error text)
	click_on("Submit")
end

Then("I see AllocationRun created") do
	# Wait for the DB record before visiting: the run is created by a background
	# thread/job the "Submit" step doesn't block on, and this table is plain
	# server-rendered HTML with no live refresh -- visiting first and then waiting on
	# the DB left the already-rendered page with no way to ever show the new row.
	eventually { expect(AllocationRun.last).to be_present }
	@allocation_run = AllocationRun.last
	visit allocate_form_fund_path(@fund.id, run_allocations: true)
	within('table') do
    expect(page).to have_css('tr', text: I18n.l(@allocation_run.start_date, format: :abbr_month_day_year))
    expect(page).to have_css('tr', text: I18n.l(@allocation_run.end_date, format: :abbr_month_day_year))
  end
  eventually { expect(AccountEntry.last).to(be_present) }
end

Given("I lock the AllocationRun") do
	first('tbody tr').find('.dtr-control').click
	find(:css, "button[aria-label='Lock']").click
	# Lock opens the action-summary popup (no "I understand" tick for a lock)
	within("#confirmModal") { click_on("Proceed") }
	# Was sleep(1): the next step visits/submits again, so let the lock request land first - its
	# redirect carries one of these flashes. Non-raising, like the sleep
	page.has_content?(/AllocationRun locked successfully|Failed to lock AllocationRun/)
end

Then("I get the error on AllocationRun creation") do
	expect(AllocationRun.count).to(eq(1))
	 expect(page).to have_text("This AllocationRun already exists for the specified period and is locked")  # Wait for the error message
end

# A second locked run on the same fund with an overlapping-but-different date range --
# reproduces the fund-319 incident where AllocationRunsController#unlock only matched
# on exact end_date, so a run like this one (different end_date, same overlap) stayed
# locked and kept blocking new runs even after "unlocking" the visible run.
Given("there is another locked AllocationRun on the same fund overlapping the same period with a later end date") do
	@other_allocation_run = art_create_allocation_run(@fund, start_date: @allocation_run.start_date,
	                                                          end_date: @allocation_run.end_date + 30.days,
	                                                          locked: true)
end

When("I unlock the AllocationRun") do
	visit allocate_form_fund_path(@fund.id)
	# Two locked runs are listed now, so expand @allocation_run's own row and click the Unlock
	# button of its own form -- a bare first-row / first-button lookup could unlock the other
	# run instead, or match two buttons when the table is wide enough not to collapse its
	# actions column.
	row = find('tbody tr:not(.child)', text: I18n.l(@allocation_run.end_date, format: :abbr_month_day_year))
	row.find('.dtr-control').click
	find(:css, "form[action='#{unlock_allocation_run_path(@allocation_run)}'] button[aria-label='Unlock']").click
	# The popup's Proceed only works once the "I understand" box is ticked
	within("#confirmModal") do
		check("confirm_acknowledge_check")
		click_on("Proceed")
	end
end

# Opens the Unlock popup on @allocation_run's row without confirming it
When("I click Unlock on the AllocationRun") do
	visit allocate_form_fund_path(@fund.id)
	row = find('tbody tr:not(.child)', text: I18n.l(@allocation_run.end_date, format: :abbr_month_day_year))
	row.find('.dtr-control').click
	find(:css, "form[action='#{unlock_allocation_run_path(@allocation_run)}'] button[aria-label='Unlock']").click
	expect(page).to have_css("#confirmModal", visible: true)
end

Then("the unlock popup names the AllocationRun") do
	within("#confirmModal") { expect(page).to have_content("##{@allocation_run.id}") }
end

Then("Proceed in the popup is {string}") do |state|
	within("#confirmModal") do
		proceed = find("#confirm_proceed")
		state == "disabled" ? expect(proceed).to(be_disabled) : expect(proceed).not_to(be_disabled)
	end
end

When("I tick the unlock acknowledgement") do
	within("#confirmModal") { check("confirm_acknowledge_check") }
end

Then("the AllocationRun is still locked") do
	expect(@allocation_run.reload.locked).to be(true)
end

# The "Signed off by <me>" line under the "I understand" tick: always the name; "dated" once ticked
# ("unlock" = the shared confirm popup, "replace" = the Allocate screen's replace-entries popup)
Then("the {word} popup is signed off by me, {word}") do |which, dated|
	modal = which == "unlock" ? "#confirmModal" : "#allocationReplaceModal"
	signed = "Signed off by #{@user.full_name}"
	within(modal) do
		expect(page).to have_content(signed)
		if dated == "dated"
			expect(page).to have_content(/#{Regexp.escape(signed)} on \d/)
		else
			expect(page).to have_no_content("#{signed} on")
		end
	end
end

Then("the AllocationRun is locked") do
	eventually { expect(@allocation_run.reload.locked).to be(true) }
end

### "Replace the existing account entries?" popup on Allocate ###################

# A second run is refused while the first is unfinished (one run per fund), so wait for it to end first
Given("the AllocationRun has finished") do
	eventually { expect(@allocation_run.reload.unfinished?).to be(false) }
end

When("I allocate the same period again") do
	@runs_before = AllocationRun.where(fund_id: @fund.id).count
	visit allocate_form_fund_path(@fund.id, run_allocations: true)
	click_on("Submit")
	expect(page).to have_css("#allocationReplaceModal", visible: true)
end

Then("the replace popup counts the generated account entries it deletes") do
	# The same count the engine deletes, worked out the same way
	count = AllocationRunReplacement.new(fund: @fund, start_date: @allocation_run.start_date, end_date: @allocation_run.end_date,
	                                     rule_for: @allocation_run.rule_for, tag_list: @allocation_run.tag_list).entry_count
	expect(count).to be_positive
	within("#allocationReplaceModal") do
		expect(page).to have_content("#{ActiveSupport::NumberHelper.number_to_delimited(count)} account #{count == 1 ? 'entry' : 'entries'} deleted")
		expect(page).to have_content("Last run over these dates: ##{@allocation_run.id}")
	end
end

Then("{string} in the replace popup is {string}") do |button, state|
	within("#allocationReplaceModal") do
		found = find_button(button, disabled: state == "disabled")
		state == "disabled" ? expect(found).to(be_disabled) : expect(found).not_to(be_disabled)
	end
end

When("I tick the replace acknowledgement") do
	within("#allocationReplaceModal") { check("allocation_replace_acknowledge") }
end

When("I cancel the replace popup") do
	within("#allocationReplaceModal") { click_on("Cancel") }
	expect(page).to have_no_css("#allocationReplaceModal", visible: true)
end

When("I click {string} in the replace popup") do |button|
	within("#allocationReplaceModal") { click_on(button) }
end

Then("no new AllocationRun is created") do
	expect(AllocationRun.where(fund_id: @fund.id).count).to eq(@runs_before)
end

Then("a new AllocationRun is created") do
	eventually { expect(AllocationRun.where(fund_id: @fund.id).count).to eq(@runs_before + 1) }
end

Then("both AllocationRuns should be unlocked") do
	# The unlock PATCH is not awaited by the click, so poll rather than sleeping a fixed second.
	eventually do
		expect(@allocation_run.reload.locked).to(be_falsey)
		expect(@other_allocation_run.reload.locked).to(be_falsey)
	end
end


Given('I am at the capital commitment page') do
  @capital_commitment = CapitalCommitment.last
	visit(capital_commitment_path(@capital_commitment))
end

Given('I add a new account entry') do
	# This is to scroll to the Account Entries tab and click it, otherwise the turbo_frame does not lazy load unless you scroll to it
	click_tab("Account Entries")
  page.execute_script('window.scrollTo(0, document.body.scrollHeight);')
	expect(page).to have_content("New Account Entry", wait: 10)
	click_on("New Account Entry")
	fill_in("account_entry_period", with: "Q1")
	fill_in("account_entry_name", with: "Test Account Entry")
	fill_in("account_entry_amount", with: 100000)
	fill_in("account_entry_notes", with: "Test Account Entry")
	click_on("Save")
end

Then('I edit the account entry with debug {string}') do |debug_string|
  @account_entry ||= AccountEntry.where(generated: false).last
	@parent = @capital_commitment.investor
	debug = debug_string == "true"
	puts "######## ACCOUNT ENTRY ##########"
	puts @account_entry.inspect
	visit(edit_account_entry_path(@account_entry, debug: debug))
	fill_in("account_entry_name", with: "Test Account Entry Updated")
	fill_in("account_entry_parent_type", with: @parent.class.name)
	fill_in("account_entry_parent_id", with: @parent.id)
	click_on("Save")
end

Then('the account entry parent is updated') do
	expect(page).to have_text("Account entry was successfully updated.")
  @parent ||= @capital_commitment.investor
	@account_entry ||= AccountEntry.where(generated: false).last
	puts "######## ACCOUNT ENTRY ##########"
	puts @account_entry.reload.inspect
	expect(@account_entry.reload.parent).to(eq(@parent))
	# parent_name is a denormalized cache of parent.to_s (AccountEntryShared#setup_defaults) --
	# assert it was populated alongside .parent, not just left to a separate manual check.
	expect(@account_entry.parent_name).to(eq(@parent.to_s[0..254]))
end

# PortfolioInvestment fixture used to re-point an already-parented account entry (see the
# "Edit Account Entry parent" scenario). Bypasses FactoryBot/validations via save!(validate:
# false), mirroring "there is a portfolio investment record for the fund" in
# access_rights_models_steps.rb -- kept as its own step (rather than reused directly) so this
# scenario owns a dedicated @pi_parent ivar instead of the shared, easily-clobbered @record.
Given('there is a portfolio investment for the account entry parent test') do
	pc_entity = Entity.create!(
		name: "PC Entity #{SecureRandom.hex(4)}",
		entity_type: "Investor",
		primary_email: "pc#{SecureRandom.hex(4)}@example.com"
	)
	portfolio_company = Investor.new(
		entity: @fund.entity,
		investor_entity: pc_entity,
		investor_name: pc_entity.name,
		category: "Portfolio Company"
	)
	portfolio_company.save!(validate: false)
	instrument = FactoryBot.create(:investment_instrument, entity: @fund.entity, portfolio_company: portfolio_company)
	aggregate = AggregatePortfolioInvestment.new(
		fund: @fund,
		entity: @fund.entity,
		portfolio_company: portfolio_company,
		investment_instrument: instrument
	)
	aggregate.save!(validate: false)
	@pi_parent = PortfolioInvestment.new(
		fund: @fund,
		entity: @fund.entity,
		investment_instrument: instrument,
		portfolio_company: portfolio_company,
		aggregate_portfolio_investment: aggregate,
		amount_cents: 10_000_000,
		investment_date: Time.zone.today - 1.month,
		quantity: 100,
		sub_category: "Equity",
		category: "Unlisted",
		excused_folio_ids: []
	)
	@pi_parent.save!(validate: false)
end

Then('I re-point the account entry parent to the portfolio investment with debug {string}') do |debug_string|
	debug = debug_string == "true"
	visit(edit_account_entry_path(@account_entry, debug: debug))
	fill_in("account_entry_parent_type", with: @pi_parent.class.name)
	fill_in("account_entry_parent_id", with: @pi_parent.id)
	click_on("Save")
end

Then('the account entry parent and parent name reflect the portfolio investment') do
	expect(page).to have_text("Account entry was successfully updated.")
	@account_entry.reload
	expect(@account_entry.parent).to(eq(@pi_parent))
	# This is the actual regression check: setup_defaults used to write parent_name via
	# `self.parent_name ||= parent.to_s[0..254] if parent_name.blank? && parent.present?`, which
	# only ever fired once. Since @account_entry already had a parent_name cached from the
	# Investor parent set earlier in this scenario, the old code left that stale name in place
	# even though .parent (asserted above) correctly moved to @pi_parent.
	expect(@account_entry.parent_name).to(eq(@pi_parent.to_s[0..254]))
end


Then('an account entry is created for the commitment') do
	expect(page).to have_text("Account entry was successfully created.")
	ae = AccountEntry.last
	expect(ae.capital_commitment_id).to(eq(@capital_commitment.id))
	@capital_commitment.reload
	expect(@capital_commitment.account_entries).to(include(ae))
	expect(ae.fund).to (eq(@capital_commitment.fund))
end

Given('the Allocation Run {string} is created for the {string}') do |args, fund_name|
	fund = Fund.find_by(name: fund_name)
	key_val = args.split(";").to_h { |kv| kv.split("=") }

	allocation_run = AllocationRun.create!(fund: fund, entity_id: fund.entity_id, start_date: key_val["start_date"], end_date: key_val["end_date"], run_allocations: true, user_id: User.first.id)


	AccountEntryAllocationJob.perform_now(fund.id, Date.local_parse(key_val["start_date"]), Date.local_parse(key_val["end_date"]), rule_for: "", tag_list: nil, run_allocations: true, explain: true, user_id: User.first.id, generate_soa: false, template_id: nil, fund_ratios: false, sample: false, allocation_run_id: allocation_run.id)

end

Then('the account entries generated match the account entries in {string}') do |generated_account_entries|

  file = File.open("public/sample_uploads/#{generated_account_entries}", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row
  count = 0

  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row
    user_data = [headers, row].transpose.to_h
	puts "Processing row #{idx + 1}: #{user_data.inspect}"
	fund = Fund.find_by(name: user_data["Fund"].strip)
	raise "Fund not found for row #{idx + 1} with data: #{user_data.inspect}" unless fund

	capital_commitment = user_data["Folio"].present? ? CapitalCommitment.find_by(folio_id: user_data["Folio"].strip, fund_id: fund.id, investor_name: user_data["Investor"]) : nil
	cumulative = user_data["Cumulative"] == "Yes"
	parent = nil
	parent = user_data["Parent Type"].constantize.find(user_data["Parent Id"]) if user_data["Parent Type"].present? && user_data["Parent Id"].present? && false
	parent_name = user_data["Parent"].presence
	reporting_date = Date.strptime(user_data["Reporting Date"], "%d-%m-%Y")

	account_entry = nil

	ActiveRecord::Base.connection.clear_query_cache

	AccountEntry.uncached do
		if parent_name.present?
			if user_data["Ref Id"].present?
				account_entry = AccountEntry.find_by(name: user_data["Name"], entry_type: user_data["Entry Type"], capital_commitment_id: capital_commitment&.id, fund_id: fund.id, reporting_date: reporting_date, cumulative: cumulative, parent_name:, ref_id: user_data["Ref Id"])
			else
				account_entry = AccountEntry.find_by(name: user_data["Name"], entry_type: user_data["Entry Type"], capital_commitment_id: capital_commitment&.id, fund_id: fund.id, reporting_date: reporting_date, cumulative: cumulative, parent_name:)
			end
		else
			account_entry = AccountEntry.find_by(name: user_data["Name"], entry_type: user_data["Entry Type"], capital_commitment_id: capital_commitment&.id, fund_id: fund.id, reporting_date: reporting_date, cumulative: cumulative)
		end
	end

	if account_entry.nil?
		puts "capital_commitment_id: #{capital_commitment&.id}, fund_id: #{fund.id}, reporting_date: #{user_data["Reporting Date"]}, cumulative: #{cumulative}, parent_name: #{parent_name}, ref_id: #{user_data["Ref Id"]}, reporting_date: #{reporting_date}"
	end
	account_entry.should_not be_nil, "Account entry not found for row #{idx + 1} with data: #{user_data.inspect}"

	account_entry.parent_type = user_data["Parent Type"] if user_data["Parent Type"].present?


	if account_entry.entry_type == "Percentage" || account_entry.name.include?("Percentage")
		tolerance = 0.5
		account_entry.amount_cents.round(8).should be_within(tolerance).of(user_data["Amount"].to_f.round(8))
	else
		tolerance = 2
		account_entry.amount_cents.round(8).should be_within(tolerance).of(user_data["Amount"].to_f.round(8) * 100)
	end

	count = idx
  end

  expect(count).to eq(810)

end


Then('the AllocationRun status is set to {string}') do |status|
	allocation_run = AllocationRun.last
	expect(allocation_run.status).to(eq(status))
end


Then('Given I upload {string} file for Account Entries') do |file|
  @import_file = file
  # Account Entries sits under the commitment page's Accounting dropdown tab; ?tab= opens it directly.
  # The deep link must leave the Accounting menu closed (tabs_controller#closeDropdownMenu) - an open
  # menu's rows sat over the pane and intercepted the click on Upload
  visit(capital_commitment_path(@fund.capital_commitments.first, tab: "account-entries-tab"))
  expect(page).to have_css("#account-entries-tab.active")
  expect(page).to have_no_css(".dropdown-menu.show")
  # Inside the pane only: the Documents pane also has a "Bulk Upload" button that matches "Upload"
  within("#account-entries-tab") do
    expect(page).to have_link("Upload", exact: true, wait: 5)
    click_link("Upload", exact: true)
  end
  fill_in('import_upload_name', with: "Test Upload")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{@import_file}"), make_visible: true)
  #sleep((1)
  click_on("Save")
  expect(page).to have_content("Import Upload:")
  # sleep(2)
  ImportUploadJob.perform_now(ImportUpload.last.id)
  # sleep(4)
  # binding.pry if ImportUpload.last.failed_row_count > 0
  expect(ImportUpload.last.failed_row_count).to eq(0)
  expect(ImportUpload.last.status).to eq("Completed")
end

Then('There should be {string} account_entries created') do |count|
  expect(AccountEntry.count).to eq(count.to_i)
end

Given('Given I upload {string} {string} error file for Account Entries') do |file, err_count|
  @import_file = file
  visit(capital_commitment_path(@fund.capital_commitments.first))
  click_tab("Account Entries")
  page.execute_script('window.scrollTo(0, document.body.scrollHeight);')
  expect(page).to have_content("Upload", wait: 10)
  click_on("Upload")
  fill_in('import_upload_name', with: "Test Upload")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{@import_file}"), make_visible: true)
  #sleep((2)
  click_on("Save")
  #sleep((2)
  expect(page).to have_content("Import Upload:")
  ImportUploadJob.perform_now(ImportUpload.last.id)
  #sleep((4)
  expect(ImportUpload.last.failed_row_count).to eq(err_count.to_i)
end

Then('I should see that the duplicate account entries are not uploaded') do
  # last 5 account entries are duped
  file = ImportUpload.last.import_results.download
  data = Roo::Spreadsheet.open(file.path)
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row
  # data from 21st row should have error "Duplicate, already present"
  data.each_with_index do |row, idx|
    next if idx < 21 # skip rows
    # column after headers should have error "Duplicate, already present"
    expect(row[headers.length].include?("Duplicate Account Entry")).to eq(true)
  end
end

Then('the account_entries must have the data in the sheet') do
    file = File.open("./public/sample_uploads/#{@import_file}", "r")
    data = Roo::Spreadsheet.open(file.path) # open spreadsheet
    headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

    account_entries = @fund.account_entries.order(id: :asc).to_a
    data.each_with_index do |row, idx|
      next if idx.zero? # skip header row

      # create hash from headers and cells
      user_data = [headers, row].transpose.to_h
      ap user_data
      cc = account_entries[idx-1]
      ap cc

      puts "Checking import of #{cc.name}"
      expect(cc.name).to eq(user_data["Name"].strip)
      expect(cc.fund.name).to eq(user_data["Fund"])
      # The investor is now derived from the folio's commitment, not from an Investor column
      expect(cc.investor).to eq(cc.capital_commitment&.investor)
      expect(cc.folio_id).to eq(user_data["Folio No"].to_s)
      expect(cc.amount_cents).to eq(user_data["Amount (Fund Currency)"].to_f * 100)
      expect(cc.folio_amount_cents).to eq(user_data["Amount (Folio Currency)"].to_f * 100) if user_data["Amount (Folio Currency)"].present?
      expect(cc.entry_type).to eq(user_data["Entry Type"])
      expect(cc.reporting_date).to eq(Date.local_parse(user_data["Reporting Date"])) if user_data["Reporting Date"].present?
      expect(cc.notes).to eq(user_data["Notes"])
      expect(cc.import_upload_id).to eq(ImportUpload.where(import_type: "AccountEntry").last.id)
    end

end

Then('the account_entries must visible for each commitment') do
  @fund.account_entries.each do |ae|
    visit(capital_commitment_path(ae.capital_commitment))
    click_tab("Account Entries")
    expect(page).to have_content(ae.name)
    expect(page).to have_content(ae.entry_type)
    if ae.name.include?("Percentage")
      expect(page).to have_content("#{ae.amount_cents} %")
    else
      expect(page).to have_content(money_to_currency(ae.amount, {}))
    end
    expect(page).to have_content(ae.capital_commitment.folio_id)
    expect(page).to have_content(ae.reporting_date.strftime("%d/%m/%Y"))
  end
end

Then('the account entries are adjusted upon fund unit transfer') do

  transfer_ratio = @transfer_ratio
  retained_ratio = 1 - transfer_ratio

  @from_cc.account_entries.each do |entry|
    if entry.json_fields["transfer_id"].present?
      puts "Checking account entry for #{entry.id} for #{@from_cc.folio_id} to contain transfer_id #{@transfer_token}"
      expect(entry.json_fields["transfer_id"]).to eq(@transfer_token)
      # entry.json_fields["orig_amount"].should == entry.amount_cents / retained_ratio
      expect(entry.amount_cents.round(0)).to eq((entry.json_fields["orig_amount"].to_f * retained_ratio).round(0))
    end
  end

  @to_cc.account_entries.each do |entry|
    if entry.json_fields["transfer_id"].present?
      puts "Checking account entry for #{entry.id} for #{@to_cc.folio_id} to contain transfer_id #{@transfer_token}"
      expect(entry.json_fields["transfer_id"]).to eq(@transfer_token)
      expect(entry.investor_id).to eq(@to_cc.investor_id)
      expect(entry.folio_id).to eq(@to_cc.folio_id)
      expect(entry.commitment_name).to eq(@to_cc.to_s)
      # entry.json_fields["orig_amount"].should == entry.amount_cents / transfer_ratio
      expect(entry.amount_cents.round(0)).to eq((entry.json_fields["orig_amount"].to_f * transfer_ratio).round(0))
    end
  end
end

Then('account entries are not affected by the transfer') do
  @from_cc.reload
  @to_cc.reload

  @from_cc.account_entries.each do |entry|
    entry.json_fields["transfer_id"].should be_nil
  end

  @to_cc.account_entries.select { |e| e.json_fields["transfer_id"].present? }.should be_empty
end

Then('the other account entries are pro-rated') do
  retained = 1 - @transfer_ratio

  @from_cc.account_entries.each do |entry|
    next unless entry.json_fields["transfer_id"] == @transfer_token
    next if entry.name == @excluded_ae_name
    expect(entry.amount_cents.round(0)).to eq((entry.json_fields["orig_amount"].to_f * retained).round(0))
  end

  @to_cc.account_entries.each do |entry|
    next unless entry.json_fields["transfer_id"] == @transfer_token
    next if entry.name == @excluded_ae_name
    expect(entry.amount_cents.round(0)).to eq((entry.json_fields["orig_amount"].to_f * @transfer_ratio).round(0))
  end
end
