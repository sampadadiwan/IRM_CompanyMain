# Steps for features/kyc/kra_lookup_*.feature (openspec change kra-lookup-phase-1).
# KRA is faked one level below KycVerify#get_kra_pan_response (its private api_ call), so the real request
# body is built and recorded, and KycVerify's parsing and timeouts run for real.

module KraLookupHelpers
  def kra_request_bodies
    @kra_request_bodies ||= []
  end

  # Fakes Digio's KRA fetch with `answer` (a FakeHttpResponse, or a Proc that raises / returns one; a Proc that
  # takes an argument gets the request body), counting calls in registry_calls[:api_get_kra_pan_response] like
  # CkycKraErrorHelpers#fake_registry
  def fake_kra(answer)
    allow_any_instance_of(KycVerify).to receive(:get_kra_pan_response).and_call_original
    bodies = kra_request_bodies
    calls = registry_calls
    allow_any_instance_of(KycVerify).to receive(:api_get_kra_pan_response) do |_kyc_verify, body|
      calls[:api_get_kra_pan_response] += 1
      bodies << body
      next answer unless answer.is_a?(Proc)

      answer.arity.zero? ? answer.call : answer.call(body)
    end
  end

  # Submits a PUT from the current page with its CSRF token - a direct request that bypasses the screen's
  # buttons - and waits for the response page to load
  def submit_put_directly(path, fields = {}, http_method = "put")
    page.execute_script(<<~JS, path, fields.to_a, http_method)
      const [action, fields, httpMethod] = arguments;
      const form = document.createElement("form");
      form.method = "post";
      form.action = action;
      const add = (name, value) => { const i = document.createElement("input"); i.type = "hidden"; i.name = name; i.value = value; form.appendChild(i); };
      if (httpMethod !== "post") add("_method", httpMethod);
      add("authenticity_token", document.querySelector("meta[name=csrf-token]")?.content || "");
      fields.forEach(([name, value]) => add(name, value));
      const marker = document.createElement("div");
      marker.id = "before-direct-request";
      document.body.appendChild(marker);
      document.body.appendChild(form);
      form.submit();
    JS
    # the marker disappears once the page answering the request has loaded
    expect(page).to have_no_css("#before-direct-request", wait: 15)
  end

  # Digio's published download_pan sample (documentation.digio.in/swagger/post_downloadPanDetails.json), with
  # state/country deserialized to names as asked for by deserialize_codes=true
  def kra_spec_sample_answer(pan:, status: "Validated", status_code: "007")
    address = { address_line1: "12 Lake View", address_line2: "Andheri", city: "Mumbai", state: "Maharashtra",
                country: "India", pin_code: "400053", address_proof_date: "28/04/2014", address_proof: "09",
                address_reference: "2" }
    {
      application_type: "I", application_number: pan, pan_copy: "Y", exempt_status: "N",
      personal_information: { pan_number: pan, name: "RAHUL K MEHTA", dob: "16/08/1985", gender: "M",
                              father_name: "KUMAR MEHTA", nationality: "Indian", residential_status: "R" },
      contact_information: { mobile_number: "9820012345", email_address: "RAHUL@EXAMPLE.COM",
                             correspondence_address: address, permanent_address: address },
      kra_information: { kra_info: "CVLKRA", total_records: "1" },
      kyc_information: { kyc_mode: "0", kyc_mode_description: "Normal KYC", ipv_flag: "Y", status:,
                         status_code:, status_date: "02/06/2023 17:15:24",
                         status_description: (status_code == "007" ? "KYC details have been successfully verified. Customer can start investing. " : "") },
      error_details: { error_description: "ERR-00000" },
      ref_id: "KCA2505221202383202QRC23TJWQ7C9U"
    }
  end
end
World(KraLookupHelpers)

# No FI code: KRA never sends one, so the entity doesn't need it. KRA does need its service provider.
Given('only KRA is enabled for the entity') do
  @entity.entity_setting.update!(fi_code: nil, kra_service_provider: "CDSL")
  @entity.permissions.set(:enable_kra)
  @entity.permissions.unset(:enable_ckyc)
  @entity.save!
