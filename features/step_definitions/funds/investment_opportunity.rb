include CurrencyHelper
include ActionView::Helpers::SanitizeHelper

Given('I am at the investment_opportunities page') do
  visit(investment_opportunities_url)
end

When('I create a new investment_opportunity {string}') do |arg1|
  @investment_opportunity = FactoryBot.build(:investment_opportunity)
  key_values(@investment_opportunity, arg1)

  click_on("New opportunity")
  fill_in('investment_opportunity_company_name', with: @investment_opportunity.company_name)
  fill_in('investment_opportunity_fund_raise_amount', with: @investment_opportunity.fund_raise_amount)
  fill_in('investment_opportunity_min_ticket_size', with: @investment_opportunity.min_ticket_size)
  fill_in('investment_opportunity_last_date', with: @investment_opportunity.last_date)
  select(@investment_opportunity.currency, from: 'investment_opportunity_currency')
  find('trix-editor').click.set(@investment_opportunity.details.to_plain_text)
  click_on("Save")
end

Then('an investment_opportunity should be created') do
  db_investment_opportunity = InvestmentOpportunity.last
  expect(db_investment_opportunity.company_name).to eq(@investment_opportunity.company_name)
  expect(db_investment_opportunity.details.to_plain_text).to eq(@investment_opportunity.details.to_plain_text)
  expect(db_investment_opportunity.fund_raise_amount_cents).to eq(@investment_opportunity.fund_raise_amount_cents)
  expect(db_investment_opportunity.min_ticket_size_cents).to eq(@investment_opportunity.min_ticket_size_cents)
  expect(db_investment_opportunity.last_date).to eq(@investment_opportunity.last_date)
  expect(db_investment_opportunity.currency).to eq(@investment_opportunity.currency)
  @investment_opportunity = db_investment_opportunity
end

Then('I should see the investment_opportunity details on the details page') do
  visit(investment_opportunity_path(@investment_opportunity))
  click_tab("Details") # under the opportunity page's Overview dropdown
  expect(page).to have_content(@investment_opportunity.company_name)
  expect(page).to have_content(money_to_currency(@investment_opportunity.fund_raise_amount))
  expect(page).to have_content(money_to_currency(@investment_opportunity.min_ticket_size))
  expect(page).to have_content(I18n.l(@investment_opportunity.last_date))
  expect(page).to have_content(@investment_opportunity.currency)
  expect(page).to have_content(@investment_opportunity.details.to_plain_text)
end

Then('I should see the investment_opportunity in all investment_opportunities page') do
  visit(investment_opportunities_path)
  expect(page).to have_content(@investment_opportunity.company_name)
  expect(page).to have_content(ApplicationController.helpers.io_money(@investment_opportunity.fund_raise_amount, @investment_opportunity))
  expect(page).to have_content(ApplicationController.helpers.io_money(@investment_opportunity.min_ticket_size, @investment_opportunity))
  expect(page).to have_content(I18n.l(@investment_opportunity.last_date))
end

Given('there is an investment_opportunity {string}') do |arg1|
  @investment_opportunity = FactoryBot.build(:investment_opportunity, entity: @entity)
  key_values(@investment_opportunity, arg1)
  @investment_opportunity.save!

  puts "\n####InvestmentOpportunity####\n"
  puts @investment_opportunity.to_json
end

Given('the investors are added to the investment_opportunity') do
  @user.entity.investors.each do |inv|
    ar = AccessRight.create!(owner: @investment_opportunity, access_type: "InvestmentOpportunity",
                             access_to_investor_id: inv.id, entity: @user.entity)

    puts "\n####Granted Access####\n"
    puts ar.to_json
  end
end

When('I upload a document for the investment_opportunity') do
  visit(investment_opportunity_path(@investment_opportunity))
  # Not click_tab: the sidebar has a Documents link too
  find("a[href='#docs-tab']").click
  within("#docs-tab") { click_on "Actions" }
  click_on "New Document"
  fill_in('document_name', with: "Test IO Doc")
  # select("Document", from: "document_tag_list")
  attach_file('files[]', File.absolute_path('./public/sample_uploads/investor_access.xlsx'), make_visible: true)
  wait_for_upload('./public/sample_uploads/investor_access.xlsx') # JS direct-upload to /upload; returns once it lands (was sleep 2)
  toggle_on('document_send_email')
  click_on("Save")
  expect(page).to have_content("successfull")
  # #sleep(2)
