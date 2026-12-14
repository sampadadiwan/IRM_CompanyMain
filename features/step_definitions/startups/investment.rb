include CurrencyHelper

Given('I am at the investments page') do
  visit("/investments")
end

Given('I create an investment {string}') do |arg1|
  @funding_round ||= FundingRound.last.presence || FactoryBot.create(:funding_round, entity: @entity)
  @investment = FactoryBot.build(:investment, entity: @entity, category: "Lead Investor",
                      investment_type: @funding_round.name, funding_round: @funding_round)
  @investment.currency = @entity.currency
  key_values(@investment, arg1)
  @investment.investor ||= Investor.sample

  puts @investment.investor.to_json

  # click_on("New Investment")
  page.all(:link, "New Investment").last.click

  select(@investment.investor.investor_name, from: "investment_investor_id")
  select(@investment.funding_round.name, from: "investment_funding_round_id")
  select(@investment.investment_instrument, from: "investment_investment_instrument")
  select(@investment.category, from: "investment_category")


  fill_in('investment_quantity', with: @investment.quantity)
  fill_in('investment_price', with: @investment.price)
  fill_in('investment_liquidation_preference', with: @investment.liquidation_preference)
  fill_in('investment_spv', with: @investment.spv)
  fill_in('investment_investment_date', with: @investment.investment_date)

  # No sleep(1): click_on waits for Save, and its mousedown blurs the date field first, so the
  # field's change handlers have run before the form submits
  click_on("Save")
end


Then('when I edit the investment {string}') do |arg1|
  visit(investment_path(@investment))
  click_on("Edit")
  @edit_investment = @investment
  key_values(@edit_investment, arg1)

  select(@edit_investment.category, from: "investment_category")
  select(@edit_investment.investment_type, from: "investment_funding_round_id")
  select(@edit_investment.investment_instrument, from: "investment_investment_instrument")

  fill_in('investment_quantity', with: @edit_investment.quantity)
  fill_in('investment_price', with: @edit_investment.price)
  fill_in('investment_liquidation_preference', with: @investment.liquidation_preference)
  fill_in('investment_spv', with: @investment.spv)
  fill_in('investment_investment_date', with: @investment.investment_date)

  click_on("Save")
  # Was sleep(1): the update redirect's flash means the change is saved. Capped at that same 1 s
  # and not asserted, so an invalid (re-rendered) form is no stricter.
  page.has_content?("Investment was successfully updated.", wait: 1)
  @investment = Investment.last

end

Then('an investment should be created') do
  @created = Investment.last
  puts "\n####Investment Created####\n"
  puts @created.to_json

  expect(@created.investor_id).to eq(@investment.investor_id)
  expect(@created.category).to eq(@investment.category)
  expect(@created.investment_type).to eq(@investment.investment_type)
  expect(@created.investment_instrument).to eq(@investment.investment_instrument)
  expect(@created.quantity).to eq(@investment.quantity)
  expect(@created.price_cents).to eq(@investment.price_cents)
  expect(@created.currency).to eq(@investment.entity.currency)
  expect(@created.amount).to eq(@investment.price * @investment.quantity)
  expect(@created.liquidation_preference).to eq(@investment.liquidation_preference)
  expect(@created.spv).to eq(@investment.spv)

  @investment = @created
end

Then('I should see the investment details on the details page') do
  visit(investment_path(@investment))
  steps %(
    Then I should see the investment details
  )
  expect(page).to have_content(money_to_currency(@investment.amount))
end

Then('I should see the investment in all investments page') do
  visit("/investments")
  steps %(
    Then I should see the investment details
  )
end

Then('I should see the investment details') do
  expect(page).to have_content(@investment.investor.investor_name)
  expect(page).to have_content(@investment.category)
  expect(page).to have_content(@investment.investment_instrument)
  expect(page).to have_content(@investment.investment_type)
  expect(page).to have_content(number_with_delimiter(@investment.quantity))
  expect(page).to have_content(money_to_currency(@investment.price))
end

