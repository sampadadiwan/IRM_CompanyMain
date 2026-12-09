# frozen_string_literal: true

# Steps for the payout file features (distribution-payout-files):
#   features/funds/payout_files/payout_file_format.feature   F1 — format setup and confirmation
#   features/security/payout_files_access.feature            F6 — refusals
#
# The cast is business-rules.md "Shared setup": firm Alpha Capital (funds Alpha Growth Fund I in USD, Bharat Fund II
# in INR), Meera Shah (admin + Approver), Anil Rao and Ravi Menon (Approvers), Priya Nair (fund update, no Approver
# role), Vikram Das (view only) and Omar Haddad of Beta Partners. "Given" steps set the history up through the models;
# "When" steps drive the real page in the browser, except the "directly" steps, which are crafted requests in the
# user's own signed-in session (what the page never sends).
module PayoutFilesWorld
  FIRM = "Alpha Capital"
  ACCOUNT_TYPES = "Savings Account, Current Account, NRO Account"
  FUNDS = { "Alpha Growth Fund I" => "USD", "Bharat Fund II" => "INR" }.freeze

  # first name → last name, firm, company admin?, Approver role?, fund → access (:update or :read)
  CAST = {
    "Meera" => { last: "Shah", firm: FIRM, admin: true, approver: true },
    "Anil" => { last: "Rao", firm: FIRM, approver: true, funds: { "Alpha Growth Fund I" => :update, "Bharat Fund II" => :update } },
    "Ravi" => { last: "Menon", firm: FIRM, approver: true, funds: { "Alpha Growth Fund I" => :update } },
    "Priya" => { last: "Nair", firm: FIRM, funds: { "Alpha Growth Fund I" => :update, "Bharat Fund II" => :update } },
    "Vikram" => { last: "Das", firm: FIRM, funds: { "Alpha Growth Fund I" => :read } },
    "Omar" => { last: "Haddad", firm: "Beta Partners", admin: true, approver: true }
  }.freeze

  # The "Active NACHA format" row of Shared setup
  SHARED_NACHA = { kind: "nacha", bank_routing_number: "021000021", bank_name: "FIRST BANK OF AUSTIN",
                   company_id: "1234567890", company_name: "ALPHA GROWTH I", entry_description: "DISTRIB",
                   routing_source: "field:aba_routing_number" }.freeze

  # The page's radio ids, by the label the scenarios use
  KIND_IDS = { "NACHA (US ACH)" => "payout_file_format_kind_nacha",
               "Bank template" => "payout_file_format_kind_bank_template" }.freeze

  def pf_firm(name = FIRM)
    @pf_firms ||= {}
    @pf_firms[name] ||= Entity.find_by(name:) || pf_create_firm(name)
  end

  def pf_create_firm(name)
    firm = FactoryBot.create(:entity, name:, entity_type: "Investment Fund", enable_kycs: true, enable_funds: true, currency: "USD")
    firm.entity_setting.update!(kyc_bank_account_types: ACCOUNT_TYPES)
    # The KYC forms with the Shared setup's fields: one bank code, one account identifier, one plain field
    %w[IndividualKyc NonIndividualKyc].each do |form_name|
      form = FormType.find_or_create_by!(entity: firm, name: form_name)
      pf_add_field(form, "ABA Routing Number", "aba_routing_number", "code")
      pf_add_field(form, "IBAN", "iban", "account")
      pf_add_field(form, "Notes", "notes", nil)
    end
    firm
  end

  def pf_add_field(form, label, name, payout_kind)
    field = FormCustomField.create!(form_type: form, label:, name:, field_type: "TextField", step: "two",
                                    position: form.form_custom_fields.count + 1)
    return unless payout_kind

    field.payout_field = payout_kind
    field.save!
  end

  def pf_fund(name)
    @pf_funds ||= {}
    @pf_funds[name] ||= Fund.find_by(name:) ||
                        FactoryBot.create(:fund, entity: pf_firm, name:, currency: FUNDS.fetch(name))
  end

  def pf_email(first)
    spec = CAST.fetch(first)
    "#{first.downcase}.#{spec[:last].downcase}@#{spec[:firm].parameterize}.pf.test"
  end

  def pf_user(first)
    @pf_users ||= {}
    @pf_users[first] ||= User.find_by(email: pf_email(first)) || pf_create_user(first)
  end

  def pf_create_user(first)
    spec = CAST.fetch(first)
    user = FactoryBot.create(:user, entity: pf_firm(spec[:firm]), first_name: first, last_name: spec[:last], email: pf_email(first))
    user.add_role(:employee)
    user.add_role(:company_admin) if spec[:admin]
    user.add_role(:approver) if spec[:approver]
    (spec[:funds] || {}).each do |fund_name, access|
      permissions = access == :update ? %i[read update] : %i[read]
      AccessRight.create!(entity: pf_firm, owner: pf_fund(fund_name), user_id: user.id, notify: false, permissions:)
    end
    user.reload
  end

  def pf_format(fund_name)
    PayoutFileFormat.find_by(fund_id: pf_fund(fund_name).id)
  end

  # "{today}" → today's date as the screens print it (the active locale's default format)
  def pf_text(text)
    text.gsub("{today}", I18n.with_locale(:en) { I18n.l(Date.current) })
  end

  # The KYC's IFSC/SWIFT box, as the routing source list names it in this site's locale
  def pf_ifsc_source_label
    "#{I18n.t('investor_kyc.bank_routing_number', locale: ENV.fetch('APP_LOCALE', 'en').to_sym)} (KYC)"
  end

  # Signs a cast member in, signing out whoever was signed in before
  def pf_sign_in(first)
    Capybara.reset_session! if @pf_signed_in
    log_in(pf_user(first))
    @pf_signed_in = first
  end

  def pf_open_format(fund_name)
    visit edit_fund_payout_file_format_path(pf_fund(fund_name))
    expect(page).to have_css("#payout_file_format_form")
  end

  def pf_set_check(id, on)
    box = find("##{id}", visible: :all)
    find("label[for='#{id}']").click if box.checked? != on
  end

  def pf_save_page
    find("#save_payout_format").click
    expect(page).to have_css("#payout_format_status")
  end

  # Fills the NACHA settings by their labels on the page
  def pf_fill_nacha(values)
    pf_set_check("payout_file_format_kind_nacha", true) unless find("#payout_file_format_kind_nacha", visible: :all).checked?
    values.each do |label, value|
      case label
      when "Routing number field"
        select(value == "IFSC/SWIFT box" ? pf_ifsc_source_label : value, from: "payout_file_format_routing_source")
      when "Balancing debit"
        pf_set_check("payout_file_format_offset_debit", value == "on")
      else
        fill_in label, with: value.to_s
      end
    end
  end

  # The saved setup history: a save by the maker (alerts go out, as they did then)
  def pf_save_shared(maker, fund_name)
    format = pf_format(fund_name) || PayoutFileFormat.build_for(pf_fund(fund_name))
    format.assign_attributes(SHARED_NACHA)
    format.save_change(by: pf_user(maker)) || raise("shared NACHA format not saved: #{format.errors.full_messages}")
    format
  end

  # ── crafted requests in the user's own session ─────────────────────────────

  def pf_direct_session(first)
    session = ActionDispatch::Integration::Session.new(Rails.application)
    session.host! URI(Capybara.app_host.to_s).host if Capybara.app_host
    session.post("/users/sign_in", params: { user: { email: pf_email(first), password: "password" } })
    session
  end

  # An element carrying this tooltip: Bootstrap moves title to data-bs-original-title once it sets the tooltip up
  def pf_tooltip_css(selector, text)
    # A CSS string in double quotes: only backslash and double quote need escaping, so "fund's" or "&" are fine
    quoted = %("#{text.gsub(/[\\"]/) { |char| "\\#{char}" }}")
    "#{selector}[title=#{quoted}], #{selector}[data-bs-original-title=#{quoted}]"
  end

  def pf_mails(first, subject)
    ActionMailer::Base.deliveries.select { |mail| Array(mail.to).include?(pf_email(first)) && mail.subject == subject }
  end

  def pf_bells(first, message)
    Noticed::Notification.where(recipient: pf_user(first)).includes(:event).select { |n| n.message == message }
  end

  def pf_confirmation_audits(fund_name)
    pf_format(fund_name).audits.select { |audit| Array(audit.audited_changes["status"]).last == "active" }
  end