end

Given('the investor has an unverified KYC with PAN {string} born on {string}') do |pan, dob|
  @ckyc_kra_kyc = FactoryBot.create(:investor_kyc, entity: @entity, investor: @investor, kyc_type: "individual",
                                                   PAN: pan, birth_date: Date.parse(dob), verified: false)
end

Given('the KYC is a company incorporated on {string}') do |date|
  @ckyc_kra_kyc.update_columns(kyc_type: "non_individual", birth_date: Date.parse(date))
end

Given('KRA returns the found record') do
  fake_kra(json_answer(kra_spec_sample_answer(pan: @ckyc_kra_kyc.PAN)))
end

Given('KRA returns the record with status {string} code {string}') do |status, code|
  fake_kra(json_answer(kra_spec_sample_answer(pan: @ckyc_kra_kyc.PAN, status:, status_code: code)))
end

Given('KRA answers with error code {string}') do |error_description|
  fake_kra(json_answer({ error_details: { error_description: } }))
end

Given('KRA answers that the record is not found') do
  fake_kra(json_answer({ error: "Record not found" }, code: 400))
end

Given('KRA rejects the request with code {string}') do |code|
  fake_kra(json_answer({ details: "EX23297402937402", code:, message: "Request Validation Failed" }, code: 400))
end

Given('KRA times out') do
  fake_kra(-> { raise Net::ReadTimeout })
end

Given('the KRA answer is {int} {word} old') do |amount, unit|
  kra_row.update_columns(updated_at: amount.public_send(unit).ago)
end

Given('a KRA answer stored before this change with its pincode under {string}') do |key|
  address = { "address_line1" => "705 BHARTI APPARTMENT", "city" => "FARIDABAD", "state" => "006", "country" => "101", key => "121001" }
  KycData.create!(entity: @entity, investor_kyc: @ckyc_kra_kyc, source: "kra", PAN: @ckyc_kra_kyc.PAN,
                  birth_date: @ckyc_kra_kyc.birth_date, status: "Success",
                  response: { "kyc_information" => { "status" => "Validated", "status_code" => "007" },
                              "personal_information" => { "pan_number" => @ckyc_kra_kyc.PAN, "name" => "VINOD KUMAR SINGH" },
                              "contact_information" => { "permanent_address" => address, "correspondence_address" => address } })
end

Given('the KYC has the permanent address {string}') do |address|
  @ckyc_kra_kyc.update_columns(address:)
end

Given('the logged-in user has the support role') do
  @user.add_role(:support)
end

When('I re-fetch the KRA data from its page') do
  visit(kyc_data_path(kra_row))
  find("#kyc_data_refresh_btn").click
end

# A direct request that bypasses the (hidden or disabled) button: a real PUT form with the page's CSRF token
When('I send a forced KRA re-fetch') do
  visit(kyc_data_path(kra_row))
  submit_put_directly(refresh_kyc_data_path(kra_row, force: 1))
end

When('I submit the KYC lookup with PAN {string} and date of birth {string}') do |pan, dob|
  fill_in("individual_kyc_PAN", with: pan)
  fill_in("individual_kyc_birth_date", with: dob.present? ? Date.parse(dob) : "")
  click_button("Next")
end

When('I skip the lookup with PAN {string} and no date of birth') do |pan|
  fill_in("individual_kyc_PAN", with: pan)
  click_button("Continue without CKYC/KRA")
end

Then('the KRA request date of birth is {string}') do |dob|
  expect(kra_request_bodies.last[:dob]).to eq(dob)
end

Then('the KRA request asks for data only') do
  expect(kra_request_bodies.last[:fetch_type]).to eq("E")
end

Then('the KRA permanent address is {string}') do |address|
  expect(kra_row.reload.perm_address).to eq(address)
end

Then('the KRA permanent address ends with {string}') do |ending|
  expect(kra_row.reload.perm_address).to end_with(ending)
end

Then('the KRA permanent address matches the KYC') do
  expect(kra_row.reload.perm_address_match).to be(true)
