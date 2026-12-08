# Parked CKYC 2.0 bodies of steps the restored CKYC 1.0 steps share (restore-ckyc-1-0): swap them in with CKYC_VERSION=2

# from features/step_definitions/kyc/kyc_data.rb
# Given('an entity with a fund and an investor exists') do
#
#   steps %(
#       Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
#       Given the user has role "company_admin"
#       Given there is an existing investor "name=Investor 1" with "1" users
#     )
#   @investor.investor_entity.permissions.set(:enable_kycs)
#   @investor.investor_entity.save!
#   @investor_user.add_role(:investor)
#   # Stub the KRA API call; CKYC 2.0 is faked over HTTP by CkycFake (@ckyc-http, see ckyc_ready_connection)
#   allow_any_instance_of(KycVerify).to receive(:get_kra_pan_response).and_return(JSON.parse(sample_kra_response))
# end

# Given('CKYC is enabled for the entity with a valid FI code') do
#   @entity.entity_setting.update(fi_code: 'FI123456')
#   ckyc_ready_connection(@entity)
#   @entity.permissions.set(:enable_ckyc)
#   @entity.save!
# end

# Then('I should be on the OTP entry page') do
#   expect(page).to have_content("CKYC — Enter OTP")
#   expect(page).to have_content("An OTP has been sent by CKYC")
# end

# Given('CKYC and KRA are enabled for the entity with a valid FI code') do
#   @entity.entity_setting.update!(fi_code: 'FI123456', kra_service_provider: "CDSL")
#   ckyc_ready_connection(@entity)
#   @entity.permissions.set(:enable_kra)
#   @entity.permissions.set(:enable_ckyc)
#   @entity.save!
# end

# from features/step_definitions/shared/investor.rb
# Given('I create a new InvestorKyc with pan {string}') do |_string|
#   visit(investor_kycs_path)
#   # sleep(2)
#   click_on("New KYC")
#   click_on("Individual")
#   # sleep(2)
#   class_name = "individual_kyc" # @investor_kyc.type_from_kyc_type.underscore
#   select(@investor.investor_name, from: "#{class_name}_investor_id")
#   fill_in("#{class_name}_birth_date", with: Time.zone.today - 20.years)
#   fill_in("#{class_name}_PAN", with: "PANNUMBER1")
#   click_on("Next")
#   # sleep(4)
# end

# from features/step_definitions/kyc/ckyc_kra_errors_steps.rb
# Given('the CKYC registry rejects the download with {string}') do |error|
#   ckyc_fake.refuse(:download, message: error)
# end

# # CKYC 2.0: each initiate sends the OTP
# Then('the CKYC registry was asked for {int} OTP(s)') do |count|
#   expect(ckyc_initiate_count).to eq(count)
# end

# Given('CKYC data was downloaded for the KYC') do
#   step "a CKYC fetch has sent an OTP to the investor"
#   step %(I download the CKYC data with OTP "123456")
#   step "the fetch succeeds"
#   expect(ckyc_row.reload.external_identifier).to be_present
# end

# When("the CKYC data's PAN is changed to {string}") do |pan|
#   visit edit_kyc_data_path(ckyc_row)
#   fill_in "kyc_data_PAN", with: pan
#   click_on "Save"
#   expect(page).to have_no_current_path(edit_kyc_data_path(ckyc_row), wait: 30)
# end

# from features/step_definitions/kyc/ckyc_kra_followups_steps.rb
# Given('saving the OTP state will fail unexpectedly') do
#   allow_any_instance_of(CkycIdentity).to receive(:record_otp_sent!).and_raise(StandardError, "database went away")
# end

# Then("the CKYC data's call log has the OTP response and the error") do
#   log = ckyc_row.reload.response_data.values
#   initiates = log.select { |entry| entry.is_a?(Hash) && entry["call"] == "initiate" }
#   expect(initiates.size).to eq(2)
#   expect(initiates.last.dig("response", "request_id")).to be_present
#   expect(log).to include(a_hash_including("error_class" => "StandardError", "step" => "error"))
# end
