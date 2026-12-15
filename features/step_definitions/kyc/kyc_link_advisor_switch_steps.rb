# frozen_string_literal: true

# Steps for features/kyc/kyc_link_advisor_switch.feature: an advisor with two clients completes a client's KYC from
# the KYC email link, signed in as the other client or not signed in at all, and the link switches them into the
# link's client (ApplicationController#switch_advisor_into_link_investor).
# The upload / extraction / form / Send To Fund steps are kyc_advisor_doc_extraction_steps.rb and
# kyc_send_to_fund_steps.rb.

# ── Setup ────────────────────────────────────────────────────────────────────

# As the Background's first client: a KYC with only the investor's name on it, sent on 1 Dec, and a commitment to the
# fund (folios are unique per fund). Returns the KYC.
def blank_kyc_with_commitment(investor, folio_id)
  blanks = %i[PAN birth_date address corr_address bank_name bank_branch bank_account_type bank_account_number ifsc_code].index_with(nil)
  kyc = FactoryBot.build(:investor_kyc, entity: @entity, investor:, form_type: @form_type,
                                        full_name: investor.investor_name, submission_status: "link_sent",
                                        link_sent_at: Time.zone.local(2026, 12, 1, 10), expiry_date: Date.new(2099, 12, 31), **blanks)
  kyc.save!(validate: false)
  @capital_commitment = FactoryBot.build(:capital_commitment, fund: @fund, entity: @entity, investor:, investor_kyc: kyc,
                                                              folio_id:, orig_folio_committed_amount_cents: 1_000_000_00)
  expect(CapitalCommitmentCreate.call(capital_commitment: @capital_commitment).success?).to be(true)
  kyc
end

# A second client of the same advisor, set up as the Background set up the first: a blank KYC and a commitment to the
# fund, and the advisor added on that commitment through its Actions menu. The first client's records stay current.
Given("the advisor {string} also advises {string}, another investor with a blank KYC for a commitment to the fund") do |email, name|
  # The first client's records: the shared steps below replace them
  first = { investor: @investor, investor_kyc: @investor_kyc, capital_commitment: @capital_commitment,
            investor_entity: @investor_entity, investor_user: @investor_user }
  @kycs_by_investor = { @investor.investor_name => @investor_kyc }

  # The second client, with one plain contact of its own, like the first
  step %(there is an existing investor "name=#{name}" with "1" users)
  # The first client has A-101
  @kycs_by_investor[name] = blank_kyc_with_commitment(@investor, "A-102")

  # The advisor already exists (the Background created them): only the grant is added, on this commitment
  step "I go to Add Investor Advisor page for commmitment"
  fill_in("investor_advisor_email", with: email)
  click_on("Save")
  step "Investor Advisor is successfully created"

  # Back to the first client
  @investor, @investor_kyc, @capital_commitment, @investor_entity, @investor_user = first.values_at(:investor, :investor_kyc, :capital_commitment, :investor_entity, :investor_user)
end

# The advisor's own firm is itself an investor in the fund, with the advisor an approved contact of it. The fund grants
# access to the investor record, not to the advisor. Returns nothing; the KYC is registered under the firm's name.
def own_firm_invests_in_fund(firm, advisor)
  firm.permissions.set(:enable_funds)
  firm.save!
  own = FactoryBot.create(:investor, entity_id: @entity.id, investor_entity_id: firm.id, investor_name: firm.name, category: "LP")
  InvestorAccess.create!(investor: own, user: advisor, entity_id: @entity.id, email: advisor.email,
                         first_name: advisor.first_name, last_name: advisor.last_name, approved: true, email_enabled: true)
  AccessRight.create!(owner: @fund, access_to_investor_id: own.id, entity_id: @entity.id, notify: false)
  (@kycs_by_investor ||= {})[firm.name] = blank_kyc_with_commitment(own, "A-103")
end

# H4 — an Investor-type own firm, where the advisor holds only the investor_advisor role at home
Given("the advisor {string}'s own firm {string} also invests in the fund, with a blank KYC for its commitment") do |email, firm_name|
  firm = Entity.find_by!(name: firm_name)
  firm.update_columns(entity_type: "Investor")
  advisor = User.find_by!(email:)
  # At home: only the investor_advisor role (home_role_names with no advisor_entity_roles)
  advisor.update_columns(advisor_entity_id: firm.id, advisor_entity_roles: nil)
  own_firm_invests_in_fund(firm, advisor)
end

