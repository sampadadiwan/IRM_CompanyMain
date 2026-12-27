# Loan ratios (features/funds/debt/loan_ratios.feature): computed from the Compute Ratios screen, read on the Ratios list, a
# ratio's page and the Overview, and looked for everywhere an investor could read one. Loans come from loan_sample_steps.rb;
# defaults, settlements and write-offs from loan_write_off_steps.rb.
# Worked examples: openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanRatioSteps
  LX_LABEL = "Loan ratio".freeze

  # From the screen, as Compute Ratios does; jobs run at once in tests
  def lx_compute(fund, date)
    ln_sign_in("Meera") unless @user == @meera
    visit generate_fund_ratios_fund_path(fund)
    within("#fund-tab") do
      ln_set_date("fund_end_date", date)
      click_on("Generate")
    end
    expect(page).to have_content("Fund ratio calculation has started", wait: 60)
  end

  def lx_ratios(fund = @fund) = FundRatio.where(fund_id: fund.id, end_date: @lx_date)

  def lx_loan_ratios = lx_ratios.where(label: LX_LABEL).order(:id)

  def lx_ratio(name) = lx_ratios.find_by!(name:, owner_type: "Fund")

  # A table's rows as text, line breaks inside a cell made spaces
  def lx_rows(id) = all("##{id} tbody tr", minimum: 1).map { |tr| tr.all("td").map { |td| td.text.squish } }

  # Any loan ratio's name, the marker, or a borrower
  def lx_loan_words = [*DebtRatioDefinitions.all.map(&:name), LX_LABEL, "Kaveri Logistics", "Orion Textiles"]

  def lx_portfolio_irr = lx_ratios.find_by!(name: "Gross Portfolio IRR").value

  # The investor and commitment of an LP, whether or not the LP's user exists yet
  def lx_lp_investor
    @fund.entity.investors.find_by(investor_name: "Leela Family Office") || begin
      lp = FactoryBot.create(:entity, name: "Leela Family Office", entity_type: "Investor")
      Investor.create!(investor_entity_id: lp.id, investor_name: lp.name, entity_id: @fund.entity_id, category: "LP", primary_email: lp.primary_email)
    end
  end
end
World(LoanRatioSteps)

# ---------- Computing ----------

When("I compute the fund's ratios for {string}") do |date|
  @lx_date = Date.strptime(date, "%d/%m/%Y")
  lx_compute(@fund, date)
end

When("I compute Alpha Growth Fund's ratios for {string}") do |date|
  @lx_date = Date.strptime(date, "%d/%m/%Y")
  @lx_loan_reads = []
  # Only the job's own reads: the pages around it may ask whether the fund has loans
  watch = lambda do |*, payload|
    @lx_loan_reads << payload[:sql] if payload[:sql].match?(/\bloans\b|\bloan_\w+/) && caller.any? { |line| line.include?("fund_ratios_job.rb") }
  end
  ActiveSupport::Notifications.subscribed(watch, "sql.active_record") { lx_compute(@growth, date) }
end