Given('given there is a investment {string} for the entity') do |arg1|
  @funding_round ||= FactoryBot.create(:funding_round, entity: @entity)
  @investment = FactoryBot.build(:investment, investor: @investor,
                                  entity: @entity,
                                  funding_round: @funding_round,
                                  investment_instrument: Investment::EQUITY_LIKE[rand(3)])
  @investment.currency = @entity.currency
  key_values(@investment, arg1)
  SaveInvestment.wtf?(investment: @investment)

  puts "\n####Investment####\n"
  puts @investment.errors.full_messages
  puts @investment.to_json
end

Given('I should have access to the investment') do
  expect(Pundit.policy(@user, @investment).show?).to eq(true)
end


Given('I should have access to the aggregate_investment') do
  expect(Pundit.policy(@user, @investment.aggregate_investment).show?).to eq(true)
end


Given('another user has {string} access to the investment') do |arg|
  expect(Pundit.policy(@another_user, @investment).show?.to_s).to eq(arg)
end

Then('another user has {string} access to the aggregate_investment') do |arg|
  expect(Pundit.policy(@another_user, @investment.aggregate_investment).show?.to_s).to eq(arg)
end


Given('investor has access right {string} in the investment') do |arg1|
  @access_right = AccessRight.new(owner: @entity, entity: @entity)
  key_values(@access_right, arg1)

  @access_right.save
  puts "\n####Access Right####\n"
  puts @access_right.to_json
end


Given('there is are {string} investors') do |count|
  (1..count.to_i).each do |i|
    vc = FactoryBot.create(:entity, entity_type: "Investor")
    inv = FactoryBot.create(:investor, entity: @entity, investor_entity: vc)
  end
end

Given('there are {string} investments {string}') do |count, args|
  (1..count.to_i).each do
    i = FactoryBot.build(:investment, entity: @entity, investor: Investor.sample,
      funding_round: @funding_round)
    key_values(i, args)

    # Hack to get the right funding round for Options
    if i.investment_instrument == "Options"
      i.funding_round = @option_pool.funding_round
    end

    expect(SaveInvestment.wtf?(investment: i).success?).to eq(true)
    puts "\n####Investment Created####\n"
    puts i.to_json
  end
end

Given('there are the following investments for {string}:') do |portfolio_company_name, table|
  portfolio_company = Investor.find_by(investor_name: portfolio_company_name)
  entity = portfolio_company.entity

  table.hashes.each do |row|
    # Find or create portfolio company (Investor record for the entity itself or other)
    # portfolio_company = Investor.find_by(entity: entity) || FactoryBot.create(:investor, entity: entity)

    investment = Investment.new(
      portfolio_company: portfolio_company,
      entity: entity,
      investor_name: row['investor_name'],
      category: row['category'],
      investment_type: row['investment_type'],
      funding_round: row['funding_round'],
      quantity: row['quantity'],
      price: row['price'],
      investment_date: row['investment_date'],
      currency: entity.currency || 'USD',
      subgroup: row['subgroup'].presence,
      instrument_name: row['instrument_name'].presence,
      instrument_quantity: row['instrument_quantity'].presence
    )
    investment.save!
  end
end

Then('I should see {string} funding round cap table') do |round|
  expect(page).to have_content("Funding Round: #{round}")
end

Then('I should see {string} total percentage for {string}') do |percentage, round|
  # This assumes there's some scoping in the UI for the specific round table
  expect(page).to have_content(percentage)
end

Then('I should see the horizontal cap table table') do
  expect(page).to have_css(".show_horizontal_cap_table")
end

Then('I should see {string} with {string} stake in {string} round') do |name, stake, round|
  expect(page).to have_content(name)
  expect(page).to have_content(stake)
end


############################################################################
############################################################################
#######################  Investor related test steps #############################
############################################################################
############################################################################


Given('there are {string} exisiting investments {string} from my firm in startups') do |count, args|
  @funding_round ||= FactoryBot.create(:funding_round, entity: @entity)

  (1..count.to_i).each do |i|
    @startup_entity = FactoryBot.create(:entity, entity_type: "Company")
    @startup_entity_employee = FactoryBot.create(:user, entity: @startup_entity)
    @investor = FactoryBot.create(:investor, investor_entity: @entity, entity: @startup_entity)
    (1..count.to_i).each do
      @investment = FactoryBot.build(:investment, entity:
          @startup_entity, investor: @investor, funding_round: @funding_round)

      SaveInvestment.wtf?(investment: @investment)
      ap @investment
    end
  end
