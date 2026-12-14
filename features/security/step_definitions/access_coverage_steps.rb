# Steps for the 2026-12-08 "who can see what" coverage review (access.md gaps 1, 2, 3, 5):
#   features/security/support_acting_as_lp_scope.feature   (@funds)     — gap 1: support's acting session
#   features/security/lp_lists_only_own_rows.feature        (@funds)     — gap 3: LP remittance/payment lists
#   features/security/fund_root_folder_grant.feature        (@documents) — gap 2: root-folder grant cascade
#   features/security/tag_grant_exact_match.feature         (@core)      — gap 5: tag grant substring match
#
# One fund firm, one fund, two LPs (Kiran and Meera), each with their own investor entity, LP user,
# approved investor access, fund access right, commitment, remittance and distribution payment.
# Everything is reached through the AccessCovWorld helpers below (acov_ prefix), so nothing here
# clashes with the many other "Kiran"/"Meera" steps in the suite.
# Support users (Anita) come from the two-factor cast (TwoFactorRequiredWorld: tfa_user, tfa_firm).

require "tempfile"

module AccessCovWorld
  # The fund firm of the coverage scenarios, created on first use
  def acov_firm(name)
    @acov_firms ||= {}
    @acov_firms[name] ||= Entity.find_by(name:) ||
                          FactoryBot.create(:entity, name:, entity_type: "Investment Fund", enable_funds: true,
                                                     enable_documents: true, currency: "INR")
  end

  # The fund firm's company admin (the fund manager), created on first use
  def acov_fund_manager(firm_name)
    @acov_managers ||= {}
    @acov_managers[firm_name] ||= begin
      user = FactoryBot.create(:user, entity: acov_firm(firm_name), first_name: "Gita", last_name: "Manager")
      user.add_role(:company_admin)
      user.reload
    end
  end

  # A fund of the firm, created on first use
  def acov_fund(name, firm_name)
    @acov_funds ||= {}
    @acov_funds[name] ||= Fund.find_by(name:) || FactoryBot.create(:fund, entity: acov_firm(firm_name), name:, currency: "INR")
  end

  # The LP: investor entity "<name> Family Trust", its investor row in the fund firm, one LP user with
  # an approved investor access. Kept by first name.
  def acov_lp(name)
    @acov_lps ||= {}
    @acov_lps.fetch(name)
  end

  def acov_create_lp(name, firm_name, tag_list: nil)
    @acov_lps ||= {}
    firm = acov_firm(firm_name)
    investor_entity = FactoryBot.create(:entity, name: "#{name} Family Trust", entity_type: "Investor")
    investor = FactoryBot.create(:investor, investor_entity:, entity: firm, investor_name: investor_entity.name,
                                            tag_list:)
    user = FactoryBot.create(:user, entity: investor_entity, first_name: name, last_name: "Lp")
    InvestorAccess.create!(investor:, user:, entity_id: firm.id, first_name: user.first_name,
                           last_name: user.last_name, email: user.email, approved: true)
    @acov_lps[name] = { investor:, user: user.reload, entity: investor_entity }
  end

  # The fund-level right "the investors are added to the fund" grants, for one investor
  def acov_grant_fund(fund, investor)
    AccessRight.create!(owner: fund, access_type: "Fund", metadata: "Investor", access_to_investor_id: investor.id,
                        entity: fund.entity, notify: false)
  end

  # The LP's commitment in the fund, with a readable folio id ("KIRAN-F1")
  def acov_commitment(name, fund)
    @acov_commitments ||= {}
    @acov_commitments[[name, fund.id]] ||= begin
      commitment = FactoryBot.build(:capital_commitment, fund:, investor: acov_lp(name)[:investor],
                                                         folio_id: "#{name.upcase}-F1",
                                                         orig_folio_committed_amount_cents: 100_000_000)
      result = CapitalCommitmentCreate.call(capital_commitment: commitment)
      expect(result.success?).to eq(true)
      commitment.reload
    end
  end

  # One remittance per LP on an Upload-basis call (no remittances are generated for it), as
  # features/funds/lp_fund_stats.feature builds them
  def acov_remittance(name, fund, call)
    @acov_remittances ||= {}
    @acov_remittances[name] ||= begin
      commitment = acov_commitment(name, fund)
      FactoryBot.create(:capital_remittance, fund:, entity: fund.entity, capital_call: call, capital_commitment: commitment,
                                             investor: commitment.investor, folio_id: commitment.folio_id,
                                             folio_committed_amount_cents: commitment.folio_committed_amount_cents)
    end
  end

  # One distribution payment per LP on a distribution that generates none of its own
  def acov_payment(name, fund, distribution)
    @acov_payments ||= {}
    @acov_payments[name] ||= begin
      commitment = acov_commitment(name, fund)
      FactoryBot.create(:capital_distribution_payment, fund:, entity: fund.entity, capital_distribution: distribution,
                                                       investor: commitment.investor, folio_id: commitment.folio_id,
                                                       capital_commitment: commitment)
    end
  end

  # A signed-in plain HTTP session (no browser) for an xlsx download, as
  # features/step_definitions/funds/capital_commitment_xlsx_export_steps.rb does
  def acov_xlsx_rows(user, path, params)
    session = ActionDispatch::Integration::Session.new(Rails.application)
    session.post "/users/sign_in", params: { user: { email: user.email, password: "password" } }
    session.get path, params: params
    expect(session.response.status).to eq(200)
    file = Tempfile.new(["acov_export", ".xlsx"], binmode: true)
    file.write(session.response.body)
    file.rewind
    Roo::Spreadsheet.open(file.path, extension: :xlsx).sheet(0).to_a
  end

  # The values of one column of a downloaded sheet (header row dropped)
  def acov_column(rows, header)
    index = rows.first.index(header)
    expect(index).not_to be_nil, "No #{header.inspect} column in #{rows.first.inspect}"
    rows.drop(1).map { |row| row[index].to_s }
  end