end

# The lookup runs in the browser (CKYC 2.0's look_up_kyc_in_browser), so the message is read from the page
Then('the fetch message does not include {string}') do |text|
  expect(page).to have_no_content(text)
end

Then('the KRA retry is refused with {string}') do |text|
  expect(kra_row.reload.kra_refetch_block_reason).to include(text)
end

Then('the KRA call history records a forced re-fetch') do
  log = kra_row.reload.response_data.values
  expect(log).to include(a_hash_including("step" => "force_refetch"))
end

Then('the lookup form shows {string}') do |text|
  expect(page).to have_content(text)
end

Then('the KYC record found message is shown') do
  expect(page).to have_content("KRA record found", wait: 30)
end

Then('the KYC with PAN {string} was saved') do |pan|
  expect(InvestorKyc.where(PAN: pan)).to exist
end

# Where KycVerify sends a KRA fetch. HTTParty is faked, so nothing leaves the machine.
# keys: "live" sets staging's live Digio account (DIGIO_CLIENT_ID_PROD / DIGIO_SECRET_PROD + DIGIO_BASE_URL_PROD);
# "production" also makes Rails.env production. The test env's own Digio URL is the sandbox (.env.test).
def kra_url_called(keys)
  live = keys.in?(%w[live production])
  allow(Rails.application.credentials).to receive(:[]).and_call_original
  allow(Rails.application.credentials).to receive(:[]).with(:DIGIO_CLIENT_ID_PROD).and_return(live ? "live-id" : nil)
  allow(Rails.application.credentials).to receive(:[]).with(:DIGIO_SECRET_PROD).and_return(live ? "live-secret" : nil)
  allow(ENV).to receive(:fetch).and_call_original
  allow(ENV).to receive(:fetch).with("DIGIO_BASE_URL_PROD", nil).and_return(live ? "https://api.digio.in" : nil)
  allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("production")) if keys == "production"

  urls = []
  allow(HTTParty).to receive(:post) do |url, **|
    urls << url
    CkycKraErrorHelpers::FakeHttpResponse.new(200, "{}")
  end
  KycVerify.new.send(:api_get_kra_pan_response, {})
  urls.last
ensure
  RSpec::Mocks.space.proxy_for(Rails).reset
  RSpec::Mocks.space.proxy_for(Rails.application.credentials).reset
  RSpec::Mocks.space.proxy_for(ENV).reset
  RSpec::Mocks.space.proxy_for(HTTParty).reset
end

REGISTRY_KEYS = { "without live Digio keys" => "none", "with live Digio keys" => "live",
                  "in production with live Digio keys" => "production" }.freeze

Then(/^(without live Digio keys|with live Digio keys|in production with live Digio keys) KRA is called at "([^"]*)"$/) do |keys, url|
  expect(kra_url_called(REGISTRY_KEYS.fetch(keys))).to eq(url)
end

# ---- Screens (features/kyc/kra_lookup_screens.feature) ------------------------------------------------

Given('KRA returns the found record only for date of birth {string}') do |dob|
  pan = @ckyc_kra_kyc.PAN
  fake_kra(lambda do |body|
    if body[:dob] == dob
      json_answer(kra_spec_sample_answer(pan:))
    else
      json_answer({ error_details: { error_description: "ERR-90013 INVALID DATE OF BIRTH / INCORPORATION DATE" } })
    end
  end)
end

Given("the KYC's date of birth is blank") do
  @ckyc_kra_kyc.update_columns(birth_date: nil)
end

Given('the KYC has a KRA answer') do
  ckyc_kra_svc.get_kra_data(ckyc_kra_svc.fetch_kra_data(@ckyc_kra_kyc, create: true))
  expect(kra_row.reload.status).to be_present
end

When('I open the KRA step for the KYC') do
  visit(download_kra_data_investor_kyc_path(@ckyc_kra_kyc))
end

When('I open the KRA step for the KYC with mobile {string}') do |phone|
  ckyc_kra_svc.fetch_ckyc_data(@ckyc_kra_kyc, phone:, create: true)
  visit(download_kra_data_investor_kyc_path(@ckyc_kra_kyc))