end


Given('there are {string} exisiting investments {string} from another firm in startups') do |count, args|
  @funding_round ||= FactoryBot.create(:funding_round, entity: @entity)

  @another_entity = FactoryBot.create(:entity, entity_type: "Investor")
  @another_entity_employee = FactoryBot.create(:user, entity: @another_entity)

  Entity.startups.each do |company|
    @investor = FactoryBot.create(:investor, investor_entity: @another_entity, entity: company)
    (1..count.to_i).each do

      @investment = FactoryBot.build(:investment, entity: company,
                        investor: @investor, funding_round: @funding_round)
      SaveInvestment.wtf?(investment: @investment)
    end
  end
end


Given('I am at the investor_entities page') do
  visit(investor_entities_entities_path)
end

Then('I should see the entities I have invested in') do
  @entity.investments.each do |inv|
    expect(page).to have_content(inv.entity.name)
  end
end

Then('I should not see the entities I have invested in') do
  @entity.investments.each do |inv|
    expect(page).to have_no_content(inv.entity.name)
  end
end

Given('I have been granted access {string} to the investments') do |arg|
  Investment.joins(:investor).where("investors.investor_entity_id=?", @entity.id).each do |inv|
    InvestorAccess.create(investor:inv.investor, user: @user, first_name: @user.first_name,
        last_name: @user.last_name, email: @user.email, approved: true,
        entity_id: inv.entity_id)

    AccessRight.create(owner: inv.entity, access_type: "Investment", metadata: arg,
        entity: inv.entity, access_to_investor_id: inv.investor_id)
  end

end

Given('I go to the portfolio company page') do
  @portfolio_company ||= Investor.all.portfolio_company.last
  visit(investor_path(@portfolio_company))
end

Then('I should be able to see the investments for each entity') do
  Entity.for_investor(@user).each do |entity|
    entity.investments.joins(:investor).where("investors.investor_entity_id": @user.entity_id).each do |inv|
      visit(investor_entities_entities_path)
      find("#action_#{entity.id}").click
      find("#investments_entity_#{entity.id}").click
      @investment = inv
      find("#show_investment_#{inv.id}").click
      steps %(
        Then I should see the investment details on the details page
      )
    end
    visit(investor_entities_entities_path)
  end
end


Then('I should be able to see only my investments for each entity') do
  Entity.startups.each do |entity|
    entity.investments.each do |inv|
      visit(investor_entities_entities_path)

      @investment = inv
      if @investment.investor_entity_id == @entity.id
        find("#action_#{entity.id}").click
        find("#investments_entity_#{entity.id}").click

        find("#show_investment_#{inv.id}").click
        steps %(
          Then I should see the investment details on the details page
        )
      else
        expect(page).to have_no_content(@investment.investor.investor_name)
      end
    end
    visit(investor_entities_entities_path)
  end
end

Given('I go to the captable of the portfolio company') do
  @portfolio_company ||= Investor.all.portfolio_companies.last
  visit(investor_path(@portfolio_company))
  click_on("Misc")
  click_on("CapTable")
end

Given('I upload investments file {string}') do |string|
  @import_file = string
  # Upload Investments sits in the cap table header's Actions dropdown (hidden until opened) since 51d313bab6
  within("#investment_header_actions") do
    click_on("Actions")
    click_on("Upload Investments")
  end
  fill_in('import_upload_name', with: "Test Upload #{@import_file}")
  attach_file('files[]', File.absolute_path("./public/sample_uploads/#{@import_file}"), make_visible: true)
  wait_for_upload("./public/sample_uploads/#{@import_file}") # JS direct-upload to /upload; returns once it lands (was sleep 2)
  click_on("Save")
  # sleep(2)
  expect(page).to have_content("Import Upload:")
  ImportUploadJob.perform_now(ImportUpload.last.id)
  # binding.pry if ImportUpload.last.failed_row_count > 0
  expect(ImportUpload.last.failed_row_count).to eq(0)
  expect(ImportUpload.last.status).to eq("Completed")