# The job reports the missing valuation and stops, so it is run here rather than from the screen
When("the fund's ratios for {string} stop because {string}") do |date, message|
  @lx_date = Date.strptime(date, "%d/%m/%Y")
  expect { FundRatiosJob.perform_now(@fund.id, nil, @lx_date, @meera.id, false) }.to raise_error(/#{Regexp.escape(message)}/)
end

Given('{string} has no value') do |borrower|
  # A draw always saves a price at cost, so all of them go
  prices = Valuation.where(investment_instrument_id: ln_loan_of(borrower).investment_instrument_id)
  # The purchase points at its price
  PortfolioInvestment.where(valuation_id: prices.select(:id)).update_all(valuation_id: nil)
  prices.delete_all
end

Given('{string} has a loan of {int} lent on {string} that pays only on {string}') do |borrower, amount, from, to|
  loan = ln_make_loan(borrower, "Zero coupon loan", amount:, from:, to:, stage: "approved", interest: { type: "fixed", rate_pct: "12", frequency: "at_maturity", method: "act365" })
  ln_lend(loan, amount, from)
end

When('the fund buys {int} of {string} in {string}') { |amount, name, borrower| ln_hold(@fund, borrower, name, amount) }

# ---------- Reading ----------

Then('the loan ratios are:') { |table| expect(lx_loan_ratios.to_h { |r| [r.name, r.display_value] }).to eq(table.rows_hash) }

Then('the loan ratios include:') { |table| expect(lx_loan_ratios.to_h { |r| [r.name, r.display_value] }).to include(table.rows_hash) }

Then('there is one {string} ratio') { |name| expect(lx_ratios.where(name:).count).to eq(1) }

Then('the Ratios list shows {string} as {string}') do |name, value|
  visit fund_ratios_path(fund_id: @fund.id, filter: true, q: { name_eq: name })
  expect(page).to have_css("tr", text: /#{Regexp.escape(name)}.*#{Regexp.escape(value)}/m)
end

When('I open the {string} ratio') { |name| visit fund_ratio_path(lx_ratio(name)) }

Then('its working is:') { |table| expect(lx_rows("loan_ratio_sum")).to eq(table.raw) }

Then('the loans behind it are:') do |table|
  expect(all("#loan_ratio_loans thead th").map { |th| th.text.strip }).to eq(table.headers)
  expect(lx_rows("loan_ratio_loans")).to eq(table.rows)
end

Then('its page says {string}') { |text| expect(page).to have_css("#loan_ratio_working", text:) }

Then("its page doesn't mention {string}") do |text|
  expect(page).to have_css("#loan_ratio_loans")
  expect(page).to have_no_text(text)
end

Then('the {string} and {string} cards say the same as the saved ratios') do |*labels|
  { labels.first => "Running yield", labels.last => "At risk 90+ days" }.each do |label, name|
    expect(page).to have_css("#loan_cards .card", text: /\A\s*#{Regexp.escape(lx_ratio(name).display_value)}\s*#{Regexp.escape(label)}/)
  end
end

Then('the {string} card explains {string}') do |label, text|
  expect(find("#loan_cards .card", text: label).find(".ti-info-circle")["aria-label"]).to include(text)
end

When('{word} asks the assistant to explain the {string} ratio') do |name, ratio|
  user = ln_user(name)
  answer = ExplainFundRatioTool.call(server_context: { user:, entity: user.entity }, fund_ratio_id: lx_ratio(ratio).id)
  @lx_answer = answer.content.pluck(:text).join
end

Then('the ratio is explained as {string}') { |text| expect(@lx_answer).to include(text) }

When("I note the loan ratios and the fund's portfolio IRR") do
  @lx_before = lx_loan_ratios.pluck(:name, :value)
  @lx_irr = lx_portfolio_irr
end

Then('the loan ratios are the same as before') do
  expect(@lx_before.size).to eq(DebtRatioDefinitions.all.size)
  expect(lx_loan_ratios.pluck(:name, :value)).to eq(@lx_before)
end

Then("the fund's portfolio IRR is not, and {string} has an IRR of its own") do |company|
  expect(lx_portfolio_irr).not_to eq(@lx_irr)
  expect(lx_ratios.where(name: "IRR", owner_type: "Investor", owner_id: ln_borrower(company).id)).to exist
end

# ---------- A fund without loans ----------

Then('Alpha Growth Fund has these ratios and no others:') do |table|
  expect(lx_ratios(@growth).pluck(:name).tally).to eq(table.rows_hash.transform_values(&:to_i))
  expect(lx_ratios(@growth).where.not(label: nil)).to be_none
end

Then('no loan was read to compute them') { expect(@lx_loan_reads).to eq([]) }

Then('the page of each of its fund ratios has no loan working') do
  lx_ratios(@growth).where(owner_type: "Fund").find_each do |ratio|
    visit fund_ratio_path(ratio)
    expect(page).to have_content("Fund Ratio : #{ratio.name}")
    expect(page).to have_no_css("#loan_ratio_working")
  end
end

# ---------- X37: a ratio file ----------

# Through the Ratios tab's own Upload. The columns the table leaves out are this fund and the date computed for
When('I upload these fund ratios:') do |table|
  path = Rails.root.join("tmp/loan_ratio_upload_#{Process.pid}.xlsx").to_s
  Axlsx::Package.new do |package|
    package.workbook.add_worksheet(name: "Ratios") do |sheet|
      sheet.add_row(ImportFundRatio::STANDARD_HEADERS)
      table.hashes.each { |row| sheet.add_row(ImportFundRatio::STANDARD_HEADERS.map { |h| row[h] || { "Fund" => @fund.name, "End Date" => @lx_date.strftime("%d/%m/%Y") }[h] }) }
    end
    package.serialize(path)
  end
  visit fund_path(@fund)
  click_tab("Ratios")
  find("#fund_ratios_actions").click
  click_on("Upload")
  fill_in("import_upload_name", with: "Loan ratio upload")
  attach_file("files[]", path, make_visible: true)
  wait_for_upload(path)
  click_on("Save")
  expect(page).to have_content("Import Upload:", wait: 15)
  ImportUploadJob.perform_now(ImportUpload.last.id)
ensure
  FileUtils.rm_f(path) if path
end

Then('the upload saved {int} row and refused {int}, saying:') do |saved, refused, table|
  upload = ImportUpload.last
  expect([upload.processed_row_count, upload.failed_row_count]).to eq([saved, refused]), upload.row_errors.inspect
  table.raw.flatten.each { |text| expect(upload.row_errors.inspect).to include(text) }
end

Then('the {string} ratio is still {string}, with no number and hidden from investors') do |name, shown|
  ratio = lx_ratio(name)
  expect([ratio.display_value, ratio.value, ratio.label]).to eq([shown, nil, "Loan ratio"])
end

# ---------- X37: investors ----------

When("I open the fund's Ratios section as an investor") do
  visit fund_path(@fund)
  find("#ratios-tab button").click
end

Then('{string} and {string} are listed, and no loan ratio is') do |*names|
  within("#fund-ratios") do
    names.each { |name| expect(page).to have_css("table tbody tr", text: name) }
    lx_loan_words.each { |word| expect(page).to have_no_text(word) }
  end
end

Then("the ratios' JSON and Excel name {string} and no loan ratio") do |name|
  # With the page's own session, as the mobile app and the download button ask
  fetch = lambda do |path|
    page.evaluate_async_script(<<~JS, path)
      const [path, done] = arguments;
      fetch(path).then(r => r.arrayBuffer()).then(b => done(Array.from(new Uint8Array(b))));
    JS
  end
  json = fetch.call(fund_ratios_path(fund_id: @fund.id, per_page: 100, format: :json)).pack("C*").force_encoding("UTF-8")
  sheet = Roo::Excelx.new(StringIO.new(fetch.call(fund_ratios_path(fund_id: @fund.id, per_page: 100, format: :xlsx)).pack("C*")))
  [json, sheet.to_a.flatten.join(" ")].each do |text|
    expect(text).to include(name)
    # Holdings are named here by their ordinary IRR and MOIC, as for any fund, so only the loan ratios are looked for
    (lx_loan_words - ["Kaveri Logistics", "Orion Textiles"]).each { |word| expect(text).not_to include(word) }
  end
end

When('I ask for the address of the {string} ratio, and of its JSON') do |name|
  @lx_seen = [fund_ratio_path(lx_ratio(name)), fund_ratio_path(lx_ratio(name), format: :json)].map do |path|
    visit path
    page.text
  end
end

Then('both are refused, and the {string} ratio still opens') do |name|
  expect(@lx_seen.size).to eq(2)
  @lx_seen.each { |text| lx_loan_words.each { |word| expect(text).not_to include(word) } }
  visit fund_ratio_path(lx_ratio(name))
  expect(page).to have_content("Fund Ratio : #{name}")
end

Given('the fund also has an ordinary {string} ratio of {string}') do |name, value|
  FundRatio.create!(entity_id: @fund.entity_id, fund: @fund, owner: @fund, name:, value: value.to_d, display_value: value, end_date: @lx_date, latest: true)
end

Then("the assistant's answer has {string} and nothing of {string}") do |wanted, hidden|
  wanted.split(", ").each { |text| expect(@run_query_response).to include(text) }
  hidden.split(", ").each { |text| expect(@run_query_response).not_to include(text) }
end

Given('Leela Family Office has a folio in the fund, called and paid out') do
  @entity = @fund.entity
  investor = lx_lp_investor
  kyc = FactoryBot.build(:investor_kyc, entity: @entity, investor:, verified: true, completed_by_investor: true, submission_status: "verified")
  kyc.save(validate: false)
  kyc.update_columns(verified: true, completed_by_investor: true, submission_status: "verified")
  @lx_folio = FactoryBot.create(:capital_commitment, fund: @fund, investor:, investor_kyc: kyc)
  @fund.reload
  steps %(
    Given the fund has "1" capital call
    And the capital calls are approved
    And the fund has "1" capital distribution
    And the capital distributions are approved
  )
end

When(/^(a statement of account|a KYC document|a call letter|a distribution letter) is made from a template that asks for MOIC and Running yield$/) do |document|
  # Statements and KYC documents have one field per ratio. Every document can also list the fund's ratios through its
  # records, however far away: a statement gets to the fund through the folio
  fund = document == "a statement of account" ? "capital_commitment.fund" : "fund"
  fields = document.include?("letter") ? [] : %w[moic running_yield].map { |name| fields_paragraph("#{name}: ", "fund_lvl_ratios.skip_#{name}") }
  path = fields_template([*fields, loop_marker("#{fund}.fund_ratios:each(r)"), fields_paragraph(" is ", "r.display_value", label: "r.name"), loop_marker("#{fund}.fund_ratios:endEach")])
  template = Document.create!(name: "Ratio page", owner_tag: "Template", template: true, owner: @fund, entity_id: @fund.entity_id, user: @meera, file: File.open(path, "rb"))
  case document
  when "a statement of account" then SoaGenerator.new(@lx_folio.reload, template, "2026-04-01", @lx_date.iso8601, @meera.id)
  when "a KYC document" then KycDocGenerator.new(@lx_folio.investor_kyc, template, "2026-04-01", @lx_date.iso8601, @meera.id, options: { fund_id: @fund.id })
  when "a call letter"
    remittance = CapitalRemittance.where(fund_id: @fund.id).first
    remittance.update_column(:remittance_date, @lx_date)
    CapitalRemittanceDocGenerator.new(remittance.reload, template, nil, nil, @meera.id)
  when "a distribution letter"
    payment = CapitalDistributionPayment.where(fund_id: @fund.id).first
    payment.update_column(:payment_date, @lx_date)
    CapitalDistributionPaymentDocGenerator.new(payment.reload, template, nil, nil, @meera.id)
  end
  made = Document.where(from_template_id: template.id).order(:id).last
  expect(made).to be_present, "no document was made"
  @lx_lines = generated_date_lines(made).join("\n")
end

Then("the document has the fund's MOIC and nothing of Running yield") do
  # Letters round a ratio to two decimals and statements do not, so only the first is compared
  moic = lx_ratios.find_by!(name: "MOIC", owner_type: "Fund")
  yields = lx_ratio("Running yield")
  # The list itself came out, so what it leaves out was left out on purpose
  expect(@lx_lines).to include("MOIC is ")
  expect(@lx_lines).to match(/moic(?: is |: )\s*#{Regexp.escape(moic.value.to_d.floor(1).to_s)}/i)
  expect(@lx_lines).not_to include(yields.value.round(2).to_s)
  expect(@lx_lines).not_to include(yields.display_value)
  expect(@lx_lines).not_to include("Running yield")
end
