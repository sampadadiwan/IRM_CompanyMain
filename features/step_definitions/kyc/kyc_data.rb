Given('an entity with a fund and an investor exists') do

  steps %(
      Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
      Given the user has role "company_admin"
      Given there is an existing investor "name=Investor 1" with "1" users
    )
  @investor.investor_entity.permissions.set(:enable_kycs)
  @investor.investor_entity.save!
  @investor_user.add_role(:investor)
  # Stub CKYC/KRA API calls
  allow_any_instance_of(KycVerify).to receive(:search_ckyc).and_return(JSON.parse(sample_ckyc_search_response))
  allow_any_instance_of(KycVerify).to receive(:send_otp).and_return(JSON.parse(sample_send_otp_response))
  allow_any_instance_of(KycVerify).to receive(:download_ckyc_response).and_return(JSON.parse(sample_download_ckyc_response))
  allow_any_instance_of(KycVerify).to receive(:resend_ckyc_otp).and_return(JSON.parse(sample_resend_otp_response))
  allow_any_instance_of(KycVerify).to receive(:get_kra_pan_response).and_return(JSON.parse(sample_kra_response))
end

# CKYC 2.0 (openspec/changes/ckyc-2-0-digio, D10): Enable CKYC needs a Live, Connected CKYC connection.
# In @ckyc-http scenarios its service is CkycFake, which knows the PANs these features look up.
def test_server_ip(entity)
  entity.kra_connection&.server_ip || "10.200.#{(entity.id / 250) % 250}.#{(entity.id % 250) + 1}"
end

CKYC_LOOKUP_PEOPLE = {
  "ABCDE1234F" => "REFABCDE1234F", "ABCDE1234A" => "REFABCDE1234A", "ABCDE1234H" => "REFABCDE1234H", "ABCDE1234L" => "REFABCDE1234L"
}.freeze

def ckyc_ready_connection(entity)
  ckyc_fake_people if defined?(WebMock) && WebMock::Config.instance.respond_to?(:allow_net_connect) && !WebMock::Config.instance.allow_net_connect
  entity.ckyc_connection || CkycConnection.create!(entity:, environment: "live", server_ip: test_server_ip(entity), service_url: "http://ckyc-test.test:1431",
                                                   api_client_id: "test-app", api_client_secret: "test-secret", **ckyc_test_signing_pair).tap { |c| c.update_columns(status: "connected") }
end

CKYC_FUND_SERVICE_URL = "http://ckyc-test.test:1431".freeze

def ckyc_fund_service(entity)
  ENV["AWS_REGION"] = "ap-south-1"
  entity.ckyc_connection || CkycConnection.create!(entity:, environment: "live", server_ip: test_server_ip(entity), service_url: CKYC_FUND_SERVICE_URL,
                                                   api_client_id: "fund-app", api_client_secret: "fund-secret", **ckyc_test_signing_pair).tap { |c| c.update_columns(status: "connected") }
end

def ckyc_fake_people
  CKYC_LOOKUP_PEOPLE.each do |pan, reference_id|
    next if ckyc_fake.people.key?(pan)

    ckyc_fake.add_person(pan:, reference_id:, name: "Dinesh Rathore", ckyc_number: "1001#{pan.last(5).delete('^0-9')}5678901".first(14))
  end
end

Given('CKYC is enabled for the entity with a valid FI code') do
  @entity.entity_setting.update(fi_code: 'FI123456')
  ckyc_fund_service(@entity)
  @entity.reload.permissions.set(:enable_ckyc)
  @entity.save!
end

When('I navigate to the new individual KYC page') do
  visit(investor_path(@investor))
  click_tab("KYC") # under the stakeholder page's Investment Details dropdown
  click_on("New KYC")
  click_on("Individual")
end

When('I fill in kyc {string} with {string}') do |field, data|
  field = field.strip
  data = Time.zone.parse(data) if field.include?("date") && data.present?
  fill_in("individual_kyc_#{field}", with: data)
end

When('I fill in kyc data {string} with {string}') do |field, data|
  field = field.strip
  data = Time.zone.parse(data) if field.include?("date") && data.present?
  fill_in("kyc_data_#{field}", with: data)
end

When('I click the {string} button') do |string|
  click_on(string)
end