end
World(AccessCovWorld)

# ── Data ──────────────────────────────────────────────────────────────────────

# Two LPs in one fund, each with a fund grant, a commitment, a remittance on "Call 1" and a
# distribution payment on "Distribution 1"
Given("the fund {string} of {string} has LPs Kiran and Meera, each with a remittance and a distribution payment") do |fund_name, firm_name|
  acov_fund_manager(firm_name)
  @fund = acov_fund(fund_name, firm_name)
  call = FactoryBot.create(:capital_call, fund: @fund, entity: @fund.entity, call_basis: "Upload", name: "Call 1")
  distribution = FactoryBot.create(:capital_distribution, fund: @fund, entity: @fund.entity, generate_payments: false,
                                                          title: "Distribution 1")
  %w[Kiran Meera].each do |name|
    acov_create_lp(name, firm_name)
    acov_grant_fund(@fund, acov_lp(name)[:investor])
    acov_remittance(name, @fund, call)
    acov_payment(name, @fund, distribution)
  end
  # Guard: each LP's own rows really are in the fund, so "only Kiran's" below can only be scoping
  expect(@fund.capital_remittances.pluck(:folio_id)).to contain_exactly("KIRAN-F1", "MEERA-F1")
  expect(@fund.capital_distribution_payments.pluck(:folio_id)).to contain_exactly("KIRAN-F1", "MEERA-F1")
end

# Two LPs in one fund, each with a fund grant and a commitment (whose document folder sits under the
# fund's own folder, /Funds/<fund>/Commitments/<LP>)
Given("the fund {string} of {string} has LPs Kiran and Meera, each with a commitment") do |fund_name, firm_name|
  acov_fund_manager(firm_name)
  @fund = acov_fund(fund_name, firm_name)
  %w[Kiran Meera].each do |name|
    acov_create_lp(name, firm_name)
    acov_grant_fund(@fund, acov_lp(name)[:investor])
    acov_commitment(name, @fund)
  end
end

# An uploaded (not generated) document on Meera's commitment, in her commitment's folder
Given("Meera's commitment has the uploaded document {string}") do |doc_name|
  commitment = acov_commitment("Meera", @fund)
  @acov_doc = Document.create!(name: doc_name, folder: commitment.document_folder, owner: commitment,
                               entity_id: @fund.entity_id, user: acov_fund_manager(@fund.entity.name),
                               file: File.new("public/img/whatsappQR.png", "r"))
  # Guard: the folder really is inside the fund's folder tree, below the root the grant goes on
  expect(commitment.document_folder.ancestor_ids).to include(@fund.document_folder.id)
  # Guard: before the folder grant Kiran cannot see it, so a later "can see" can only be the grant
  expect(Document.for_investor(acov_lp("Kiran")[:user], @fund.entity_id).exists?(id: @acov_doc.id)).to eq(false)
end

# The grant the Access tab of a folder makes: one investor, and folder grants always cascade
# (AccessRightsController#create forces cascade=true for a Folder)
Given("the fund manager shares the fund's own folder with Kiran") do
  root = @fund.document_folder
  AccessRight.create!(owner: root, access_type: "Folder", access_to_investor_id: acov_lp("Kiran")[:investor].id,
                      entity_id: root.entity_id, metadata: "All", cascade: true, notify: false)
end

# Investors of the fund firm, each with an LP user and an approved investor access, tagged as given
Given("the fund {string} of {string} has investors tagged:") do |fund_name, firm_name, table|
  acov_fund_manager(firm_name)
  @fund = acov_fund(fund_name, firm_name)
  table.hashes.each do |row|
    acov_create_lp(row["name"], firm_name, tag_list: row["tags"])
  end
end

# A fund of another firm, which the support user has no mapping to
Given("{string} has a fund {string}") do |firm_name, fund_name|
  @acov_other_fund = FactoryBot.create(:fund, entity: tfa_firm(firm_name), name: fund_name, currency: "INR")
end