end

Then('The document must be created with the owner set to the investment_opportunity') do
  @document = Document.last
  puts "\n####Uploaded Doc####\n"
  puts @document.to_json
  @investment_opportunity.reload
  expect(@investment_opportunity.documents.first).to eq(@document)
end

When('I create an EOI {string}') do |arg1|
  @expression_of_interest = FactoryBot.build(:expression_of_interest)
  key_values(@expression_of_interest, arg1)

  visit(investment_opportunity_path(@investment_opportunity))
  click_on "New interest"
  # Nobody is chosen for you: the investor is picked by hand
  select(Investor.find(@expression_of_interest.investor_id).investor_name, from: "expression_of_interest_investor_id")
  fill_in('expression_of_interest_amount', with: @expression_of_interest.amount.to_i)
  find('trix-editor').click.set(@expression_of_interest.details.to_plain_text)
  # sleep(2)
  click_on("Save")
  expect(page).to have_content("successfull")
  # sleep(2)
end

Then('the EOI must be created') do
  db_expression_of_interest = ExpressionOfInterest.last

  puts "\n####EOI####\n"
  puts db_expression_of_interest.to_json

  expect(db_expression_of_interest.entity_id).to eq(@investment_opportunity.entity_id)
  expect(db_expression_of_interest.investment_opportunity_id).to eq(@investment_opportunity.id)
  expect(db_expression_of_interest.investor_id).to eq(@expression_of_interest.investor_id)
  expect(db_expression_of_interest.amount_cents).to eq(@expression_of_interest.amount_cents)
  expect(db_expression_of_interest.details.to_plain_text).to eq(@expression_of_interest.details.to_plain_text)
  @expression_of_interest = db_expression_of_interest
end

Then('I should see the EOI details on the details page') do
  visit(expression_of_interest_path(@expression_of_interest))
  expect(page).to have_content(@expression_of_interest.investor.investor_name)
  expect(page).to have_content(money_to_currency(@expression_of_interest.amount))
  expect(page).to have_content(@expression_of_interest.details.to_plain_text)
  expect(page).to have_content(@expression_of_interest.user.full_name)
end

Then('I should see the EOI in all EOIs page') do
  visit(investment_opportunity_path(@investment_opportunity))
  row = find("#expression_of_interest_#{@expression_of_interest.id}")
  expect(row).to have_content(money_to_currency(@expression_of_interest.amount))
  expect(row).to have_content("Waiting")
  # The name opens the interest
  expect(row).to have_link(@expression_of_interest.investor.investor_name, href: expression_of_interest_path(@expression_of_interest))
end

Then('the investment_opportunity eoi amount should be {string}') do |amount|
  puts @investment_opportunity.reload.to_json
  expect(@investment_opportunity.eoi_amount_cents).to eq(amount.to_i)
end

Then('when the EOI is approved') do
  visit(investment_opportunity_path(@investment_opportunity))
  within("#expression_of_interest_#{@expression_of_interest.id}") do
    click_on "Actions"
    click_on "Approve"
  end
  within("#confirmModal") { click_button("Approve") }
  expect(page).to have_content("is approved")
  expect(find("#expression_of_interest_#{@expression_of_interest.id}")).to have_content("Approved")

  # sleep(1)
end

