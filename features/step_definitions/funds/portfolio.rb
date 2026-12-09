include CurrencyHelper

  When('I create a new portfolio investment {string}') do |args|



    @new_portfolio_investment = FactoryBot.build(:portfolio_investment, entity: @entity, fund: @fund)
    key_values(@new_portfolio_investment, args)

    portfolio_company = @entity.investors.portfolio_companies.where(investor_name: @new_portfolio_investment.portfolio_company_name).first
    investment_instrument = portfolio_company.investment_instruments.sample

    @new_portfolio_investment.portfolio_company = portfolio_company
    @new_portfolio_investment.investment_instrument = investment_instrument
    @new_portfolio_investment.compute_amount_cents

    visit(fund_path(@fund))
    #sleep(1)
    click_tab("Portfolio")
    click_on "New Investment"


    puts @new_portfolio_investment.to_json

    select(portfolio_company.investor_name, from: "portfolio_investment_portfolio_company_id")
    # Picking the company swaps the instrument select over XHR; wait for the new one, or `select`
    # grabs the old empty select and waits on a detached node
    expect(page).to have_select("portfolio_investment_investment_instrument_id", with_options: [investment_instrument.name])
    select(investment_instrument.name, from: "portfolio_investment_investment_instrument_id")
    fill_in('portfolio_investment_ex_expenses_base_amount', with: @new_portfolio_investment.ex_expenses_base_amount)
    fill_in('portfolio_investment_quantity', with: @new_portfolio_investment.quantity)

    click_on "Save"
    # Was sleep(1): the create redirect's flash means the row is saved for the next step's DB
    # check. Capped at that same 1 s and not asserted, so a re-rendered (invalid) form is no stricter.
    page.has_content?("Portfolio investment was successfully", wait: 1)
  end

  Then('a portfolio investment should be created') do
    @portfolio_investment = PortfolioInvestment.last
    expect(@portfolio_investment.quantity).to eq(@new_portfolio_investment.quantity)
    expect(@portfolio_investment.amount).to eq(@new_portfolio_investment.amount)
    expect(@portfolio_investment.base_amount).to eq(@new_portfolio_investment.base_amount)
    expect(@portfolio_investment.ex_expenses_base_amount).to eq(@new_portfolio_investment.ex_expenses_base_amount)
    if @portfolio_investment.investment_instrument.currency != @portfolio_investment.fund.currency
      expect(@portfolio_investment.amount_cents).to eq(@portfolio_investment.convert_currency(@portfolio_investment.investment_instrument.currency, @portfolio_investment.fund.currency, @portfolio_investment.base_amount_cents, @portfolio_investment.investment_date))
      expect(@portfolio_investment.amount_cents).not_to eq(@portfolio_investment.base_amount_cents)
    end
    expect(@portfolio_investment.portfolio_company_name).to eq(@new_portfolio_investment.portfolio_company_name)
    expect(@portfolio_investment.investment_instrument.name).to eq(@investment_instrument.name)
  end

  Then('I should see the portfolio investment details on the details page') do
    expect(page).to have_content(@fund.name)
    expect(page).to have_content(@entity.name)
    expect(page).to have_content(@portfolio_investment.investment_date.strftime("%d/%m/%Y"))
    expect(page).to have_content(@portfolio_investment.portfolio_company_name)
    expect(page).to have_content(@portfolio_investment.quantity)
    expect(page).to have_content(@portfolio_investment.investment_instrument)
    expect(page).to have_content( money_to_currency @portfolio_investment.amount )
    expect(page).to have_content( money_to_currency @portfolio_investment.base_amount ) if @portfolio_investment.investment_instrument.currency != @portfolio_investment.fund.currency
  end

  Then('The PI should have a valuation attached') do
    puts "Checking valuation for PI #{@portfolio_investment.inspect}"
    @portfolio_investment.valuation.should_not be_nil
  end

  Given('there are {string} portfolio investments {string}') do |count, args|
    (1..count.to_i).each do |i|
      pi = FactoryBot.build(:portfolio_investment, entity: @entity, fund: @fund, investment_instrument: @investment_instrument)
      key_values(pi, args)
      result = PortfolioInvestmentCreate.wtf?(portfolio_investment: pi)
      # binding.pry if result.failure?
      expect(result.success?).to eq(true)
      puts "\n#########PortfolioInvestment##########\n"
      puts pi.to_json
    end

  end

  Then('an aggregate portfolio investment should be created') do
    @api = AggregatePortfolioInvestment.last
    expect(@api.quantity).to eq(PortfolioInvestment.all.sum(:quantity))
    expect(@api.bought_quantity).to eq(PortfolioInvestment.buys.sum(:quantity))
    expect(@api.bought_amount_cents).to eq(PortfolioInvestment.buys.sum(:net_bought_amount_cents))
    expect(@api.sold_quantity).to eq(PortfolioInvestment.sells.sum(:quantity))
    expect(@api.sold_amount_cents).to eq(PortfolioInvestment.sells.sum(:net_amount_cents))
    quantity = PortfolioInvestment.buys.sum(:quantity)
    expect(@api.avg_cost_cents.round).to eq((PortfolioInvestment.buys.sum(:amount_cents) / quantity).round(0)) if quantity > 0
  end

  Then('I should see the aggregate portfolio investment details on the details page') do
    visit(aggregate_portfolio_investment_path(@api))
    expect(page).to have_content(@fund.name)
    expect(page).to have_content(@api.portfolio_company_name)
    expect(page).to have_content(@api.quantity)
    expect(page).to have_content(@api.bought_quantity)
    expect(page).to have_content( money_to_currency @api.bought_amount)
    expect(page).to have_content(@api.sold_quantity)
    expect(page).to have_content( money_to_currency @api.sold_amount)
    expect(page).to have_content( money_to_currency @api.avg_cost)
  end