end

When('I open the KRA data page') do
  visit(kyc_data_path(kra_row))
end

When('I open the KRA data page in debug mode') do
  visit(kyc_data_path(kra_row, debug: true))
end

When('I pick KRA for the {string} field') do |field|
  key = { "Name" => "full_name", "Permanent address" => "address", "Correspondence address" => "corr_address" }.fetch(field)
  find("#review_#{key}_kra").click
end

When('I change the date of birth on the KRA step to {string}') do |dob|
  fill_in("kra_retry_birth_date", with: Date.parse(dob))
end

When("I open the KYC's page") do
  visit(investor_kyc_path(@ckyc_kra_kyc))
end

When('the investor sends Use selected for KRA directly') do
  submit_put_directly(assign_kyc_data_investor_kyc_path(@ckyc_kra_kyc),
                      "investor_kyc[id]" => @ckyc_kra_kyc.id, "review[kra_id]" => kra_row.id,
                      "review[full_name]" => "kra", "review[address]" => "kra", "review[corr_address]" => "kra")
end

Then('I see the field review with columns {string}') do |columns|
  table = find("[data-testid=field-review]")
  headers = table.all("thead th").map { |th| th.text.strip }
  expect(headers).to eq(["Field"] + columns.split(",").map(&:strip))
end

Then('the KYC name is still {string}') do |name|
  expect(@ckyc_kra_kyc.reload.full_name).to eq(name)
end

Then("the KYC's addresses are KRA's") do
  kra = kra_row.reload
  expect(@ckyc_kra_kyc.reload.address).to eq(kra.perm_address)
  expect(@ckyc_kra_kyc.corr_address).to eq(kra.corr_address)
end

Then("only the KYC's correspondence address is KRA's") do
  kyc = @ckyc_kra_kyc.reload
  expect(kyc.corr_address).to eq(kra_row.reload.corr_address)
  expect(kyc.full_name).to eq("Old Name")
  expect(kyc.address).to eq("1 Old Road")
end

Then('the page does not mention CKYC') do
  expect(find("main, #main, body", match: :first).text).not_to include("CKYC")
end

Then('the lookup steps read {string}') do |steps|
  expect(find("[data-testid=lookup-steps]").text.split(/\s*\n\s*/).map(&:strip).reject(&:empty?).join(" > ")).to include(steps)
end

Then('the {string} button is disabled') do |label|
  expect(page).to have_button(label, disabled: true)
end

Then('the {string} button is enabled') do |label|
  expect(page).to have_button(label, disabled: false)
end

Then("the KYC's date of birth is {string}") do |dob|
  expect(@ckyc_kra_kyc.reload.birth_date.to_date).to eq(Date.parse(dob))
end

Then('the KRA step shows an empty date of birth to fill in') do
  expect(find_field("kra_retry_birth_date").value.to_s).to eq("")
end

Then('I am on the lookup form for the same KYC') do
  expect(page).to have_content("Fill this KYC from")
  expect(find_field("individual_kyc_PAN").value).to eq(@ckyc_kra_kyc.PAN)
  expect(find("input[name='individual_kyc[id]']", visible: false).value).to eq(@ckyc_kra_kyc.id.to_s)
end

Then('there is a {string} link back to the KYC') do |label|
  expect(page).to have_link(label, href: investor_kyc_path(@ckyc_kra_kyc))
end

Then('there is no {string} button') do |label|
  expect(page).to have_no_button(label)
end

Then("the KYC's name and addresses are unchanged") do
  kyc = @ckyc_kra_kyc.reload
  expect([kyc.full_name, kyc.address, kyc.corr_address]).to eq(["Old Name", "1 Old Road", "2 Old Lane"])
end

# ---- No duplicates, one request per click (phase 3) -------------------------------------------------------

When('I double-click the {string} button') do |label|
  button = find_button(label)
  button.native.dblclick
end