When('I add widgets for the investment_opportunity') do
  visit(investment_opportunity_path(@investment_opportunity))
  click_tab("Widgets") # under the opportunity page's Overview dropdown
  click_on("New Widget")
  fill_in('ci_widget_title', with: "Left Widget")
  select("Left", from: "ci_widget_image_placement")
  details_top_element = find("trix-editor[input='ci_widget_details_top_trix_input_ci_widget']", visible: :all, wait: 10)
  details_top_element.click.send_keys("Left Widget Intro")
  details_element = find("trix-editor[input='ci_widget_details_trix_input_ci_widget']", visible: :all, wait: 10)
  details_element.click.send_keys("Left Widget Details")
  attach_file('files[]', File.absolute_path("./public/img/logo_big.png"), make_visible: true)
  wait_for_upload("./public/img/logo_big.png") # JS direct-upload to /upload; returns once it lands (was sleep 2)
  click_on("Save")
  expect(page).to have_content("successfull")

  visit(investment_opportunity_path(@investment_opportunity))
  click_tab("Widgets") # under the opportunity page's Overview dropdown
  click_on("New Widget")
  fill_in('ci_widget_title', with: "Center Widget")
  select("Center", from: "ci_widget_image_placement")
  details_top_element = find("trix-editor[input='ci_widget_details_top_trix_input_ci_widget']", visible: :all, wait: 10)
  details_top_element.click.send_keys("Center Widget Intro")
  details_element = find("trix-editor[input='ci_widget_details_trix_input_ci_widget']", visible: :all, wait: 10)
  details_element.click.send_keys("Center Widget Details")
  attach_file('files[]', File.absolute_path("./public/img/logo_big.png"), make_visible: true)
  wait_for_upload("./public/img/logo_big.png") # JS direct-upload to /upload; returns once it lands (was sleep 2)
  click_on("Save")
  expect(page).to have_content("successfull")

  visit(investment_opportunity_path(@investment_opportunity))
  click_tab("Widgets") # under the opportunity page's Overview dropdown
  click_on("New Widget")
  fill_in('ci_widget_title', with: "Right Widget")
  select("Right", from: "ci_widget_image_placement")
  details_top_element = find("trix-editor[input='ci_widget_details_top_trix_input_ci_widget']", visible: :all, wait: 10)
  details_top_element.click.send_keys("Right Widget Intro")
  details_element = find("trix-editor[input='ci_widget_details_trix_input_ci_widget']", visible: :all, wait: 10)
  details_element.click.send_keys("Right Widget Details")
  attach_file('files[]', File.absolute_path("./public/img/logo_big.png"), make_visible: true)
  wait_for_upload("./public/img/logo_big.png") # JS direct-upload to /upload; returns once it lands (was sleep 2)
  click_on("Save")
  expect(page).to have_content("successfull")
end

When('I add track record for the investment_opportunity') do
  visit(investment_opportunity_path(@investment_opportunity))
  click_tab("Track Record") # under the opportunity page's Overview dropdown
  click_on("New Track Record")
  fill_in('ci_track_record_name', with: "Test Track Record")
  fill_in('ci_track_record_prefix', with: "good")
  fill_in('ci_track_record_value', with: "250000")
  fill_in('ci_track_record_suffix', with: "bad")
  fill_in('ci_track_record_details', with: "Track record details")
  click_on("Save")
  expect(page).to have_content("successfull")
end

When('I go to investment_opportunity preview') do
  visit(investment_opportunity_path(@investment_opportunity))
  click_on("Preview as investor")
end

Then('I can see all the investment_opportunity preview details') do
  @investment_opportunity.ci_widgets.each do |widget|
    expect(page).to have_content(widget.title)
    expect(page).to have_content(widget.details_top.gsub(%r{</?div>}, ''))
    expect(page).to have_content(widget.details.gsub(%r{</?div>}, ''))
  end
  @investment_opportunity.ci_track_records.each do |track_record|
    expect(page).to have_content(track_record.name)
    expect(page).to have_content(track_record.prefix)
    expect(page).to have_content(track_record.value)
    expect(page).to have_content(track_record.suffix)
    expect(page).to have_content(track_record.details.gsub(%r{</?div>}, ''))
  end
  @investment_opportunity.documents.each do |doc|
    expect(page).to have_content(doc.name)
  end
end

# The metric tiles are uppercased by CSS, so the visible text Capybara sees is
# "RAISE". Match case insensitively, otherwise the negative
# assertions below would pass even when the tiles are on screen.
KEY_METRIC_LABELS = [/raise/i, /min ticket/i, /last date/i].freeze

