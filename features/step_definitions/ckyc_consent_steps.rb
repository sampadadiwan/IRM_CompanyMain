# frozen_string_literal: true

# Steps for features/misc/ckyc_consent_fallbacks.feature and X27 in features/security/ckyc_access.feature
# (CKYC 2.0 consent without an OTP, business-rules.md › 3). KYC and registry helpers come from
# ckyc_lookup_steps.rb; the e-sign provider call (EsignJob) is stubbed and its completion simulated.

module CkycConsentSteps
  # A small JPEG-like payload; the fake only checks that a photo arrived
  LIVE_PHOTO = Base64.strict_encode64("\xFF\xD8\xFF\xE0live-photo".b * 20)

  def consent_form_document(label)
    Document.where(owner: lookup_kyc(label), owner_tag: Ckyc::ConsentDocuments::GENERATED_TAG).order(:id).last
  end
end
World(CkycConsentSteps)

Before("@ckyc-http") do
  allow_any_instance_of(EsignJob).to receive(:perform) # the provider is not called; signing is simulated
end

Given("{string} has the date of birth {string} and the e-sign email {string}") do |label, dob, email|
  lookup_kyc(label).update_columns(birth_date: Date.strptime(dob, "%d/%m/%Y"), esign_emails: email)
end

Given("the CKYC registry has Sourav Kumar's record without a mobile or email") do
  ckyc_fake.add_person(**CkycLookupSteps::SOURAV, mobile: nil, email: nil)
end

Given("the registry's photo of Sourav Kumar does not match") do
  ckyc_fake.people["MICPK8406Q"].face_matches = false
end

Given("Sourav Kumar is signed in as the investor of {string}") do |label|
  investor = lookup_kyc(label).investor
  @sourav_user = FactoryBot.create(:user, first_name: "Sourav", entity: investor.investor_entity)
  InvestorAccess.create!(investor:, user: @sourav_user, entity_id: investor.entity_id, first_name: "Sourav",
                         last_name: @sourav_user.last_name, email: @sourav_user.email, approved: true)
  @sourav_user.add_role(:investor)
  @sourav_user.update!(curr_role: "investor")
  @sourav_user.extended_permissions.set(:investor_kyc_read)
  @sourav_user.extended_permissions.set(:investor_kyc_create)
  @sourav_user.extended_permissions.set(:investor_kyc_update)
  @sourav_user.save!
  investor.investor_entity.permissions.set(:enable_kycs)
  investor.investor_entity.save!
  # a fresh browser: requests still running on Meera's page must not pick up the queued sign-in
  Capybara.reset_sessions!
  log_in(@sourav_user)
end

Given("{string} has an uploaded document tagged {string}") do |label, tag|
  kyc = lookup_kyc(label)
  @uploaded_form = Document.create!(entity_id: kyc.entity_id, owner: kyc, user: @user, name: "Signed CKYC consent", owner_tag: tag,
                                    file: Rails.public_path.join('sample_uploads/Offer_1_SPA.pdf').open("rb"))
end

When("Sourav looks up {string}") do |label|
  step %(Meera looks up "#{label}")
end

# The page's camera code (ckyc_face_capture_controller.js) puts the captured JPEG into the hidden "photo" field
# and submits the form; the test browser has no camera, so the step does those two things with the photo given
def send_live_photo(photo)
  find("form[action*='ckyc_face_auth'] input[name=photo]", visible: :all)
  page.execute_script(<<~JS, photo)
    const form = document.querySelector("form[action*='ckyc_face_auth']");
    form.querySelector("input[name=photo]").value = arguments[0];
    document.documentElement.dataset.browserSubmit = "pending";
    form.submit();
  JS
  expect(page).to have_no_css("html[data-browser-submit='pending']", visible: :all, wait: 30)
end

When("Sourav sends a live photo that matches the record") do
  send_live_photo(CkycConsentSteps::LIVE_PHOTO)
end

When("Sourav sends a live photo of {int} KB") do |kb|
  send_live_photo(Base64.strict_encode64("x" * kb * 1024))
end

When("Sourav e-signs the consent form") do
  document = consent_form_document("KYC 1")
  signed = Tempfile.new(["signed-consent", ".pdf"])
  signed.binmode
  signed.write(document.file.read + "\n%signed by Sourav".b)
  signed.flush
  document.signature_completed(signed.path)
ensure
  signed&.close!
end

When("the CKYC download journey expires") do
  ckyc_fake.expire_requests!
end

# The real login-as flow on its own session (SecurityAuthBHelpers), so session[:support_user_id] is set
Given("CapHive support Ravi is signed in as Sourav Kumar") do
  @imp = impersonation_session_for(@sourav_user)
end

When("Ravi posts the face check of {string} with a photo") do |label|
  row = lookup_ckyc_row(label)
  @imp.post ckyc_face_auth_kyc_data_path(row), params: { photo: CkycConsentSteps::LIVE_PHOTO }
end

Then("the last initiate asked for consent type {string} with the date of birth {string}") do |type, dob|
  body = ckyc_fake.calls_to(:initiate).last.body
  expect(body["consent_type"]).to eq(type)
  expect(body["auth_values"]).to include(a_hash_including("auth_factor_type" => "DOB", "auth_factor_value" => dob))
end

Then("{string} has a {string} document for {string} to e-sign") do |label, tag, email|
  document = Document.where(owner: lookup_kyc(label), owner_tag: tag).order(:id).last
  expect(document).to be_present
  expect(document.signature_enabled).to be(true)
  expect(document.e_signatures.map(&:email)).to eq([email])
end

Then("the consent form names {string}, {string}, {string} and {string}") do |*values|
  text = HexaPDF::Document.new(io: StringIO.new(consent_form_document("KYC 1").file.read)).pages.map do |pdf_page|
    out = +""
    pdf_page.process_contents(Class.new(HexaPDF::Content::Processor) do
      define_method(:initialize) do |buffer|
        super()
        @buffer = buffer
      end
      define_method(:show_text) { |str| @buffer << decode_text(str) }
      define_method(:show_text_with_positioning) { |arr| @buffer << arr.grep(String).map { |s| decode_text(s) }.join }
    end.new(out))
    out
  end.join
  values.each { |value| expect(text).to include(value) }
end

Then("Meera is told {string}") do |message|
  expect(UserAlertSpy.sent).to include(a_hash_including(user_id: @user.id, message:))
end

Then("the last download sent the signed consent form") do
  file = ckyc_fake.calls_to(:download).last.body["base64_file"]
  expect(Base64.strict_decode64(file)).to include("%signed by Sourav")
end

Then("the last download sent the uploaded consent form") do
  expect(ckyc_fake.calls_to(:download).last.body["base64_file"]).to eq(Base64.strict_encode64(@uploaded_form.file.read))
end

Then("the page has a {string} button") do |label|
  expect(page).to have_button(label)
end

Then("the page has no {string} button") do |label|
  expect(page).to have_no_button(label)
end

Then("the face check is refused as not authorized") do
  @imp.follow_redirect! while @imp.response.redirect?
  expect(@imp.response.body).to match(/Access Denied|not authorized/i)
end