Then('I should be on the OTP entry page') do
  expect(page).to have_content("OTP has been sent to the registered mobile number")
end

When('I enter a valid OTP') do
  fill_in("otp", with: "123456") # Assuming a valid OTP is "123456"
  click_on("Submit")
end

Then('I should be on the CKYC\/KRA assign page') do
  # The CKYC / KRA compare page starts its data cards collapsed (962275e5c3: the field review above them already
  # shows what differs), and have_content only sees visible text — open each collapsed card to read its record.
  # Retried until "Source" shows: when this step follows a menu click, the page before (the KYC details page, which
  # has ToggleCards too) can still be on screen, so each pass opens the collapsed cards of whatever page is up.
  # Collapsed = .collapse without .show (the toggle's aria-expanded is always "false"); a card mid-animation is
  # .collapsing, so a retry never clicks it shut again. A body's toggle is the ToggleCard link whose href is
  # ".<one of the body's classes>"; two bodies sharing that class are opened by one click.
  page.document.synchronize do
    clicked = []
    page.all(".toggle-filter.collapse:not(.show)", visible: :all).each do |body|
      link = body[:class].split.lazy.map { |css| page.first("a.show_details_link[href='.#{css}']", minimum: 0) }.find(&:itself)
      next if link.nil? || clicked.include?(link[:href])

      clicked << link[:href]
      link.click
    end
    raise Capybara::ExpectationNotMet, "the CKYC/KRA data (Source) is not showing yet" unless page.has_content?("Source", wait: 0)
  end
  expect(page).to have_content("Status")
  expect(page).to have_content("Correspondence Address")
  expect(page).to have_content("Permanent Address")
  expect(page).to have_content("Email")
end

Then('I should see the message {string}') do |string|
  expect(page).to have_content(string)
end

Then('the KYC form should be populated with the CKYC data') do
  @kyc_data ||= KycData.ckyc.last
  expect(find_field("individual_kyc_full_name").value).to eq(@kyc_data.full_name)
  expect(find_field("individual_kyc_PAN").value).to eq(@kyc_data.PAN)

  if @kyc_data.birth_date.present?
    # Display input shows locale-formatted text; read the hidden ISO field for the actual value
    iso_value = find("input[name='individual_kyc[birth_date]']", visible: false).value
    expect(iso_value).to eq(@kyc_data.birth_date.strftime("%Y-%m-%d"))
  end
  click_on("Next")
  expect(page).to have_content("Address")
  expect(find_field("individual_kyc_address").value).to eq(InvestorKyc.titleize_address(@kyc_data.perm_address))
  expect(find_field("individual_kyc_corr_address").value).to eq(InvestorKyc.titleize_address(@kyc_data.corr_address))
  click_on("Next")

end

Then('I fill in the form and it is populated with the CKYC data') do
  @kyc_data ||= KycData.ckyc.last
  expect(find_field("individual_kyc_full_name").value).to eq(@kyc_data.full_name)
  expect(find_field("individual_kyc_PAN").value).to eq(@kyc_data.PAN)
  page.attach_file('./public/sample_uploads/example_pan.jpeg') do
    within '#custom_file_upload_pan_tax_id' do
      click_on 'Choose file'
    end
  end

  if @kyc_data.birth_date.present?
    # Display input shows locale-formatted text; read the hidden ISO field for the actual value
    iso_value = find("input[name='individual_kyc[birth_date]']", visible: false).value
    expect(iso_value).to eq(@kyc_data.birth_date.strftime("%Y-%m-%d"))
  end
  click_on("Next")

  expect(page).to have_content("Address")
  page.attach_file('./public/sample_uploads/Offer_1_SPA.pdf') do
    within '#custom_file_upload_address_proof' do
      click_on 'Choose file'
    end
  end

  # page.attach_file('./public/sample_uploads/Offer_1_SPA.pdf') do
  #   within '#custom_file_upload_cancelled_cheque_bank_statement' do
  #     click_on 'Choose file'
  #   end
  # end
  expect(find_field("individual_kyc_address").value).to eq(InvestorKyc.titleize_address(@kyc_data.perm_address))
  expect(find_field("individual_kyc_corr_address").value).to eq(InvestorKyc.titleize_address(@kyc_data.corr_address))
  select("Savings Account", from: "individual_kyc_bank_account_type")
  fill_in("individual_kyc_bank_name", with: Faker::Bank.name)
  fill_in("individual_kyc_bank_branch", with: Faker::Bank.name)
  fill_in("individual_kyc_bank_account_number", with: Faker::Alphanumeric.alphanumeric(number: 10))
  fill_in("individual_kyc_ifsc_code", with: Faker::Bank.swift_bic)
  click_on("Next")