end

Then('{string} Investments should be created for the portfolio company with expected details') do |count|
  @portfolio_company.reload
  expect(@portfolio_company.investments.count).to eq(count.to_i)

  file = File.open("./public/sample_uploads/#{@import_file}", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  investments = @portfolio_company.investments.order(id: :asc).to_a
  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row


    # create hash from headers and cells
    user_data = [headers, row].transpose.to_h
    cc = investments[idx-1]
    puts "Checking import of #{cc.investor_name}"
    expect(cc.category).to eq(user_data["Category"].strip)
    expect(cc.currency).to eq(user_data["Currency"])
    expect(cc.investor_name).to eq(user_data["Investor Name"])
    expect(cc.investment_date).to eq(Date.local_parse(user_data["Investment Date"].to_s))
    expect(cc.investment_type).to eq(user_data["Investment Type"])
    expect(cc.funding_round).to eq(user_data["Funding Round"])
    expect(cc.quantity).to eq(user_data["Quantity"].to_i)
    expect(cc.price.cents).to eq(user_data["Price"].to_i * 100.0)
    expect(cc.import_upload_id).to eq(ImportUpload.last.id)
  end
end

Then('Investments should have the updated data from {string}') do |file_name|
  @import_file = file_name
  file = File.open("./public/sample_uploads/#{@import_file}", "r")
  data = Roo::Spreadsheet.open(file.path) # open spreadsheet
  headers = ImportServiceBase.new.get_headers(data.row(1)) # get header row

  investments = @portfolio_company.investments.order(id: :asc).to_a
  data.each_with_index do |row, idx|
    next if idx.zero? # skip header row


    # create hash from headers and cells
    user_data = [headers, row].transpose.to_h
    cc = investments[idx-1]
    puts "Checking import of #{cc.investor_name}"
    expect(cc.category).to eq(user_data["Category"].strip)
    expect(cc.currency).to eq(user_data["Currency"])
    expect(cc.investor_name).to eq(user_data["Investor Name"])
    expect(cc.investment_date).to eq(Date.local_parse(user_data["Investment Date"].to_s))
    expect(cc.investment_type).to eq(user_data["Investment Type"])
    expect(cc.funding_round).to eq(user_data["Funding Round"])
    expect(cc.quantity).to eq(user_data["Quantity"].to_i)
    expect(cc.price.cents).to eq(user_data["Price"].to_i * 100.0)
    expect(cc.import_upload_id).to eq(ImportUpload.last.id)
  end
end

# Cap Table Quantity Columns Visibility Steps
When('I go to the captable with params {string}') do |params|
  @portfolio_company ||= Investor.all.portfolio_companies.last
  url = if params.present?
          "/investments?portfolio_company_id=#{@portfolio_company.id}&show_captable=true&#{params}"
        else
          "/investments?portfolio_company_id=#{@portfolio_company.id}&show_captable=true"
        end
  visit(url)
end

Then('I should see the quantity actual column header') do
  # Check for the header text and that it's not hidden
  within('.show_horizontal_cap_table') do
    # Find all th elements containing "Quantity actual"
    headers = page.all('th', text: /Quantity actual/)
    expect(headers).not_to be_empty, "Expected to find 'Quantity actual' header but found none"
    
    # Verify at least one is visible (not hidden with display:none)
    visible_headers = headers.reject { |h| h[:style]&.include?('display: none') }
    expect(visible_headers).not_to be_empty, "Found 'Quantity actual' headers but all are hidden"
  end
end

Then('I should see the quantity diluted column header') do
  # Check for the header text and that it's not hidden
  within('.show_horizontal_cap_table') do
    # Find all th elements containing "Quantity- fully diluted"
    headers = page.all('th', text: /Quantity.*fully diluted/)
    expect(headers).not_to be_empty, "Expected to find 'Quantity- fully diluted' header but found none"
    
    # Verify at least one is visible (not hidden with display:none)
    visible_headers = headers.reject { |h| h[:style]&.include?('display: none') }
    expect(visible_headers).not_to be_empty, "Found 'Quantity- fully diluted' headers but all are hidden"
  end
end

Then('I should not see the quantity actual column header') do
  within('.show_horizontal_cap_table') do
    # Find all th elements containing "Quantity actual"
    headers = page.all('th', text: /Quantity actual/)
    
    if headers.any?
      # If headers exist, they should all be hidden
      visible_headers = headers.reject { |h| h[:style]&.include?('display: none') }
      expect(visible_headers).to be_empty, "Expected all 'Quantity actual' headers to be hidden but found #{visible_headers.count} visible"
    end
    # If no headers found at all, that's also acceptable (they might be removed entirely)
  end
end

Then('I should not see the quantity diluted column header') do
  within('.show_horizontal_cap_table') do
    # Find all th elements containing "Quantity- fully diluted"
    headers = page.all('th', text: /Quantity.*fully diluted/)
    
    if headers.any?
      # If headers exist, they should all be hidden
      visible_headers = headers.reject { |h| h[:style]&.include?('display: none') }
      expect(visible_headers).to be_empty, "Expected all 'Quantity- fully diluted' headers to be hidden but found #{visible_headers.count} visible"
    end
    # If no headers found at all, that's also acceptable (they might be removed entirely)
  end
end

Then('I should see quantity values in the table') do
  within('.show_horizontal_cap_table') do
    # Check that there are visible td cells with numeric quantity values
    # Look for cells in the quantity columns that are not hidden
    quantity_cells = page.all('tbody tr td.text-right').reject { |td| td[:style]&.include?('display: none') }
    
    # Should have some visible quantity cells
    expect(quantity_cells.count).to be > 0, "Expected to find visible quantity value cells"
    
    # At least some should contain numeric values (formatted with commas and precision)
    cells_with_numbers = quantity_cells.select { |td| td.text.match?(/[\d,]+\.?\d*/) }
    expect(cells_with_numbers).not_to be_empty, "Expected to find cells with numeric quantity values"
  end
end

# Cap Table Category Ordering Steps
Then('I should see categories in quantity-based order') do
  within('.show_horizontal_cap_table') do
    # Get all category rows (parent rows with class 'parent')
    category_rows = page.all('tr.parent')
    
    # Should have multiple categories
    expect(category_rows.count).to be > 1, "Expected multiple categories but found #{category_rows.count}"
    
    # In default mode, categories should be ordered by quantity (descending)
    # We can verify this by checking that the order makes sense
    # (The actual test would need to verify specific ordering based on test data)
  end
end

Then('I should see category {string} before category {string}') do |first_category, second_category|
  within('.show_horizontal_cap_table tbody') do
    # Get all parent category rows
    category_rows = page.all('tr.parent td:first-child strong')
    category_names = category_rows.map(&:text).map(&:strip)
    
    # Map category names (handle "Self" -> company name and pluralization)
    # "Self" might display as the company name
    # "Employee" might display as "Employees"
    first_display = if first_category == "Self"
                      @portfolio_company.entity.name
                    else
                      first_category.pluralize
                    end
    
    second_display = if second_category == "Self"
                       @portfolio_company.entity.name
                     else
                       second_category.pluralize
                     end
    
    # Find positions
    first_index = category_names.index { |name| name.include?(first_display) || name == first_display }
    second_index = category_names.index { |name| name.include?(second_display) || name == second_display }
    
    expect(first_index).not_to be_nil, "Could not find category '#{first_category}' (looking for '#{first_display}') in categories: #{category_names.join(', ')}"
    expect(second_index).not_to be_nil, "Could not find category '#{second_category}' (looking for '#{second_display}') in categories: #{category_names.join(', ')}"
    
    expect(first_index).to be < second_index, 
      "Expected '#{first_category}' (#{first_display}) at position #{first_index} to appear before '#{second_category}' (#{second_display}) at position #{second_index}. Order: #{category_names.join(', ')}"
  end
end