end
World(PayoutFilesWorld)

# ── setup ─────────────────────────────────────────────────────────────────────

Given("the Alpha Capital payout setup") do
  PayoutFilesWorld::FUNDS.each_key { |name| pf_fund(name) }
  PayoutFilesWorld::CAST.each_key { |first| pf_user(first) }
end

Given("payout user {string} is signed in") do |first|
  pf_sign_in(first)
end

Given("the firm {string} has no account type setting") do |name|
  pf_firm(name).entity_setting.update!(kyc_bank_account_types: nil)
end

Given("the firm {string} has the account types {string}") do |name, types|
  pf_firm(name).entity_setting.update!(kyc_bank_account_types: types)
end

Given("{string} saved the shared NACHA payout format of {string}") do |maker, fund_name|
  pf_save_shared(maker, fund_name)
end

# Saved by Meera and confirmed by the given approver; the alerts of that history are not part of the scenario
Given("the fund {string} has the shared NACHA payout format confirmed by {string}") do |fund_name, confirmer|
  pf_save_shared("Meera", fund_name).confirm!(by: pf_user(confirmer)) || raise("not confirmed")
  ActionMailer::Base.deliveries.clear
  Noticed::Event.where(type: "PayoutFileNotifier").destroy_all
end

Given("{string} may only view the fund {string}") do |first, fund_name|
  AccessRight.where(user_id: pf_user(first).id, owner: pf_fund(fund_name)).find_each { |ar| ar.update!(permissions: %i[read]) }