Then('an aggregate portfolio investment should not be created') do
  expect(AggregatePortfolioInvestment.count).to eq(0)
end

Then('the aggregate portfolio investment should have the right rollups') do
  @api = AggregatePortfolioInvestment.last
  expect(@api.quantity).to eq(PortfolioInvestment.buys.sum(:net_quantity))
  expect(@api.ex_expenses_amount_cents).to eq(PortfolioInvestment.sum(:ex_expenses_amount_cents))
  expect(@api.transfer_amount_cents).to eq(PortfolioInvestment.sum(:transfer_amount_cents))
  expect(@api.transfer_quantity).to eq(PortfolioInvestment.sum(:transfer_quantity))
  expect(@api.cost_of_remaining_cents).to eq(PortfolioInvestment.sum(:cost_of_remaining_cents))
  expect(@api.unrealized_gain_cents).to eq(PortfolioInvestment.sum(:unrealized_gain_cents))
  expect(@api.gain_cents).to eq(PortfolioInvestment.sum(:gain_cents))
  expect(@api.fmv_cents).to eq(PortfolioInvestment.sum(:fmv_cents))
  expect(@api.sold_amount_cents).to eq(PortfolioInvestment.sells.sum(:amount_cents))
  expect(@api.sold_quantity).to eq(PortfolioInvestment.sells.sum(:quantity))
  expect(@api.bought_amount_cents).to eq(PortfolioInvestment.buys.sum(:amount_cents))
  expect(@api.net_bought_amount_cents).to eq(PortfolioInvestment.buys.sum(:net_bought_amount_cents))
  expect(@api.bought_quantity).to eq(PortfolioInvestment.buys.sum(:quantity))
  expect(@api.instrument_currency_fmv_cents).to eq(PortfolioInvestment.buys.sum(:instrument_currency_fmv_cents))
  expect(@api.instrument_currency_cost_of_remaining_cents).to eq(PortfolioInvestment.buys.sum(:instrument_currency_cost_of_remaining_cents))
  expect(@api.instrument_currency_unrealized_gain_cents).to eq(PortfolioInvestment.buys.sum(:instrument_currency_unrealized_gain_cents))
end


Given('there is a valuation {string} for the portfolio company') do |args|
  @portfolio_company = @entity.investors.portfolio_companies.last
  @valuation = FactoryBot.build(:valuation, entity: @entity, owner: @portfolio_company, investment_instrument: @investment_instrument, valuation_date: Date.today)
  key_values(@valuation, args)
  @valuation.save!
end

Given('the portfolio companies have investment instruments {string}') do |args|
  @entity.investors.portfolio_companies.each do |pc|
    @investment_instrument = FactoryBot.build(:investment_instrument, entity: @entity, portfolio_company: pc)
    key_values(@investment_instrument, args)
    @investment_instrument.save!
  end
end

Then('the fmv must be calculated for the portfolio') do
  PortfolioInvestment.all.each do |pi|
    if pi.buy?
      expect(pi.net_quantity).to eq(pi.quantity + pi.sold_quantity - pi.transfer_quantity)
      expect(pi.fmv_cents).to eq((pi.net_quantity * @valuation.per_share_value_in(pi.fund.currency, pi.investment_date)))
    else
      expect(pi.net_quantity).to eq(pi.quantity)
      expect(pi.fmv_cents).to eq(0)
      expect(pi.gain_cents).to eq(pi.amount_cents.abs + pi.cost_of_sold_cents)
    end
  end
end

Given('The old valuations are deleted') do
  Valuation.all[0..-2].each do |val|
    visit(valuation_path(val))
    click_on("Delete")
    click_on("Proceed")
    # Was sleep 0.5 per valuation plus sleep 1 after the loop: wait for the destroy redirect's
    # flash instead - capped at that same 1.5 s per delete and not asserted (a refused delete
    # shows "could not be destroyed", also matched), so it is never stricter
    page.has_content?(/Valuation (was successfully destroyed|could not be destroyed)/, wait: 1.5)
  end
end

Then('There should be {string} portfolio investments created') do |count|
  expect(PortfolioInvestment.count).to eq(count.to_i)
end