Given('my session remembers a lookup token for another firm\'s KYC') do
  other_entity = FactoryBot.create(:entity, entity_type: "Investment Fund")
  other_investor = FactoryBot.create(:investor, entity: other_entity,
                                                investor_entity: FactoryBot.create(:entity, entity_type: "Investor"))
  @other_firm_kyc = FactoryBot.create(:investor_kyc, entity: other_entity, investor: other_investor, kyc_type: "individual",
                                                     PAN: "ZZZZZ9999Z", birth_date: Date.new(1980, 1, 1))
  @other_firm_kyc_snapshot = @other_firm_kyc.attributes.slice("PAN", "birth_date", "full_name")
  # The token map lives in the signed session cookie; plant it in the request the way an earlier lookup would
  # have, then let the real lookup_params_with_token resolve it
  @planted_token = "planted-token-for-x8"
  other_id = @other_firm_kyc.id
  token = @planted_token
  allow_any_instance_of(InvestorKycsController).to receive(:lookup_params_with_token).and_wrap_original do |original, *args|
    controller = original.receiver
    controller.session[:kyc_lookup_tokens] = { token => { "id" => other_id, "investor_id" => other_id, "at" => Time.current.to_i } } if controller.params[:lookup_token] == token
    original.call(*args)
  end
end

When('I submit the new KYC lookup with that token, PAN {string} and date of birth {string}') do |pan, dob|
  find("input[name=lookup_token]", visible: false)
  page.execute_script("document.querySelector('input[name=lookup_token]').value = arguments[0]", @planted_token)
  step %(I submit the KYC lookup with PAN "#{pan}" and date of birth "#{dob}")
end

Then('the investor has {int} KYC(s)') do |count|
  expect(InvestorKyc.where(investor_id: @investor.id).count).to eq(count)
end

Then('the investor has {int} KYC(s) with PAN {string}') do |count, pan|
  expect(InvestorKyc.where(investor_id: @investor.id, PAN: pan).count).to eq(count)
end

Then("the other firm's KYC is untouched") do
  expect(@other_firm_kyc.reload.attributes.slice("PAN", "birth_date", "full_name")).to eq(@other_firm_kyc_snapshot)
end

Then('the {string} button can be clicked again') do |label|
  expect(page).to have_button(label, disabled: false)
end

Then('the lookup form says it continues the KYC started for this investor') do
  expect(page).to have_css("[data-testid=continuing-kyc]", text: "Next continues it")
end

When('I start a separate KYC instead') do
  click_link("Start a separate KYC instead")
end

Then('the entity has KRA on and no FI code') do
  @entity.reload
  expect([@entity.permissions.enable_kra?, @entity.entity_setting.fi_code]).to eq([true, nil])
  expect(@entity).to be_valid
end

Then('turning on CKYC for the entity without an FI code is refused with {string}') do |message|
  @entity.permissions.set(:enable_ckyc)
  expect(@entity).not_to be_valid
  expect(@entity.errors[:permissions]).to include(message)
end

Then('the KRA request service provider is {string}') do |provider|
  expect(kra_request_bodies.last[:service_provider]).to eq(provider)
end

Then('turning on KRA without a KRA service provider is refused with {string}') do |message|
  @entity.permissions.unset(:enable_kra)
  @entity.save!
  @entity.entity_setting.update!(kra_service_provider: nil)
  @entity.permissions.set(:enable_kra)
  expect(@entity).not_to be_valid
  expect(@entity.errors[:permissions]).to include(message)
end

# Turned on before the provider setting existed: written straight to the column, past the validation
Then('an entity that already has KRA on without a KRA service provider can still be saved') do
  @entity.reload.entity_setting.update!(kra_service_provider: nil)
  @entity.update_column(:permissions, @entity.permissions_before_type_cast.to_i | Entity.permissions.maps[:enable_kra])
  @entity.reload.name = "#{@entity.name} renamed"
  expect(@entity.permissions.enable_kra?).to be(true)
  expect(@entity.save).to be(true), @entity.errors.full_messages.to_sentence
end