end

And('I go to assign ckyc\/kra data') do
  @investor_kyc ||= InvestorKyc.last
  visit ("/kyc_datas/compare_ckyc_kra?investor_kyc_id=#{@investor_kyc.id}")
  expect(page).to have_content("CKYC")
end

When('I save the KYC form') do
  # Page through the wizard until Save shows. Save is absent on every page but the last, so a
  # plain has_button?("Save") spent the full 15 s default wait on each of them before answering
  # "no"; the wizard switches pages client-side, so a 1 s look is plenty. Next keeps the default
  # wait - it is there on every page this loop clicks through.
  while !page.has_button?("Save", wait: 1) && page.has_button?("Next")
    click_on("Next")
  end

  click_on("Save")
end

Then('I should be on the KYC details page') do
  expect(page).to have_current_path(/investor_kycs\//, wait: 15)
end

Then('the page should display the correct KYC details') do
  %i[full_name PAN birth_date perm_address corr_address].each do |field|
    res = @kyc_data.send(field.to_s)
    res = I18n.l(res, format: :day_month_year) if field == :birth_date && res.present?
    res = InvestorKyc.titleize_address(res) if %i[perm_address corr_address].include?(field)
    expect(page).to have_content(res)
  end
end

Then('I should be on the KYC data edit page') do
  expect(page).to have_current_path(/kyc_datas\/.*\/edit/, wait: 15)
  expect(page).to have_content("Investor kyc")
  expect(page).to have_content(/\bpan\b/i) # label reads "PAN"
end

Then('I should be on the Investor KYC edit page') do
  expect(page).to have_content("Kyc type")
  expect(page).to have_current_path(/investor_kycs\/.*\/edit/, wait: 15)
end

Then('the {string} field should be pre-filled with the valid PAN') do |string|
  @investor_kyc ||= InvestorKyc.last
  expect(find_field("individual_kyc_#{string}").value).to eq(@investor_kyc.PAN)
end

Given('KRA is enabled for the entity') do
  @entity.permissions.set(:enable_kra)
  @entity.save!
end

Then('the KYC form should be populated with the KRA data') do
 @kyc_data = KycData.kra.last
  # expect individual_kyc_full_name to be pre-filled with thekyc_data.full_name
  expect(find_field("individual_kyc_full_name").value).to eq(@kyc_data.full_name)
  # expect individual_kyc_pan to be pre-filled with the kyc_data.PAN
  expect(find_field("individual_kyc_PAN").value).to eq(@kyc_data.PAN)

  if @kyc_data.birth_date.present?
    # Display input shows locale-formatted text; read the hidden ISO field for the actual value
    iso_value = find("input[name='individual_kyc[birth_date]']", visible: false).value
    expect(iso_value).to eq(@kyc_data.birth_date.strftime("%Y-%m-%d"))
  end
  click_on("Next")
  expect(find_field("individual_kyc_address").value).to eq(InvestorKyc.titleize_address(@kyc_data.perm_address))
  expect(find_field("individual_kyc_corr_address").value).to eq(InvestorKyc.titleize_address(@kyc_data.corr_address))
  click_on("Next")
end

Then('I should see both {string} and {string} data sections') do |string, string2|
  expect(page).to have_content(string)
  expect(page).to have_content(string2)
end

Then('I select {string} from the KYC actions menu') do |string|
  click_on("KYC Actions")
  click_on(string)
end

Then('the page should display the correct CKYC details') do
  @kyc_data ||= KycData.ckyc.last
  steps %(
    Then the page should display the correct KYC details
  )
end

Then('I should be on the KYC data show page') do
  expect(page).to have_current_path(/kyc_datas\//, wait: 15)
end

When('I navigate to the {string} tab for the investor kyc') do |string|
  @investor_kyc ||= InvestorKyc.last
  visit(investor_kyc_path(@investor_kyc))
  expect(page).to have_content("KYC TYPE")
  page.execute_script('window.scrollTo(0, document.body.scrollHeight);')
  click_on(string)
  page.execute_script('window.scrollTo(0, document.body.scrollHeight);')
  expect(page).to have_content(/new (ckyc|kra) data/i, wait: 10)
end

Given('CKYC and KRA are enabled for the entity with a valid FI code') do
  @entity.entity_setting.update!(fi_code: 'FI123456')
  ckyc_fund_service(@entity)
  @entity.reload.permissions.set(:enable_kra)
  @entity.permissions.set(:enable_ckyc)
  @entity.save!
end

Given('the investor has a verified user with KYC permissions') do
  @investor_user.extended_permissions.set(:investor_kyc_create)
  @investor_user.extended_permissions.set(:investor_kyc_update)
  @investor_user.extended_permissions.set(:investor_kyc_read)
  @investor_user.save!
end

# Sends the Individual form: "Individual", or "Individual (Default)" when the firm has several
Given('I send a KYC request to the investor') do
  individual_forms = FormType.where(entity_id: @investor.entity_id, name: "IndividualKyc").count
  step %(I send a KYC request to the investor on the "#{individual_forms > 1 ? 'Individual (Default)' : 'Individual'}" form)
end

# The stakeholder page's New KYC > Send KYC to Stakeholder popup (investor_kycs/_send_kyc_modal.html.erb)
Given('I send a KYC request to the investor on the {string} form') do |form_label|
  visit(investor_path(@investor))
  click_tab("KYC") # under the stakeholder page's Investment Details dropdown
  click_on("New KYC")
  click_on("Send KYC to Stakeholder")
  within("#sendKycModal") do
    # Nothing is preselected: the form can't be changed once the KYC is sent
    expect(page).to have_select("KYC form", selected: "Choose a form")
    select(form_label, from: "KYC form")
    click_on("Send KYC")
  end
  expect(page).to have_content("Investor KYC will be sent to investor")
end

When('I log in as the investor user') do
  @user = @investor_user
  steps %(
    And I am signed in as the current user
  )
end

When('I follow the KYC link from the email') do

  puts "Checking email for #{@investor_user.email}"
  open_email(@investor_user.email)
  @investor_kyc = InvestorKyc.last
  expect(current_email.subject).to include "Request to add KYC: #{@investor_kyc.entity.name}"
  visit(edit_investor_kyc_path(@investor_kyc))
end

Then('the {string} button should be disabled') do |string|
  expect(page).to have_button(string, disabled: true)
end

Then('the page should display the original CKYC details') do
  @investor_kyc.kyc_datas.each do |data|
    @kyc_data = data if data.address_match
    break if @kyc_data
  end
  steps %(
    Then the page should display the correct KYC details
  )
end


When('I am on the show page for {string}') do |string|
  @investor_kyc ||= InvestorKyc.last
  @kyc_data = @investor_kyc.reload.send("#{string.downcase}_data")
  visit(kyc_data_path(@kyc_data))
end

Then('I should be on the KYC edit page for fetching ckyc\/kra data') do
  expect(page).to have_content("CKYC")
  expect(page).to have_content("KRA")
end

Then('I should be on the {string} page') do |string|
  string = string.strip
  if string == "KRA result"
    # kra-lookup-phase-1: with CKYC off the KRA step is the field review and its skip button says so
    expect(page).to have_content("KRA lookup")
    expect(page).to have_button("Continue to Edit").or have_button("Continue without KRA data")
  elsif string == "KYC lookup"
    expect(page).to have_content("Fill this KYC from")
    expect(page).to have_content("Please correct the highlighted details.")
  elsif string == "Investor KYC edit"
    expect(page).to have_content("KYC Details")
    expect(page).to have_content("Kyc type")
  end
end



  def sample_kra_response
    {
      application_type: "I",
      application_number: "ABJPM6989J",
      pan_copy: "Y",
      exempt_status: "N",
      exempt_id_proof: "01",
      personal_information: {
        pan_number: "ABJPM6939J",
        name: "VINOD KUMAR SINGH",
        dob: "16/08/1955",
        gender: "M",
        father_name: "KUMAR MAGON",
        nationality: "01",
        residential_status: "R",
        uid_number: "N"
      },
      contact_information: {
        mobile_number: "9999999999",
        email_address: "ABC@ABC.COM",
        correspondence_address: {
          address_line1: "705 BHARTI APPARTMENT",
          address_line2: "PART-III PLOT NO-20",
          city: "FARIDABAD",
          state: "006",
          country: "101",
          pin_code: "121001",
          address_proof_date: "28/04/2014",
          address_proof: "09",
          address_reference: "2"
        },
        permanent_address: {
          address_line1: "#{Time.zone.now.strftime('%H:%M:%S')} 705 BHARTI APPARTMENT",
          address_line2: "PART-III PLOT NO-20",
          city: "FARIDABAD",
          state: "006",
          country: "101",
          pin_code: "121001",
          address_proof_date: "28/04/2014",
          address_proof: "09",
          address_reference: "2"
        }
      },
      financial_information: {
        income: "00",
        occupation: "99",
        other_occupation: ".",
        political_connection: "NA",
        net_worth_date: "01/01/1900"
      },
      request_tracing_details: {
        application_date: "19/03/2008",
        commencement_date: "01/01/1800",
        download_date: "22/05/2025 12:02:40",
        data_dump_type: "S"
      },
      fatca_details: {
        applicable: "N",
        date_declaration: "01-01-1900"
      },
      kra_information: {
        kra_info: "CVLKRA",
        request_date: "22/05/2025",
        response_date: "22/05/2025 12:02:40",
        total_records: "1"
      },
      kyc_information: {
        kyc_mode: "0",
        kyc_mode_description: "Normal KYC",
        ipv_flag: "Y",
        ipv_date: "13/05/2014",
        status: "Validated",
        status_code: "007",
        status_description: "KYC details have been successfully verified. Customer can start investing. ",
        status_date: "02/06/2023 17:15:24",
        document_proof: "S",
        internal_reference: "WEBSOLICIT",
        branch_code: "HEADOFFICE",
        marital_status: "01"
      },
      error_details: {
        error_description: "ERR-00000"
      },
      ref_id: "KCA2505221202383202QRC23TJWQ7C9U"
    }.to_json
  end

  def sample_ckyc_search_response
    ckyc_v1_search_answer(ckyc_v1_record(name: "MR DINESH  RATHORE", mobile: "XXXXXX6045")).to_json
  end

  def sample_send_otp_response
    ckyc_v1_otp_answer(request_id: "RQTQR89WVNH5RAHY", mobile: "8678676045").to_json
  end

  def sample_resend_otp_response
    ckyc_v1_resent_answer(mobile_last4: "6045").to_json
  end

  def sample_download_ckyc_response
    address = { line1: "#{Time.zone.now.strftime('%H:%M:%S')} BERA NAVODA", line2: "BER KALAN", line3: "JAITARAN", city: "JAITARAN",
                dist: "Pali", state: "RJ", country: "IN", pincode: "306302" }
    {
      ckyc_no: Faker::Number.number(digits: 14).to_s,
      update_flags: nil,
      personal_details: {
        identification_type: "INDIVIDUAL", constitution_type: "Individual", ckyc_number: Faker::Number.number(digits: 14).to_s,
        account_type: "Normal", prefix: "MR", first_name: "DINESH", middle_name: "", last_name: "RATHORE",
        full_name: "MR DINESH RATHORE", father_spouse_flag: "Father", father_prefix: "Mr", father_first_name: "TEJA",
        father_last_name: "RAM RATHORE", gender: "M", dob: "{}", pan: "{}",
        **address.transform_keys { |k| :"perm_address_#{k}" }, perm_current_same: "N",
        **address.merge(line1: "BERA NAVODA").transform_keys { |k| :"curr_address_#{k}" },
        mobile_isd_code: "", mobile_no: "1234543215", email: "somegoodemail@GMAIL.COM", dec_date: "02-04-2017", dec_place: "Bangalore"
      },
      id_details: [{ type: "PAN", id_no: "ABCDE1234F", ver_status: "Yes" }],
      image_details: %w[PHOTO PAN AADHAAR SIGNATURE].map { |type| { reference_id: nil, type:, data: "{BASE64}", extension: "jpg" } },
      related_person_details: []
    }.to_json
  end