Then('the portfolio investments must have the data in the sheet') do
  file = File.open("./public/sample_uploads/#{@import_file}", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  portfolio_investments = @fund.portfolio_investments.include_proforma.order(id: :asc).to_a
  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row

    # create hash from headers and cells
    user_data = [headers, row].transpose.to_h
    pi = portfolio_investments[idx-1]
    puts "Checking import of #{pi.portfolio_company_name}"
    ap pi
    expect(pi.portfolio_company_name).to eq(user_data["Portfolio Company Name"].strip)
    expect(pi.fund.name).to eq(user_data["Fund"])
    expect(pi.ex_expenses_base_amount_cents).to eq(user_data["Amount (Excluding Expenses)"].to_d * 100)
    expect(pi.base_amount_cents).to eq(pi.ex_expenses_base_amount_cents + pi.expense_cents)
    if pi.investment_instrument.currency != pi.fund.currency
      expect(pi.amount_cents).to eq(pi.convert_currency(pi.investment_instrument.currency, pi.fund.currency, pi.base_amount_cents, pi.investment_date))
    end
    expect(pi.quantity).to eq(user_data["Quantity"].to_d)
    expect(pi.investment_instrument.name).to eq(user_data["Instrument"])
    expect(pi.investment_instrument.investment_domicile).to eq(user_data["Investment Domicile"])
    expect(pi.notes).to eq(user_data["Notes"])
    expect(pi.investment_date).to eq(Date.local_parse(user_data["Investment Date"].to_s))
    expect(pi.properties["custom_field_1"]).to eq(user_data["Custom Field 1"])
    expect(pi.import_upload_id).to eq(ImportUpload.last.id)
  end

end


Given('Given I upload {string} file for portfolio companies of the fund') do |file|
  @import_file = file
  visit(new_import_upload_path("import_upload[entity_id]": @fund.entity_id, "import_upload[owner_id]": @fund.id, "import_upload[owner_type]": "Fund", "import_upload[import_type]": "Valuation"))
  fill_in('import_upload_name', with: "Test Upload")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{@import_file}"), make_visible: true)
  wait_for_upload("./public/sample_uploads/#{@import_file}") # JS direct-upload to /upload; returns once it lands (was sleep 4)
  click_on("Save")
  expect(page).to have_content("Import Upload:", wait: 15)  # wait for save redirect
  ImportUploadJob.perform_now(ImportUpload.last.id)
  @import_upload = ImportUpload.last
  expect(@import_upload.failed_row_count).to eq(0)
end

Then('There should be {string} valuations created') do |count|
  expect(Valuation.count).to eq(count.to_i)
end

Then('the valuations must have the data in the sheet') do
  file = File.open("./public/sample_uploads/#{@import_file}", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  valuations = @entity.valuations.order(id: :asc).to_a
  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row

    # create hash from headers and cells
    user_data = [headers, row].transpose.to_h
    val = valuations[idx-1]
    puts "Checking import of #{val.owner.investor_name}"
    expect(val.investment_instrument.name).to eq(user_data["Instrument"].strip)
    expect(val.valuation_date).to eq(Date.local_parse(user_data["Valuation Date"].to_s))
    expect(val.per_share_value_cents).to eq(user_data["Per Share Value"].to_d * 100)
    expect(val.owner.investor_name).to eq(user_data["Portfolio Company"].strip)
    expect(val.import_upload_id).to eq(ImportUpload.last.id)
  end
end


Then('there must be {string} portfolio attributions created') do |count|
  expect(PortfolioAttribution.count).to eq(count.to_i)
  PortfolioAttribution.all.each do |pa|
    ap pa
    expect(pa.sold_pi.sell?).to eq(true)
    expect(pa.sold_pi.cost_of_sold_cents).to eq(PortfolioAttribution.all.map{|x| x.quantity * x.bought_pi.cost_cents}.sum)
    expect(pa.sold_pi.gain_cents).to eq(pa.sold_pi.amount_cents + pa.sold_pi.cost_of_sold_cents)
    expect(pa.bought_pi.buy?).to eq(true)
    expect(pa.bought_pi.sold_quantity).to eq(pa.quantity)
    expect(pa.bought_pi.net_quantity).to eq(pa.bought_pi.quantity + pa.bought_pi.sold_quantity)
    expect(pa.sold_pi.quantity).to be_within(0.0001).of(PortfolioAttribution.sum(:quantity))
  end
end

Then('the aggregate portfolio investments must have cost of sold computed') do
  @fund.reload
  @fund.portfolio_investments.sells.each do |pi|
    api = pi.aggregate_portfolio_investment
    puts "Cost: #{api.cost_of_remaining_cents} = Bought Amount: #{api.bought_amount} - Cost of sold: #{api.cost_of_sold}"
    expect(api.cost_of_sold_cents).to eq(api.portfolio_investments.sells.sum(:cost_of_sold_cents))
    # binding.pry if api.cost_of_remaining_cents != api.bought_amount_cents + api.cost_of_sold_cents
    expect(api.cost_of_remaining_cents).to eq(api.bought_amount_cents + api.cost_of_sold_cents)
  end
end


Given('I create a new stock adjustment {string}') do |args|
  puts "#### #{args}"
  @orig_portfolio_investments = PortfolioInvestment.includes(portfolio_company: :valuations).all.to_a
  @orig_portfolio_attributions = PortfolioAttribution.all.to_a

  @stock_adjustment = StockAdjustment.new(portfolio_company: @investor, entity_id: @investor.entity_id, user_id: User.first.id, investment_instrument: @investment_instrument)
  key_values(@stock_adjustment, args)
  # No sleep(2): apply_stock_adjustment's StockAdjustmentJob.perform_later runs inline in test,
  # so save! returns with the valuations already adjusted
  @stock_adjustment.save!
end

Then('the valuations must be adjusted') do
  expect((@valuation.per_share_value_cents / @stock_adjustment.adjustment).round(0)).to eq(@valuation.reload.per_share_value_cents.round(0))
end

Then('the Portfolio investments must be adjusted') do
  @current_portfolio_investments = PortfolioInvestment.all
  @orig_portfolio_investments.each_with_index do |opi, idx|
    ap opi

    cpi = @current_portfolio_investments[idx]
    # ap cpi

    expect(cpi.quantity).to eq(opi.quantity * @stock_adjustment.adjustment)
    expect(cpi.amount_cents).to eq(opi.amount_cents)
    # cpi.fmv_cents.should be_within(100).of(opi.fmv_cents)
    expect(cpi.cost_of_sold_cents).to eq(opi.cost_of_sold_cents)

    expect(cpi.net_quantity).to eq(opi.net_quantity * @stock_adjustment.adjustment)
    net_amount_cents = opi.buy? ? opi.net_quantity * opi.cost_cents : opi.amount_cents
    expect(opi.net_amount_cents).to eq(net_amount_cents)
    cpi.gain_cents.should be_within(100).of(opi.gain_cents)
  end
end

Then('the Portfolio attributions must be adjusted') do
  @current_portfolio_attributions = PortfolioAttribution.all
  @orig_portfolio_attributions.each_with_index do |opa, idx|
    cpa = @current_portfolio_attributions[idx]
    expect(cpa.quantity).to eq(opa.quantity * @stock_adjustment.adjustment)
    expect(cpa.cost_of_sold_cents).to eq(opa.cost_of_sold_cents)
  end
end


Given('Given I upload the portfolio companies') do
  visit(investors_path)
  click_on("Actions")
  click_on("Upload")
  expect(page).to have_field('import_upload_name', wait: 10)  # wait for upload form
  fill_in('import_upload_name', with: "Test Investor Upload")
  attach_file('files[]', File.absolute_path('./public/sample_uploads/portfolio_companies.xlsx'), make_visible: true)
  wait_for_upload('./public/sample_uploads/portfolio_companies.xlsx') # JS direct-upload to /upload; returns once it lands (was sleep 6)
  click_on("Save")
  expect(page).to have_content("Import Upload:", wait: 15)  # wait for save redirect
  ImportUploadJob.perform_now(ImportUpload.last.id)
end


Given('there is an investment instrument for the portfolio company {string}') do |string|
  @investment_instrument = FactoryBot.build(:investment_instrument, entity: @entity, portfolio_company: @portfolio_company)
  key_values(@investment_instrument, string)
  @investment_instrument.save!
end

Given('The user generates all fund reports for the fund') do
  %w[CorpusDetails InformationOnInvestments InfoOnInvestors SEBIReport].each do |report_name|
    visit(fund_path(@fund))
    click_button("Reports")
    # Fund Reports is a submenu of Reports
    find("#fund_reports").hover
    within("#fund_reports_menu") { click_link("All Reports") }
    click_link("New Fund Report")
    select(@fund.name, from: "fund_report_fund_id")
    select(report_name, from: "fund_report_name")
    fill_in('fund_report_start_date', with: "2020-01-01", wait: 100)
    fill_in('fund_report_end_date', with: "2024-01-01", wait: 100)
    click_button("Save")
    # Was sleep(2): the create redirect's flash (or the inline job's completion flash) means this
    # report's request is done before the loop visits the fund again. Capped at that same 2 s and
    # not asserted, so it is never stricter
    page.has_content?(/Fund report generation has started|generation completed/i, wait: 2)
  end
end

Then('There should be {string} reports created') do |string|
  # With :inline job adapter the job runs synchronously and the completion flash
  # ("Fund report generation completed...") replaces the async "will be generated"
  # flash before this assertion could catch it. Accept either message.
  expect(page).to have_content(
    /Fund report generation has started|Fund report generation completed/i,
    wait: 20
  )
  expect(FundReport.where(fund_id: @fund.id).count).to eq(string.to_i)
  SebiReportJob::ALL_REPORT_JOBS.each do |report_name|
    expect(FundReport.where(fund_id: @fund.id).pluck(:name).include?(report_name)).to eq(true)
  end
end

Then('Sebi report should be generated for the fund') do
  # doc name should include SEBI Report
  expect(Document.last.owner_id).to eq(@fund.id)
  expect(Document.last.name.include?("SEBI Report")).to eq(true)
  doc = Document.last
  ff = doc.file.download
  generated_excel =  Spreadsheet.open(Rails.root.join(ff.path))
  result_excel = Spreadsheet.open(Rails.root.join("./public/sample_uploads/result_sebi_report.xls"))
  expect(generated_excel.worksheets.count).to eq(result_excel.worksheets.count)
  generated_excel.worksheets.each_with_index do |ws, idx|
    expect(ws.name).to eq(result_excel.worksheets[idx].name)
    expect(ws.rows.count).to eq(result_excel.worksheets[idx].rows.count)
    result_sheet_rows = result_excel.worksheets[idx].rows

    ws.rows.each_with_index do |row, ridx|
      expect(row.compact).to(eq(result_sheet_rows[ridx].compact))
    end
  end
end




Given('I create a new stock conversion {string}  from {string} to {string}') do |args, from_instrument, to_instrument|

  @from_portfolio_investment = PortfolioInvestment.buys.sample
  @from_instrument = @from_portfolio_investment.investment_instrument
  # Grab the to_instrument from the portfolio company
  @to_instrument = InvestmentInstrument.new
  key_values(@to_instrument, to_instrument)
  @to_instrument = @from_portfolio_investment.portfolio_company.investment_instruments.where(name: @to_instrument.name).first

  @stock_conversion = StockConversion.new(entity_id: @entity.id, from_portfolio_investment: @from_portfolio_investment, to_instrument: @to_instrument, from_instrument: @from_instrument, fund: @fund, conversion_date: Date.today)
  key_values(@stock_conversion, args)

  expect(StockConverter.wtf?(stock_conversion: @stock_conversion).success?).to eq(true)
end

Then('the from portfolio investments must be adjusted') do
  @from_portfolio_investment.reload
  if StockConversion.where(id: @stock_conversion.id).count == 1
    puts "Checking from portfolio investment for conversions"
    expect(@from_portfolio_investment.transfer_quantity).to eq(@stock_conversion.from_quantity)
    expect(@from_portfolio_investment.transfer_amount_cents).to eq(-@stock_conversion.from_quantity * @from_portfolio_investment.cost_cents)
    expect(@from_portfolio_investment.net_quantity).to eq(@from_portfolio_investment.quantity + @from_portfolio_investment.sold_quantity - @stock_conversion.from_quantity)
    expect(@from_portfolio_investment.notes).to eq(@stock_conversion.notes)
  else
    puts "Checking from portfolio investment for reversals"
    expect(@from_portfolio_investment.transfer_quantity).to eq(0)
    expect(@from_portfolio_investment.transfer_amount_cents).to eq(0)
    expect(@from_portfolio_investment.net_quantity).to eq(@from_portfolio_investment.quantity + @from_portfolio_investment.sold_quantity)
    expect(@from_portfolio_investment.notes).to eq("")
  end
  # Check the api
  api = @from_portfolio_investment.aggregate_portfolio_investment
  expect(api.transfer_amount_cents).to eq(@from_portfolio_investment.aggregate_portfolio_investment.portfolio_investments.sum(:transfer_amount_cents))
  expect(api.cost_of_remaining_cents).to eq(api.bought_amount_cents + api.transfer_amount_cents + api.cost_of_sold_cents)
end

Then('the to portfolio investments must be created') do
  @stock_conversion.reload
  @to_portfolio_investment = @stock_conversion.to_portfolio_investment
  expect(@to_portfolio_investment.entity_id).to eq(@from_portfolio_investment.entity_id)
  expect(@to_portfolio_investment.fund_id).to eq(@from_portfolio_investment.fund_id)
  expect(@to_portfolio_investment.form_type_id).to eq(@from_portfolio_investment.form_type_id)
  expect(@to_portfolio_investment.portfolio_company_id).to eq(@from_portfolio_investment.portfolio_company_id)
  expect(@to_portfolio_investment.portfolio_company_name).to eq(@from_portfolio_investment.portfolio_company_name)
  expect(@to_portfolio_investment.investment_date).to eq(@from_portfolio_investment.investment_date)
  expect(@to_portfolio_investment.quantity).to eq(@stock_conversion.to_quantity)
  expect(@to_portfolio_investment.folio_id).to eq(@from_portfolio_investment.folio_id)
  expect(@to_portfolio_investment.capital_commitment_id).to eq(@from_portfolio_investment.capital_commitment_id)
  expect(@to_portfolio_investment.investment_instrument_id).to eq(@stock_conversion.to_instrument_id)
  expect(@to_portfolio_investment.notes).to eq(@stock_conversion.notes)
  expect(@to_portfolio_investment.base_amount_cents).to eq(@to_portfolio_investment.convert_currency(@from_portfolio_investment.investment_instrument.currency, @to_portfolio_investment.investment_instrument.currency, @from_portfolio_investment.base_cost_cents, @from_portfolio_investment.investment_date) * @stock_conversion.from_quantity)

  expect(@stock_conversion.to_portfolio_investment_id).to eq(@to_portfolio_investment.id)
end


Then('the APIs must have the right quantity post transfer') do
  AggregatePortfolioInvestment.all.each do |api|
    expect(api.quantity).to eq(api.portfolio_investments.buys.sum(:net_quantity))
    expect(api.transfer_amount_cents).to eq(api.portfolio_investments.sum(:transfer_amount_cents))
  end
end

Then('When I reverse the stock conversion') do
  expect(StockConverterReverse.wtf?(stock_conversion: @stock_conversion).success?).to eq(true)
end

Then('the to portfolio investments must be deleted') do
  expect(PortfolioInvestment.where(id: @stock_conversion.to_portfolio_investment_id).count).to eq(0)
end

Then('the stock conversion must be deleted') do
  expect(StockConversion.where(id: @stock_conversion.id).count).to eq(0)
end

When('I upload investment instruments file {string}') do |string|
  visit("/import_uploads")
  click_on("Upload")
  fill_in('import_upload_name', with: "Instrument Upload")
  select("InvestmentInstrument", from: "import_upload_import_type")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{string}"), make_visible: true)
  click_on("Save")
  expect(page).to have_content("Import Upload:")
  ImportUploadJob.perform_now(ImportUpload.last.id)
end

Then('{string} investment instruments should be created') do |count|
  count = count.to_i
  expect(InvestmentInstrument.count).to eq(count)
end

Then('I should see the investment instrument details on the import page') do
  @import_upload = ImportUpload.last
  visit(import_upload_path(@import_upload))
  expect(page).to have_content("Investment Instruments")
  InvestmentInstrument.where(import_upload_id: @import_upload.id).each do |ii|
    expect(page).to have_content(ii.name)
    expect(page).to have_content(ii.currency)
    expect(page).to have_content(ii.portfolio_company.investor_name)
  end
end

Then('the aggregate portfolio investment should have a quantity of {string}') do |quantity|
  @api = AggregatePortfolioInvestment.last
  expect(@api.quantity).to eq(quantity.to_i)
end

Then('the total number of portfolio investments with snapshots should be {string}') do |count|
  # Get all the snapshots of the fund
  fund_ids = Fund.with_snapshots.where(orignal_id: @fund.id).pluck(:id)
  # Get all the PIs including snapshots of the orignal fund
  expect(PortfolioInvestment.unscoped.with_snapshots.where(fund_id: fund_ids).count).to eq(count.to_i)
end

Given('I generate a portfolio as of report for {string}') do |string|
  @fund ||= Fund.last
  visit("/investors/portfolio_investments_report_all?fund_id=#{@fund.id}")
  fill_in('as_of', with: Time.zone.parse(string))
  click_on("Generate")
  # No sleep(1): the expectation below waits up to 20 s for the flash
  # With :inline job adapter the job runs synchronously and the completion flash
  # ("Portfolio Investment Report created") replaces the async "started" flash
  # before this assertion could catch it. Accept either message.
  expect(page).to have_content(
    /Report generation (has )?started|Portfolio Investment Report created/i,
    wait: 20
  )
end

# Drives PortfolioInvestmentsXlReportJob directly (bypassing the UI) so these email-isolation
# scenarios don't need portfolio investments/valuations set up - only a fund to own the report.
When('I run the portfolio investment report job for the fund') do
  PortfolioInvestmentsXlReportJob.perform_now(Date.today.strftime('%Y-%m-%d'), @user.id, fund_id: @fund.id)
end

# Mirrors the "Send Document" custom notifications set up in features/step_definitions/documents/document.rb,
# parameterized on subject/email_method so it can stand in for either an unrelated notification
# (email_method "send_document") or one deliberately scoped to the report's own email_method
# ("send_portfolio_investment_report").
Given('there is a Custom Notification for the entity with subject {string} for email_method {string}') do |subject, email_method|
  CustomNotification.create!(
    entity: @entity,
    owner: @entity,
    for_type: "Send Document",
    email_method: email_method,
    subject: subject,
    body: "Test notification body for #{subject}",
    enabled: true
  )
end

Then('the portfolio investment report email subject should not be {string}') do |subject|
  open_email(@user.email)
  expect(current_email).not_to be_nil, "No email delivered to #{@user.email}"
  expect(current_email.subject).not_to eq(subject)
end

Then('the portfolio investment report email subject should be {string}') do |subject|
  open_email(@user.email)
  expect(current_email).not_to be_nil, "No email delivered to #{@user.email}"
  expect(current_email.subject).to eq(subject)
end

Then('the portfolio investment report email should have an attachment') do
  open_email(@user.email)
  expect(current_email.attachments).not_to be_empty
end

# ---------------------------------------------------------------------------
# Mixed-currency Portfolio Company tab (PortfolioInvestmentAsOfReport#build_company_row).
# A company held by an INR fund and a USD fund used to die with Money::Bank::UnknownRate:
# cost_of_sold / gain / unrealized_gain were summed as raw Money, so INR + USD fell through
# to the Money gem's empty default bank instead of the entity's rates.
# ---------------------------------------------------------------------------

# The entity's only USD<->INR rates, dated today. Test entities are seeded with older default
# rates, so those are removed first - the report must use exactly this rate.
Given('the entity reports in INR with a USD to INR rate of {string} as of today') do |rate|
  @entity.update!(currency: "INR")
  ExchangeRate.where(entity_id: @entity.id, from: %w[USD INR], to: %w[USD INR]).delete_all
  ExchangeRate.create!(entity_id: @entity.id, from: "USD", to: "INR", rate: BigDecimal(rate), as_of: Time.zone.today)
  ExchangeRate.create!(entity_id: @entity.id, from: "INR", to: "USD", rate: BigDecimal(1) / BigDecimal(rate), as_of: Time.zone.today)
end

# One portfolio company with one aggregate portfolio investment in an INR fund and one in a USD
# fund. Amounts are written straight onto the APIs (no PIs): the report reads the stored columns
# when as_of is today, so this pins the exact figures the Portfolio Company row must total.
Given('a portfolio company is held by an INR fund and a USD fund') do
  inr_fund = FactoryBot.create(:fund, entity: @entity, name: "INR Holding Fund", currency: "INR")
  usd_fund = FactoryBot.create(:fund, entity: @entity, name: "USD Holding Fund", currency: "USD")

  # Same bare-bones portfolio company setup as "there is a portfolio investment record for the fund"
  pc_entity = Entity.create!(name: "Mixed Currency Co #{SecureRandom.hex(4)}", entity_type: "Investor",
                             primary_email: "pc#{SecureRandom.hex(4)}@example.com")
  @portfolio_company = Investor.new(entity: @entity, investor_entity: pc_entity,
                                    investor_name: pc_entity.name, category: "Portfolio Company")
  @portfolio_company.save!(validate: false)
  instrument = FactoryBot.create(:investment_instrument, entity: @entity, portfolio_company: @portfolio_company)

  # INR fund first, so the old code summed an INR Money and then tried to add a USD Money to it
  { inr_fund => 100, usd_fund => 1 }.each do |fund, scale|
    AggregatePortfolioInvestment.new(
      fund:, entity: @entity, portfolio_company: @portfolio_company, investment_instrument: instrument,
      bought_quantity: 10, quantity: 10,
      bought_amount_cents: 10_000_00 * scale, cost_of_sold_cents: 1_000_00 * scale,
      gain_cents: 500_00 * scale, unrealized_gain_cents: 200_00 * scale,
      fmv_cents: 12_000_00 * scale, cost_of_remaining_cents: 9_000_00 * scale
    ).save!(validate: false)
  end
end

When('I run the portfolio investment report job for the portfolio company') do
  PortfolioInvestmentsXlReportJob.perform_now(Time.zone.today.strftime('%Y-%m-%d'), @user.id, portfolio_company_id: @portfolio_company.id)
end

When('I run the portfolio investment report job for all portfolio companies') do
  PortfolioInvestmentsXlReportJob.perform_now(Time.zone.today.strftime('%Y-%m-%d'), @user.id)
end

# Reads the saved report's "Portfolio Company" tab. Expected INR figures = INR fund amount +
# USD fund amount x rate, e.g. FIFO cost = 100,000 + 1,000 x 80 = 180,000.
Then('the portfolio company row of the saved report should be in INR converted at {string}') do |rate|
  rate = BigDecimal(rate)
  doc = @portfolio_company.documents.where("name LIKE ?", "Portfolio Investments Report%").last
  expect(doc).to be_present, "No portfolio investment report saved for #{@portfolio_company.investor_name}"
  sheet = Roo::Spreadsheet.open(doc.file.download.path).sheet("Portfolio Company")
  headers = sheet.row(1)
  row = headers.zip(sheet.row(2)).to_h

  expect(row["Portfolio Company"]).to eq(@portfolio_company.investor_name)
  # Labelled with the report currency, not the currency of the last fund in the loop (USD)
  expect(row["Currency"]).to eq("INR")
  { "Bought Amount" => 10_000, "FIFO Cost" => 1_000, "Realized Gain" => 500,
    "Unrealized Gain" => 200, "FMV" => 12_000, "Cost of Remaining" => 9_000 }.each do |col, usd_amount|
    expected = (usd_amount * 100) + (usd_amount * rate)
    expect(row[col].to_d).to be_within(BigDecimal("0.01")).of(expected), "#{col}: got #{row[col]}, expected #{expected}"
  end
end

# The "all companies" branch used to call an undefined `folder` and raise NameError.
Then('the all-companies portfolio investment report should be saved in the entity Reports folder') do
  doc = @entity.documents.where("name LIKE ?", "Portfolio Investments Report - All%").last
  expect(doc).to be_present, "No all-companies portfolio investment report saved for the entity"
  expect(doc.folder.name).to eq("Reports")
  expect(doc.file).to be_present
end

Then('the portfolio as of report should be generated for the date {string} with expected data') do |string|
  @report = Document.last
  file = @report.file.download
  data = Roo::Spreadsheet.open(file.path)
  result_excel = Roo::Spreadsheet.open("./public/result_portfolio_as_of_report_#{string.gsub('/','')}.xlsx")

  data.sheets.each do |sheet|
    worksheet = data.sheet(sheet)

    worksheet.each_with_index do |row, idx|
      expected_row = result_excel.sheet(sheet).row(idx + 1)
      # Compare element-wise with tolerance for numeric values
      row.each_with_index do |cell, col_idx|
        expected = expected_row[col_idx]
        if cell.is_a?(Numeric) && expected.is_a?(Numeric)
          expect(cell.to_d).to be_within(BigDecimal('0.01')).of(expected.to_d)
        else
          expect(cell).to eq(expected)
        end
      end
    end
  end
end


Given('I go to view the fund') do
  @fund ||= Fund.last
  visit(fund_path(@fund))
end

Given('I click on {string}') do |string|
  click_on(string)
end

Given('I fill the scenario form') do
  @scenario_name = "Test Scenario #{rand(1000)}"
  fill_in('portfolio_scenario_name', with: @scenario_name)
end

Given('I fill the new scenario investment form') do
  @investment_name = "Test Investment #{rand(1000)}"
  @portfolio_company ||= @entity.investors.portfolio_companies.first
  @investment_instrument ||= @portfolio_company.investment_instruments.first
  @date = Date.today - rand(100).days
  fill_in('scenario_investment_transaction_date', with: @date)
  select(@portfolio_company.investor_name, from: "scenario_investment_portfolio_company_id")
  select(@investment_instrument.name, from: "scenario_investment_investment_instrument_id")
  @price = 1000 + rand(2000)
  @quantity = 100 + rand(200)
  fill_in('scenario_investment_price', with: @price)
  fill_in('scenario_investment_quantity', with: @quantity)
  @notes = "Test investment notes #{rand(1000)}"
  fill_in('scenario_investment_notes', with: @notes)
end

Given('I fill the new scenario investment form with different Portfolio Company') do
  @investment_name = "Test Investment #{rand(1000)}"
  @portfolio_company = @entity.investors.portfolio_companies.last
  @investment_instrument = @portfolio_company.investment_instruments.first
  unless @investment_instrument
    @investment_instrument = InvestmentInstrument.last.dup
    @investment_instrument.portfolio_company = @portfolio_company
    @investment_instrument.save!
  end
  @date = Date.today - rand(100).days
  fill_in('scenario_investment_transaction_date', with: @date)
  select(@portfolio_company.investor_name, from: "scenario_investment_portfolio_company_id")
  select(@investment_instrument.name, from: "scenario_investment_investment_instrument_id")
  @price = 1000 + rand(2000)
  @quantity = 100 + rand(200)
  fill_in('scenario_investment_price', with: @price)
  fill_in('scenario_investment_quantity', with: @quantity)
  @notes = "Test investment notes #{rand(1000)}"
  fill_in('scenario_investment_notes', with: @notes)
end

Then('I should see the new investment added on the portfolio scenarios page') do
  expect(page).to have_content(money_to_currency(@price))
  expect(page).to have_content(@portfolio_company.investor_name)
  expect(page).to have_content(@notes)
  expect(page).to have_content(@date.strftime("%d/%m/%Y"))
end

Given('I partally fill the new scenario investment form') do
  @date = Date.today - rand(100).days
  fill_in('scenario_investment_transaction_date', with: @date)
end

Then('I should see the errors on the same page') do
  expect(page).to have_content("Portfolio company must exist")
  expect(page).to have_content("Investment instrument must exist")
  expect(page).to have_content("Price cents must be greater than 0")
end

Given('I go to API show page') do
  @api ||= AggregatePortfolioInvestment.last
  visit(aggregate_portfolio_investment_path(@api))
end

Given('I fill in the new investment form') do
  @date = Date.today - rand(100).days
  fill_in("portfolio_investment_investment_date", with: @date)
  @amount = 1000 + rand(1000)
  fill_in("portfolio_investment_ex_expenses_base_amount", with: @amount)
  @quantity = 10 + rand(10)
  fill_in("portfolio_investment_quantity", with: @quantity)
  @notes = "Test investment notes #{rand(1000)}"
  fill_in("portfolio_investment_notes", with: @notes)
end


Then('I should see the PI details on the details page') do
  @portfolio_investment = PortfolioInvestment.last
  @api = @portfolio_investment.aggregate_portfolio_investment
  expect(page).to have_content(@portfolio_investment.portfolio_company.to_s)
  expect(page).to have_content(@portfolio_investment.investment_instrument.to_s)
  expect(page).to have_content(@date.strftime("%d/%m/%Y"))
  expect(page).to have_content(@quantity)
  expect(page).to have_content(money_to_currency(@amount))
  expect(page).to have_content(@notes)
end

Given('I fill in the new investment form with different Portfolio Company') do
  @portfolio_company = Investor.portfolio_companies.second
  @api = AggregatePortfolioInvestment.where(portfolio_company_id: @portfolio_company.id).first
  @investment_instrument = @portfolio_company.investment_instruments.first
  select(@portfolio_company.name, from: "portfolio_investment_portfolio_company_id")
  # Was sleep(1). Picking the company swaps the instrument select over XHR; wait for the new one
  # (same as the "New Investment" step above), or `select` grabs the old select's detached node
  expect(page).to have_select("portfolio_investment_investment_instrument_id", with_options: [@investment_instrument.name])
  select(@investment_instrument.name, from: "portfolio_investment_investment_instrument_id")
  @date = Date.today - rand(100).days
  fill_in("portfolio_investment_investment_date", with: @date)
  @amount = 1000 + rand(1000)
  fill_in("portfolio_investment_ex_expenses_base_amount", with: @amount)
  @quantity = 10 + rand(10)
  fill_in("portfolio_investment_quantity", with: @quantity)
  @notes = "Test investment notes #{rand(1000)}"
  fill_in("portfolio_investment_notes", with: @notes)
end

Then('The Portfolio Scenario should run successfully') do
  page.execute_script('window.scrollTo(0, document.body.scrollHeight);')
  # This happens too quick before the redirect with notice
  # expect(page).to have_content("Portfolio Scenario: #{@scenario_name} has been run successfully.", wait: 5)
  expect(page).to have_content("XIRR")
  expect(page).to have_content("MOIC")
  expect(page).to have_content("Portfolio Company Metrics")
end

Then('The Portfolio Scenario Should be finalized') do
  @portfolio_scenario ||= PortfolioScenario.where(name: @scenario_name).last
  expect(page).to have_content("Finalization enqueued for #{@scenario_name}")
  # This happens too quick before the redirect with notice
  # expect(page).to have_content("Fund ratios for #{@scenario_name} were successfully created.", wait: 5)
  page.execute_script('window.scrollTo(0, document.body.scrollHeight);')
  expect(@portfolio_scenario.fund_ratios.count).to be > 0
  portfolio_companies_ids = @portfolio_scenario.fund.portfolio_investments.pluck(:portfolio_company_id).uniq
  per_company_fund_ratios = 2
  # XIRR MOIC DPI RVPI TVPI
  fund_ratios_count = 5
  expect(@portfolio_scenario.fund_ratios.count).to eq((portfolio_companies_ids.count * per_company_fund_ratios) + fund_ratios_count)
  @portfolio_scenario.fund_ratios.each do |fr|
    expect(fr.end_date).to be_present
  end
  expect(page).to have_content("Fund Ratios")
end

Then('The Portfolio Scenario Should be finalized in tracking currency') do
  @portfolio_scenario ||= PortfolioScenario.where(name: @scenario_name).last
  expect(page).to have_content("Finalization enqueued for #{@scenario_name}")
  # This happens too quick before the redirect with notice
  # expect(page).to have_content("Fund ratios for #{@scenario_name} were successfully created.", wait: 5)
  page.execute_script('window.scrollTo(0, document.body.scrollHeight);')
  expect(@portfolio_scenario.fund_ratios.count).to be > 0
  portfolio_companies_ids = @portfolio_scenario.fund.portfolio_investments.pluck(:portfolio_company_id).uniq
  per_company_fund_ratios = 4
  # XIRR MOIC DPI RVPI TVPI in normal and tracking currency
  fund_ratios_count = 10
  expect(@portfolio_scenario.fund_ratios.count).to eq((portfolio_companies_ids.count * per_company_fund_ratios) + fund_ratios_count)
  expect(page).to have_content("Fund Ratios")
  # Half the fund ratios should be in USD
  expect(@portfolio_scenario.fund_ratios.where("name like ?", "%(USD)").count).to eq(@portfolio_scenario.fund_ratios.count / 2)
  @portfolio_scenario.fund_ratios.each do |fr|
    expect(fr.end_date).to be_present
  end
end