end

Given("payout user {string} is deactivated") do |first|
  pf_user(first).update!(active: false)
end

# ── on the page ───────────────────────────────────────────────────────────────

When("{string} opens the payout file format of the fund {string}") do |_first, fund_name|
  pf_open_format(fund_name)
end

When("{string} saves the NACHA payout format of {string} with:") do |_first, fund_name, table|
  pf_open_format(fund_name)
  pf_fill_nacha(table.rows_hash)
  pf_save_page
end

When("{string} turns on the balancing debit of {string} with the fund account {string}") do |_first, fund_name, account|
  pf_open_format(fund_name)
  pf_set_check("payout_file_format_offset_debit", true)
  fill_in "Fund account number", with: account
  pf_save_page
end

When("{string} changes the payout format field {string} of {string} to {string}") do |_first, label, fund_name, value|
  pf_open_format(fund_name)
  fill_in label, with: value
  pf_save_page
end

When("{string} saves the payout format page") do |_first|
  pf_save_page
end

When("{string} opens the Confirm Format popup") do |_first|
  find("#confirm_payout_format").click
  expect(page).to have_css("#confirmPayoutFormatModal.show")
end

When("{string} confirms the payout format in the popup") do |_first|
  within("#confirmPayoutFormatModal") { find("#confirm_payout_format_submit").click }
  expect(page).to have_css("#payout_format_status")
end

Then("the payout format badge says {string}") do |text|
  expect(page).to have_css("#payout_format_status .badge", text:)
end

Then("the payout format note says {string}") do |text|
  expect(page).to have_css(".form_card .card-header small", text: pf_text(text))
end

Then("the payout format page says {string}") do |text|
  expect(page).to have_text(pf_text(text))
end

Then("the payout format page does not show {string}") do |text|
  expect(page.html).not_to include(text)
end

Then("the payout format page shows the error {string}") do |text|
  expect(page).to have_css("#payout_format_errors", text:)
end

Then("the payout format page shows the saved fund account {string}") do |text|
  expect(page).to have_css("#payout_offset_saved", text:)
end

Then("the payout format choice {string} is selected") do |label|
  expect(find("##{PayoutFilesWorld::KIND_IDS.fetch(label)}", visible: :all)).to be_checked
end

Then("the payout format choice {string} can be chosen") do |label|
  expect(find("##{PayoutFilesWorld::KIND_IDS.fetch(label)}", visible: :all)).not_to be_disabled
end