# Anita may Login as Kiran's own firm (the investor entity), and only that firm
Given("{string} may Login as the LP user of {string}") do |support_name, lp_name|
  entity = acov_lp(lp_name)[:entity]
  # The firm lets CapHive support in (the admin console's scope reads this permission)
  entity.permissions.set(:enable_support)
  entity.save!
  FactoryBot.create(:support_client_mapping, user: tfa_user(support_name), entity:, enabled: true,
                                             enable_user_login: true, end_date: Date.new(2027, 12, 31))
  # Guard: the support user has the funds module, so a refusal below is the policy, not the module switch
  expect(tfa_user(support_name).enable_funds).to eq(true)
end

# ── Actions (through the screens) ─────────────────────────────────────────────

# The admin console's "Click To Login" button and its confirmation popup, for an LP user
When("I use Click To Login on the admin page of the LP user of {string}") do |lp_name|
  user = acov_lp(lp_name)[:user]
  visit admin_user_path(user)
  expect(page).to have_content(user.email, wait: 10)
  click_on("Click To Login")
  within("#loginAsModal") { click_on("Sign in as #{user.first_name}") }
  expect(page).to have_content("Signed in as #{user.full_name}", wait: 10)
end

When("I log in as the LP user of {string}") do |lp_name|
  @investor_user = acov_lp(lp_name)[:user]
  @user = @investor_user
  log_in(@user)
end

When("I log in as the fund manager of {string}") do |firm_name|
  @user = acov_fund_manager(firm_name)
  log_in(@user)
end

When("I open the remittance page of {string}") do |lp_name|
  visit capital_remittance_path(@acov_remittances.fetch(lp_name))
end

When("I open the page of the other firm's fund") do
  visit fund_path(@acov_other_fund)
end

When("I open the page of the fund") do
  visit fund_path(@fund)
end

When("I open the document {string} by its link") do |doc_name|
  visit document_path(Document.find_by!(name: doc_name, entity_id: @fund.entity_id))
end

# Fund page › Manage ▾ › Access › Grant Access, "All Stakeholders with Tag"
When("I grant fund access to all stakeholders with the tag {string}") do |tag|
  visit fund_path(@fund)
  click_tab("Access")
  click_on("Grant Access")
  expect(page).to have_css("#access_rights_form", wait: 15)
  select("All Stakeholders with Tag", from: "access_right_email_or_cat")
  fill_in("tag_list", with: tag)
  within("#access_rights_form") { click_on("Save") }
  # The new rows are appended to the Access list by turbo stream
  expect(page).to have_css("#access_rights_table", wait: 15)
  # Wait for the request to finish writing the rows
  page.document.synchronize(15) do
    raise Capybara::ExpectationNotMet, "no fund grants yet" unless AccessRight.exists?(owner: @fund)
  end
end

# ── Outcomes ──────────────────────────────────────────────────────────────────

Then("I am refused with Access Denied") do
  expect(page).to have_content("Access Denied", wait: 10)
end

Then("I see Kiran's remittance and not Meera's") do
  expect(page).to have_content("KIRAN-F1", wait: 10)
  expect(page).to have_no_content("MEERA-F1")
end

Then("the Calls section lists only folio {string}") do |folio|
  within("#collapseCalls") do
    expect(page).to have_content(folio, wait: 15)
    other = %w[KIRAN-F1 MEERA-F1] - [folio]
    other.each { |f| expect(page).to have_no_content(f) }
  end
end

Then("the Distributions section lists only folio {string}") do |folio|
  within("#collapseDistributions") do
    expect(page).to have_content(folio, wait: 15)
    other = %w[KIRAN-F1 MEERA-F1] - [folio]
    other.each { |f| expect(page).to have_no_content(f) }
  end
end

Then("the remittances xlsx download of {string} for the fund has only folio {string}") do |lp_name, folio|
  rows = acov_xlsx_rows(acov_lp(lp_name)[:user], "/capital_remittances.xlsx", { fund_id: @fund.id, all: true })
  expect(acov_column(rows, "Folio ID")).to eq([folio])
end

Then("the distribution payments xlsx download of {string} for the fund has only folio {string}") do |lp_name, folio|
  rows = acov_xlsx_rows(acov_lp(lp_name)[:user], "/capital_distribution_payments.xlsx", { fund_id: @fund.id, all: true })
  expect(acov_column(rows, "Folio No")).to eq([folio])
end

Then("the fund documents panel does not list {string}") do |doc_name|
  expect(page).to have_css("#documents_frame #docs_index", wait: 15)
  names = all("#documents_frame tr[id^='document_']").map { |row| row.first("td.text-col a").text.strip }
  expect(names).not_to include(doc_name)
end

Then("the fund's access rights go to {string} only") do |names|
  expected = names.split(",").map { |n| acov_lp(n.strip)[:investor].id }
  granted = AccessRight.where(owner: @fund).pluck(:access_to_investor_id)
  expect(granted).to match_array(expected)
end

Then("the fund's Access list shows {string} and not {string}") do |shown, hidden|
  visit fund_path(@fund)
  click_tab("Access")
  within("#access_rights_table") do
    expect(page).to have_content(acov_lp(shown)[:investor].investor_name, wait: 15)
    expect(page).to have_no_content(acov_lp(hidden)[:investor].investor_name)
  end
end