Then('I can see the investment_opportunity key metrics') do
  KEY_METRIC_LABELS.each { |label| expect(find("#key_figures")).to have_text(label) }

  expect(page).to have_content(ApplicationController.helpers.io_money(@investment_opportunity.fund_raise_amount, @investment_opportunity))
  expect(page).to have_content(ApplicationController.helpers.io_money(@investment_opportunity.min_ticket_size, @investment_opportunity))
  expect(page).to have_content(I18n.l(@investment_opportunity.last_date))
end

Then('I cannot see the investment_opportunity key metrics') do
  expect(page).to have_css(".io-preview-page-wrapper")
  expect(page).to have_no_css("#key_figures")
end

Then('I can see the investment_opportunity express interest actions') do
  expect(find("#express_interest")).to have_link("Express interest")
end

Then('I cannot see the investment_opportunity express interest actions') do
  expect(page).to have_no_link("Express interest")
  expect(page).to have_no_css("#express_interest")
end

When('the RM create an EOI {string} and the corresponding kyc {string}') do |eoi_args, kyc_args|
  @expression_of_interest = FactoryBot.build(:expression_of_interest, investment_opportunity: @investment_opportunity, investor: @investor, user: @investor.users.first)
  key_values(@expression_of_interest, eoi_args)
  @expression_of_interest.save!

  @kyc = FactoryBot.build(:investor_kyc, entity: @entity, investor: @investor, full_name: @expression_of_interest.investor_name)
  key_values(@kyc, kyc_args)
  @kyc.save

  @expression_of_interest.investor_kyc = @kyc
  @expression_of_interest.save!
end

When('a new investor should be created from the EOI') do
  @new_investor = Investor.last
  expect(@new_investor.entity_id).to eq(@expression_of_interest.entity_id)
  expect(@new_investor.investor_name).to eq(@expression_of_interest.investor_name)
  expect(@new_investor.primary_email).to eq(@expression_of_interest.investor_email)
  expect(@new_investor.category).to eq("LP")
end

Given('there is a custom notification {string} in place for the IO') do |args|
  @custom_notification = FactoryBot.build(:custom_notification, owner: @investment_opportunity, entity: @entity)
  key_values(@custom_notification, args)
  @custom_notification.save!
  puts "\n####Custom Notification####\n"
  puts @custom_notification.to_json
end

When('the {string} notification is sent') do |email_method|
  @investment_opportunity.send(email_method)
end

Then('notification should be sent {string} to the IO investors for {string}') do |sent, _email_method|
  if sent == "Yes"
    # Check if emails were sent to the investors who have the tag
    tag = @custom_notification.tag

    @investment_opportunity.investors.each do |investor|
      investor.investor_accesses.where("tags LIKE ?", "%#{tag}%").each do |ia|
        user = ia.user
        puts "# checking email for #{user.email} for investor #{investor.investor_name}"
        open_email(user.email)
        expect(current_email.subject).to include @custom_notification.subject
      end
    end
  end
end

Given('there is a custom notification with placeholders for the IO with subject {string} and email_method {string}') do |subject, email_method|
  @custom_notification = CustomNotification.create!(
    entity: @entity,
    owner: @investment_opportunity,
    email_method: email_method,
    subject: subject,
    body: "Dear {{user_full_name}}, {{company_name}} by {{fund_name}}. Unknown: {{not_a_real_placeholder}}.",
    enabled: true
  )
end

Then('the IO notification placeholders are resolved correctly') do
  @custom_notification.should_not be_nil
  tag = @custom_notification.tag

  @investment_opportunity.investors.each do |investor|
    investor.investor_accesses.where("tags LIKE ?", "%#{tag}%").each do |ia|
      user = ia.user
      open_email(user.email)
      expect(current_email).not_to be_nil
      body = current_email.body.to_s

      # Known InvestmentOpportunityMailer placeholders resolved
      expect(body).not_to include("{{user_full_name}}")
      expect(body).not_to include("{{company_name}}")
      expect(body).not_to include("{{fund_name}}")
      expect(body).to include(@investment_opportunity.company_name)
      expect(body).to include(@entity.name)

      # Unknown placeholder preserved
      expect(body).to include("{{not_a_real_placeholder}}")
    end
  end
  clear_emails
end