Then("the payout format choice {string} is disabled with the tooltip {string}") do |label, tooltip|
  id = PayoutFilesWorld::KIND_IDS.fetch(label)
  expect(find("##{id}", visible: :all)).to be_disabled
  wrapper = page.find(pf_tooltip_css(".form-check", tooltip), visible: :all)
  expect(wrapper).to have_css("##{id}", visible: :all)
end

Then("the account types are paid as:") do |table|
  rows = within("#payout_account_types") do
    all("tbody tr").map { |tr| [tr.find("td", match: :first).text.strip, tr.find("select").find("option[value='#{tr.find('select').value}']").text] }
  end
  expect(rows).to eq(table.raw)
end

Then("the payout format field {string} holds {string}") do |label, value|
  expect(page).to have_field(label, with: value)
end

Then("the routing number field offers exactly {string} and the IFSC\\/SWIFT box") do |label|
  options = find("#payout_file_format_routing_source").all("option").map(&:text).reject { |text| text == "Choose a field" }
  expect(options).to contain_exactly(label, pf_ifsc_source_label)
end

Then("the Confirm Format button is greyed with the tooltip {string}") do |tooltip|
  expect(page.find(pf_tooltip_css("#confirm_payout_format_disabled", tooltip))).to have_css("button[disabled]")
  expect(page).to have_no_css("#confirm_payout_format")
end

Then("the confirm popup says {string}") do |text|
  expect(page).to have_css("#confirmPayoutFormatModal", text: pf_text(text))
end

Then("the confirm popup does not say {string}") do |text|
  expect(page).to have_no_css("#confirmPayoutFormatModal", text:)
end

# ── crafted requests ─────────────────────────────────────────────────────────

# "account_type_map.Savings Account" → payout_file_format[account_type_map][Savings Account]
When("{string} sends a payout format change for {string} directly with {string} set to {string}") do |first, fund_name, param, value|
  key, sub = param.split(".", 2)
  attrs = sub ? { key => { sub => value } } : { key => value }
  @pf_direct = pf_direct_session(first)
  @pf_direct.patch(fund_payout_file_format_path(pf_fund(fund_name)), params: { payout_file_format: attrs })
end

When("{string} confirms the payout format of {string} directly") do |first, fund_name|
  @pf_direct = pf_direct_session(first)
  @pf_direct.patch(confirm_fund_payout_file_format_path(pf_fund(fund_name)))
end

Then("the payout request is refused") do
  expect(@pf_direct.response).to be_redirect
  expect(@pf_direct.response.location).not_to include("payout_file_format")
  @pf_direct.follow_redirect!
  expect(@pf_direct.response.body).to include("Access Denied")
end

Then("the payout request is refused with {string}") do |text|
  @pf_direct.follow_redirect! if @pf_direct.response.redirect?
  expect(CGI.unescapeHTML(@pf_direct.response.body)).to include(text)
end

# ── stored state, mail and bells ─────────────────────────────────────────────

Then("{string} has no stored payout format") do |fund_name|
  expect(pf_format(fund_name)).to be_nil
end

Then("the stored payout format of {string} has the bank routing number {string}") do |fund_name, value|
  expect(pf_format(fund_name).bank_routing_number).to eq(value)
end

Then("the stored payout format of {string} has the company name {string}") do |fund_name, value|
  expect(pf_format(fund_name).company_name).to eq(value)
end

Then("the stored payout format of {string} was changed by {string} and confirmed by {string}") do |fund_name, maker, confirmer|
  format = pf_format(fund_name)
  expect([format.changed_by_id, format.confirmed_by_id]).to eq([pf_user(maker).id, pf_user(confirmer).id])
end

Then("the payout format of {string} is still awaiting confirmation with no confirmation audit") do |fund_name|
  expect(pf_format(fund_name).status).to eq("awaiting")
  expect(pf_confirmation_audits(fund_name)).to be_empty
end

Then("the payout format of {string} has {int} confirmation audit(s)") do |fund_name, count|
  expect(pf_confirmation_audits(fund_name).size).to eq(count)
end

