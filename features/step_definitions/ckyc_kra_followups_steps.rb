# Steps for features/misc/ckyc_kra_followups.feature. Helpers (fake_registry, json_answer, registry_calls,
# ckyc_row, remember_result) come from ckyc_kra_errors_steps.rb.

Given('the CKYC registry finds the records {string} and {string} for the PAN') do |first, second|
  results = [first, second].map.with_index do |number, i|
    { ckyc_number: number, masked_ckyc_no: "XXXXXXXX#{number.last(4)}", name: "INVESTOR #{i + 1}", fathers_name: "FATHER #{i + 1}", age: "4#{i}" }
  end
  fake_registry(:search_ckyc, :api_search_ckyc, json_answer({ success: true, search_results: results }))
  fake_registry(:send_otp, :api_send_otp, json_answer({ success: true, message: "OTP has been sent to the registered mobile number XXXXXX2345", request_id: "req-multi" }))
  fake_registry(:download_ckyc_response, :api_download_ckyc_response, ckyc_download_success)
end

When('I choose the CKYC record {string}') do |number|
  within("[data-testid='ckyc-candidates']") { find("input[value='#{number}']").click }
end

When('I choose the CKYC record {string} for the KYC') do |number|
  remember_result(ckyc_kra_svc.choose_ckyc_record_and_send_otp(ckyc_row.reload, number))
end

Then("the new KYC's CKYC number is {string}") do |number|
  expect(KycData.ckyc.order(:id).last.external_identifier).to eq(number)
end

Then('the OTP form does not carry the request id in its address') do
  action = find("form[action*='download_ckyc_with_otp']", visible: :all)[:action]
  expect(action).not_to include("request_id")
end

Given('saving the OTP state will fail unexpectedly') do
  allow_any_instance_of(KycData).to receive(:record_otp_sent!).and_raise(StandardError, "database went away")
end

Then("the CKYC data's call log has the OTP response and the error") do
  log = ckyc_row.reload.response_data.values
  expect(log).to include(a_hash_including("request_id" => "req-1"))
  expect(log).to include(a_hash_including("error_class" => "StandardError", "step" => "send_otp"))
end

Then("registry data can't replace the KYC's details for an investor user") do
  investor_user = FactoryBot.create(:user, entity: @investor.investor_entity)
  investor_user.update_column(:curr_role, "investor")
  expect(@ckyc_kra_kyc.reload.registry_fill_locked_for?(investor_user)).to be(true)
end

Then("registry data can replace the KYC's details for the fund's team") do
  expect(@ckyc_kra_kyc.reload.registry_fill_locked_for?(@user)).to be_falsey
end