# H5 — the own firm stays an "Investor Advisor" firm, with the home roles the firm gave the advisor at sign-up
# (employee, investor_advisor). At home on any page outside a KYC link, the persona dropdown
# switches such an advisor into their first client (investor_advisors/_personas).
Given("the advisor {string}'s own advisory firm {string} also invests in the fund, with a blank KYC for its commitment") do |email, firm_name|
  firm = Entity.find_by!(name: firm_name)
  expect(firm.entity_type).to eq("Investor Advisor")
  advisor = User.find_by!(email:)
  expect(advisor.advisor_entity_id).to eq(firm.id)
  own_firm_invests_in_fund(firm, advisor)
end

# The persona is saved on the user (users.entity_id / investor_advisor_id), so it holds whether or not they are signed in
Given("the advisor {string} was last switched into {string}") do |email, name|
  @advisor = User.find_by!(email:)
  grant = InvestorAdvisor.joins(:entity).find_by!(user_id: @advisor.id, entities: { name: })
  grant.switch(@advisor)
  expect(@advisor.reload.entity.name).to eq(name)
end

# As the KYC page's Send KYC does: one email per contact who can see the KYC, the advisor among them. The inbox is
# not cleared: the link step picks each client's email by its KYC, so two clients' emails can sit side by side (H6)
Given("the fund admin has sent the KYC form for {string}") do |name|
  kyc = @kycs_by_investor.fetch(name)
  kyc.send_kyc_form_to_user = true
  kyc.send_kyc_form
end

# ── The advisor's actions ────────────────────────────────────────────────────

# The "Fill in KYC" button of the latest KYC email to the advisor. Its host is the fund's sub-domain, so only the
# path and query are visited (the test server is on localhost)
When("the advisor opens the {string} KYC link in their email") do |name|
  @investor_kyc = @kycs_by_investor.fetch(name)
  hrefs = ActionMailer::Base.deliveries.select { |mail| mail.to.include?(@advisor.email) }.filter_map do |mail|
    Capybara.string((mail.html_part || mail).body.decoded).first(:link, "Fill in KYC", minimum: 0)&.[](:href)
  end
  # The email for this client's KYC, not just the latest one: with two clients' emails in the inbox (H6) each link
  # names its KYC in its signed id
  hrefs = hrefs.select do |href|
    signed_id = Rack::Utils.parse_query(URI(href).query)["signed_id"]
    ApplicationRecord.verify_shared_access_token(signed_id)&.dig(:record_id).to_i == @investor_kyc.id
  end
  expect(hrefs).not_to be_empty, "no KYC email for #{name} with a Fill in KYC button reached #{@advisor.email}"
  visit(URI(hrefs.last).request_uri)
end

# H6 — a second client's link opened in another tab while the first client's KYC is still open in this one
When("the advisor opens the {string} KYC link in a second tab") do |name|
  # Remember which tab holds which client's KYC (this one: the KYC opened last), to go back to it
  (@kyc_tabs ||= {})[@kycs_by_investor.key(@investor_kyc)] = current_window
  switch_to_window(open_new_window)
  step %(the advisor opens the "#{name}" KYC link in their email)
  @kyc_tabs[name] = current_window
end

When("the advisor goes back to the {string} tab") do |name|
  switch_to_window(@kyc_tabs.fetch(name))
  # The steps that follow (uploads, form, KYC status) act on this tab's KYC
  @investor_kyc = @kycs_by_investor.fetch(name)
end

When("I go to the dashboard") do
  visit(dashboard_entities_path)
end

# ── Outcomes ─────────────────────────────────────────────────────────────────

# The topbar persona dropdown (investor_advisors/_personas) selects the grant the user is switched into
Then("the persona shown is {string}") do |name|
  expect(page).to have_select("investor_advisor", selected: name, visible: :all)
end

# "Self" = at home, as the dropdown's Self (InvestorAdvisor.revert) leaves them
Then("the advisor's saved persona is {string}") do |name|
  @advisor.reload
  if name == "Self"
    expect(@advisor.entity_id).to eq(@advisor.advisor_entity_id)
    expect(@advisor.investor_advisor_id).to be_nil
    next
  end

  expect(@advisor.entity.name).to eq(name)
  expect(@advisor.investor_advisor_id).to eq(InvestorAdvisor.find_by!(user_id: @advisor.id, entity_id: @advisor.entity_id).id)
end

Then("I am asked to sign in") do
  expect(page).to have_current_path(new_user_session_path, ignore_query: true)
end