Then("the latest audit of the payout format of {string} shows the fund account number filtered") do |fund_name|
  change = pf_format(fund_name).audits.reorder(:version).last.audited_changes
  expect(change).to have_key("offset_account_number")
  # Neither side of the change holds the digits (Capybara's `all` shadows RSpec's matcher here, so check plainly)
  leaked = Array(change["offset_account_number"]).compact.map(&:to_s).grep(/\d{4}/)
  expect(leaked).to be_empty
end

Then("{string} has {int} email(s) {string}") do |first, count, subject|
  expect(pf_mails(first, subject).size).to eq(count)
end

Then("{string} has {int} bell(s) {string}") do |first, count, message|
  expect(pf_bells(first, message).size).to eq(count)
end

When("the payout alert job runs again for the payout format of {string}") do |fund_name|
  PayoutNotifyJob.perform_now("format", pf_format(fund_name).id)
end

# Payout files are US-only (PayoutFileFormat.site_enabled?): their scenarios run as the US server. The in-process app
# server reads the same ENV, so the page sees it too. Restored after each scenario.
Before("@payout_files") do
  @pf_site_was = ENV.fetch("CURRENT_SITE", nil)
  ENV["CURRENT_SITE"] = "US"
end

After("@payout_files") do
  ENV["CURRENT_SITE"] = @pf_site_was
end

Given("this server is the India deployment") do
  ENV["CURRENT_SITE"] = "IN"
end

When("{string} opens the fund {string}") do |_first, fund_name|
  visit fund_path(pf_fund(fund_name))
  find("button", text: "Actions", match: :first).click
  # Payout File Format sits in the Actions › Fund Setup submenu; hover it so the
  # has / has-no item checks below look at a visible submenu, not a hidden one
  find("#fund_setup_action_menu").hover
end

Then("the fund's Actions menu has no {string} item") do |label|
  expect(page).to have_css(".dropdown-menu.show")
  expect(page).to have_no_css(".dropdown-menu.show .dropdown-item", text: label)
end

Then("the fund's Actions menu has a {string} item") do |label|
  expect(page).to have_css(".dropdown-menu.show .dropdown-item", text: label)
end

When("{string} opens the payout file format page of {string} by its address") do |_first, fund_name|
  visit edit_fund_payout_file_format_path(pf_fund(fund_name))
end

Then("the payout page is refused with {string}") do |text|
  expect(page).to have_text(text)
  expect(page).to have_no_css("#payout_file_format_form")
end

# X20 — a save that also posts status / confirmer / maker / tenant ids
When("{string} sends the shared NACHA payout format of {string} directly with status {string} and confirmed by {string}") do |first, fund_name, status, confirmer|
  attrs = PayoutFilesWorld::SHARED_NACHA.merge(status:, confirmed_by_id: pf_user(confirmer).id, changed_by_id: pf_user(confirmer).id,
                                               entity_id: pf_firm("Beta Partners").id)
  @pf_direct = pf_direct_session(first)
  @pf_direct.patch(fund_payout_file_format_path(pf_fund(fund_name)), params: { payout_file_format: attrs })
end

Then("the stored payout format of {string} was changed by {string} and confirmed by nobody") do |fund_name, maker|
  format = pf_format(fund_name)
  expect([format.changed_by_id, format.confirmed_by_id, format.entity_id]).to eq([pf_user(maker).id, nil, pf_firm.id])
end

# X38 — the maker's save lands while the approver's popup is open
When("{string} saves the entry description {string} for {string} meanwhile") do |maker, value, fund_name|
  format = pf_format(fund_name)
  format.entry_description = value
  format.save_change(by: pf_user(maker)) || raise(format.errors.full_messages.to_sentence)
end

# E88 — history: confirmed with a balancing debit to the fund's own account
Given("the fund {string} has the shared NACHA payout format with the fund account {string} confirmed by {string}") do |fund_name, account, confirmer|
  format = pf_save_shared("Meera", fund_name)
  format.assign_attributes(offset_debit: true, offset_account_number: account)
  format.save_change(by: pf_user("Meera")) || raise(format.errors.full_messages.to_sentence)
  format.confirm!(by: pf_user(confirmer)) || raise("not confirmed")
  ActionMailer::Base.deliveries.clear
  Noticed::Event.where(type: "PayoutFileNotifier").destroy_all
end