Then('the KRA service provider {string} is refused with {string}') do |provider, message|
  setting = @entity.entity_setting
  setting.kra_service_provider = provider
  expect(setting).not_to be_valid
  expect(setting.errors[:kra_service_provider]).to include(message)
end

Then('the KRA service provider {string} is stored as {string}') do |provider, stored|
  @entity.entity_setting.update!(kra_service_provider: provider)
  expect(@entity.entity_setting.reload.kra_service_provider).to eq(stored)
end

Given("the entity's KRA service provider is not set") do
  @entity.entity_setting.update!(kra_service_provider: nil)
end

Given("CVL refuses the KRA login configured in Digio's KRA Hub") do
  fake_kra(json_answer({ details: "EX261208195855475XBM", code: "WEBERR-001",
                         message: "The CVL KRA SolicitPANDetailsFetchALLKRA XML API is returning (WEBERR-001: INVALID USER ID / " \
                                  "POSCODE / PASSWORD / ACCESS PRIVILEGE NOT SET) error in the PROD environment." }, code: 500))
end

Given('KRA says our Digio account has no KRA credentials') do
  fake_kra(json_answer({ code: "CREDENTIALS_NOT_CONFIGURED", message: "Credentials not configured for this Id",
                         details: "EX261202150326435YMC" }, code: 403))
end

Given("the KYC's name is the investor's name and it has no addresses") do
  @ckyc_kra_kyc.update_columns(full_name: @investor.investor_name, address: nil, corr_address: nil)
end

Given('the fund has another investor {string}') do |name|
  investor_entity = FactoryBot.create(:entity, name:, entity_type: "Family Office")
  @other_investor = FactoryBot.create(:investor, entity: @entity, investor_name: name, investor_entity:)
end

When('I open the lookup form for the KYC') do
  visit(edit_investor_kyc_path(@ckyc_kra_kyc, lookup: 1))
  expect(page).to have_button("Next")
end

Then('the lookup form has no investor picker') do
  expect(page).to have_no_field("investor_kyc[investor_id]", type: "select", disabled: :all)
  expect(page.html).not_to include(@other_investor.investor_name)
end

When('the investor sends the lookup form directly with the other investor') do
  submit_put_directly(compare_kyc_datas_investor_kycs_path,
                      { "investor_kyc[id]" => @ckyc_kra_kyc.id, "investor_kyc[investor_id]" => @other_investor.id,
                        "investor_kyc[PAN]" => @ckyc_kra_kyc.PAN, "investor_kyc[birth_date]" => @ckyc_kra_kyc.birth_date.to_s },
                      "post")
end

Then('the KYC still belongs to the investor') do
  expect(@ckyc_kra_kyc.reload.investor_id).to eq(@investor.id)
end

# ---- A new KYC needs an investor (kyc-signed-link-registry-lookup X9, X10) ----------------------------------

Given('I note the number of KYCs') do
  @kyc_count_before = InvestorKyc.count
end

When('I open the blank new individual KYC page') do
  visit(new_investor_kyc_path('investor_kyc[kyc_type]': "Individual"))
  expect(page).to have_button("Next")
end

When('an API caller posts the lookup without an investor') do
  user = @user
  token = Devise::Api::Token.create!(resource_owner: user, access_token: Devise::Api::Token.generate_uniq_access_token(user),
                                     refresh_token: Devise::Api::Token.generate_uniq_refresh_token(user), expires_in: 1.day.to_i)
  @lookup_api = ApiJsonClient.new
  @lookup_api.access_token = token.access_token
  @lookup_api.call(:post, "/investor_kycs/compare_kyc_datas.json",
                   { investor_kyc: { kyc_type: "individual", entity_id: @entity.id, PAN: "ABCDE1234R" },
                     commit: "Continue without CKYC/KRA" }.to_json)
end

Then('the lookup is refused naming the investor') do
  expect(@lookup_api.last_response.status).to eq(422)
  expect(@lookup_api.json).to eq("investor_id" => ["must be chosen"])
end

Then('no new KYC was created') do
  expect(InvestorKyc.count).to eq(@kyc_count_before)
end
