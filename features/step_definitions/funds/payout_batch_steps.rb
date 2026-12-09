# frozen_string_literal: true

# Steps for the payout file download features (distribution-payout-files, phase 2):
#   features/funds/payout_files/payout_download.feature    F2 — preview, download, batches, tab, alerts
#   features/funds/payout_files/payout_nacha_file.feature  F3 — the NACHA file, line by line against golden files
#   features/security/payout_files_access.feature          F6 — refusals (batch rows)
#
# Built on PayoutFilesWorld (payout_file_steps.rb): the same firm, funds and cast. The distribution "Q3 2026 Income"
# and its 6 payments are business-rules.md "Shared setup" P1–P6. "Given" steps set history up through the models;
# "When" steps drive the real page in the browser, except the "directly" steps (crafted requests in the user's session).
module PayoutBatchesWorld
  # P1–P6: investor / KYC name, individual?, ABA, account, account type, net payable (dollars), folio
  PAYMENTS = {
    "P1" => { name: "Meera Shah", individual: true, aba: "021000021", account: "12884421", type: "Current Account", amount: "400000", folio: "AGF-0012" },
    "P2" => { name: "Oak Trust LLC", individual: false, aba: "121000358", account: "7700339910", type: "Current Account", amount: "350000", folio: "AGF-0031" },
    "P3" => { name: "R. Iyer", individual: true, aba: "026009593", account: "55501187", type: "Savings Account", amount: "250000", folio: "AGF-0044" },
    "P4" => { name: "Blue Pine LP", individual: false, aba: "021000021", account: "44556677", type: "Current Account", amount: "120000", folio: "AGF-0050", awaiting: true },
    "P5" => { name: "Harbor Family Office", individual: false, aba: "02100002", account: "66778899", type: "Current Account", amount: "80000", folio: "AGF-0061" },
    "P6" => { name: "Cedar Partners", individual: false, aba: "021000021", account: "99887766", type: "NRO Account", amount: "50000", folio: "AGF-0072" }
  }.freeze

  # The other distributions of Shared setup: title → approved?, payments (copies of P1 / P3)
  DISTRIBUTIONS = {
    "Q3 2026 Income" => { approved: true, payments: %w[P1 P2 P3 P4 P5 P6] },
    "Q4 2026 Special" => { approved: false, payments: %w[P1 P3] },
    "Q4 2026 Return" => { approved: true, payments: %w[P1 P3] }
  }.freeze

  def pb_distribution(title)
    @pb_distributions ||= {}
    @pb_distributions[title] ||= CapitalDistribution.find_by(title:) || pb_create_distribution(title)
  end

  def pb_create_distribution(title)
    spec = DISTRIBUTIONS.fetch(title)
    fund = pf_fund("Alpha Growth Fund I")
    distribution = CapitalDistribution.new(fund:, entity: fund.entity, title:, distribution_date: Date.new(2026, 9, 30),
                                           income_cents: 0, cost_of_investment_cents: 0, reinvestment_cents: 0,
                                           generate_payments: false, approved: spec[:approved])
    distribution.save!(validate: false)
    spec[:payments].each { |key| pb_create_payment(distribution, key) }
    distribution
  end

  # The LP's investor, KYC (bank details as P1–P6) and commitment in Alpha Growth Fund I, made once
  def pb_commitment(key)
    @pb_commitments ||= {}
    @pb_commitments[key] ||= begin
      spec = PAYMENTS.fetch(key)
      firm = pf_firm
      fund = pf_fund("Alpha Growth Fund I")
      investor_entity = Entity.find_by(name: spec[:name]) || FactoryBot.create(:entity, name: spec[:name], entity_type: "Investor")
      investor = Investor.find_by(entity_id: firm.id, investor_entity_id: investor_entity.id) ||
                 FactoryBot.create(:investor, entity: firm, investor_entity:, investor_name: spec[:name])
      kind = spec[:individual] ? "individual" : "non_individual"
      form_type = FormType.find_by(entity: firm, name: spec[:individual] ? "IndividualKyc" : "NonIndividualKyc")
      kyc = FactoryBot.build(:investor_kyc, entity: firm, investor:, kyc_type: kind, full_name: spec[:name], form_type:,
                                            bank_name: "Chase", bank_branch: "Austin", bank_account_type: spec[:type],
                                            bank_account_number: spec[:account], ifsc_code: "CHASUS33",
                                            json_fields: { "aba_routing_number" => spec[:aba] }, esign_emails: nil,
                                            # E102 — only verified KYCs are paid; P1–P6 are verified unless a scenario changes it
                                            submission_status: "verified", verified: true)
      kyc.type = kyc.type_from_kyc_type
      kyc.save!(validate: false)
      # P4 — a bank change made by Priya, awaiting a second approver
      if spec[:awaiting]
        BankDetailChange.create!(entity: firm, investor_kyc_id: kyc.id, changed_by: pf_user("Priya"), changed_by_side: "fund",
                                 source: "screen", changed_fields: "bank_account_number",
                                 old_account_last4: "1111", new_account_last4: spec[:account].last(4), status: "awaiting")
      end
      commitment = FactoryBot.create(:capital_commitment, fund:, entity: firm, investor:, investor_kyc: kyc, unit_type: "Series A",
                                                          folio_id: spec[:folio], folio_currency: "USD",
                                                          folio_committed_amount_cents: 100_000_000_00)
      CapitalCommitment.find(commitment.id)
    end
  end

  def pb_create_payment(distribution, key)
    spec = PAYMENTS.fetch(key)
    commitment = pb_commitment(key)
    payment = CapitalDistributionPayment.new(fund: distribution.fund, entity: distribution.entity, capital_distribution: distribution,
                                             investor: commitment.investor, capital_commitment: commitment, folio_id: spec[:folio],
                                             investor_name: spec[:name], completed: false)
    payment.save!(validate: false)
    # As a real payment carries it: with no fee entries the net payable is the income (income + fees + cost of
    # investment − reinvestment), so completing it — which recomputes the net payable — keeps the same amount (E101)
    cents = BigDecimal(spec[:amount]) * 100
    payment.update_columns(net_payable_cents: cents, income_cents: cents)
    payment
  end

  # "P1" in a distribution → its payment
  def pb_payment(key, title = "Q3 2026 Income")
    pb_distribution(title).capital_distribution_payments.find_by!(folio_id: PAYMENTS.fetch(key)[:folio])
  end

  def pb_kyc(key)
    pb_commitment(key).investor_kyc
  end

  # One change to a payment or its KYC, as the edge cases of business-rules.md § 3 / § 4 describe them
  def pb_change(key, what, value)
    payment = pb_payment(key)
    kyc = pb_kyc(key)
    case what
    when "net payable"
      cents = BigDecimal(value.delete(",")) * 100
      payment.update_columns(net_payable_cents: cents, income_cents: cents)
    when "completed" then payment.update_columns(completed: value == "yes", payment_date: value == "yes" ? Date.new(2026, 12, 11) : nil)
    when "no KYC" then pb_commitment(key).update_columns(investor_kyc_id: nil)
    when "account" then kyc.update_columns(bank_account_number: value)
    when "routing" then kyc.update_columns(json_fields: (kyc.json_fields || {}).merge("aba_routing_number" => value))
    when "account type" then kyc.update_columns(bank_account_type: value)
    when "name" then kyc.update_columns(full_name: value)
    # E102 — "no": submitted but nobody verified it (the UnVerify state)
    when "verified" then kyc.update_columns(verified: value == "yes", submission_status: value == "yes" ? "verified" : "completed")
    when "folio" then payment.update_columns(folio_id: value)
    else raise "unknown payment change #{what}"
    end
    # The commitment's KYC is cached on this world; read it fresh next time
    @pb_commitments&.delete(key) if what == "no KYC"
  end

  # "{date 2026-12-14}" → that date as the screens print it; then PayoutFilesWorld's "{today}"
  def pb_text(text)
    pf_text(text.gsub(/\{date (\d{4}-\d{2}-\d{2})\}/) { I18n.with_locale(:en) { I18n.l(Date.iso8601(Regexp.last_match(1))) } })
  end

  def pb_open_distribution(title)
    visit capital_distribution_path(pb_distribution(title))
    expect(page).to have_css("#payments-tab")
  end

  def pb_open_actions
    find("button", text: "Actions", match: :first).click
    expect(page).to have_css(".dropdown-menu.show")
  end

  def pb_open_preview(title)
    pb_open_distribution(title)
    pb_open_actions
    find("#download_payout_file_btn").click
    expect(page).to have_css("#payoutDownloadModal.show")
  end

  # Clicks Download File and keeps what the browser saved
  def pb_click_download
    page.driver.with_playwright_page do |pw|
      download = pw.expect_download { pw.locator("#payout_download_submit").click }
      @pb_download = { name: download.suggested_filename, bytes: File.binread(download.path) }
    end
  end

  def pb_rows(css)
    within(css) { all("tbody tr").map { |tr| tr.all("td").map { |td| td.text.gsub(/\s+/, " ").strip } } }
  end

  def pb_batch(number, title = "Q3 2026 Income")
    PayoutBatch.find_by!(capital_distribution_id: pb_distribution(title).id, number:)
  end

  # A signed-in session for a cast member or an investor contact made by this world
  def pb_session(first)
    email = (@pb_contacts || {})[first]
    return pf_direct_session(first) unless email

    session = ActionDispatch::Integration::Session.new(Rails.application)
    session.post("/users/sign_in", params: { user: { email:, password: "password" } })
    session
  end

  def pb_direct_download(first, title, preview_at: 1.minute.ago, effective_date: Date.current + 1)
    @pf_direct = pf_direct_session(first)
    @pf_direct.post(capital_distribution_payout_batches_path(pb_distribution(title)),
                    params: { effective_date: effective_date.iso8601, preview_at: preview_at.to_i })
  end
end
World(PayoutBatchesWorld)

# ── setup ─────────────────────────────────────────────────────────────────────

Given("the distribution {string} with its payments") do |title|
  pb_distribution(title)
end

Given("the Q3 payments are changed:") do |table|
  table.hashes.each { |row| pb_change(row["payment"], row["change"], row["value"]) }
end

Given("the payout clock reads {string}") do |time|
  # Keep the signed-in session alive at the travelled time (features/support/evergreen_session_cookie.rb)
  allow_any_instance_of(User).to receive(:timeout_in).and_return(100.years)
  EvergreenSessionCookie.travelling = true
  travel_to Time.zone.parse(time)
end

Given("{string} confirms the bank change of {string} meanwhile") do |first, key|
  BankDetailChange.awaiting.where(investor_kyc_id: pb_kyc(key).id).find_each do |change|
    change.update!(status: "confirmed", confirmed_by: pf_user(first), confirmed_at: Time.current)
  end
end

Given("{string} has downloaded the payout file of {string}") do |first, title|
  result = PayoutBatchCreate.call(capital_distribution: pb_distribution(title), user: pf_user(first), effective_date: Date.current + 1, preview_at: nil)
  raise "not downloaded: #{result[:error]}" unless result.success?

  ActionMailer::Base.deliveries.clear
  Noticed::Event.where(type: "PayoutFileNotifier").destroy_all
end

# The download history ended in a cancellation (phase 4 adds the screen for it)
Given("batch {int} of {string} was cancelled by {string} with {string}") do |number, title, first, reason|
  pb_batch(number, title).cancel!(by: pf_user(first), reason:) || raise("not cancelled")
end

Given("payment {string} is deleted") do |key|
  pb_payment(key).destroy!
end

Given("file storage is failing") do
  allow_any_instance_of(FileUploader::Attacher).to receive(:attach).and_raise(Shrine::Error, "storage down")
  allow(ExceptionNotifier).to receive(:notify_exception).and_call_original
end

# X25, E90 — the distribution stops being approved while the user's page is open
Given("the distribution {string} is unapproved meanwhile") do |title|
  pb_distribution(title).update_column(:approved, false)
end

When("{string} saves the entry description {string} for the fund {string}") do |maker, value, fund_name|
  format = pf_format(fund_name)
  format.entry_description = value
  format.save_change(by: pf_user(maker)) || raise(format.errors.full_messages.to_sentence)
end

# ── on the page ───────────────────────────────────────────────────────────────

When("{string} opens the payout distribution {string}") do |_first, title|
  pb_open_distribution(title)
end

When("{string} opens the distribution's Actions menu for {string}") do |_first, title|
  pb_open_distribution(title)
  pb_open_actions
end

When("{string} opens Download Payout File for {string}") do |_first, title|
  pb_open_preview(title)
end

# The Actions menu is already open
When("{string} clicks Download Payout File in the Actions menu") do |_first|
  find("#download_payout_file_btn").click
  expect(page).to have_css("#payoutDownloadModal.show")
end

When("{string} sets the effective date to {string}") do |_first, date|
  find("#payoutDownloadModal [data-locale-date-target='display']").set(pb_text(date))
  find("#payoutDownloadModal .modal-title").click
end

When("{string} clicks Download File") do |_first|
  pb_click_download
end

When("{string} clicks Download File and is refused") do |_first|
  find("#payout_download_submit").click
end

When("{string} opens the Payout Files tab") do |_first|
  find("#payout_files_tab_link").click
  expect(page).to have_css("#payout_batches_card")
end

When("{string} views batch {int}") do |_first, number|
  find("#view_payout_batch_#{number}").click
  expect(page).to have_css("#payout_batch_card")
end

When("{string} clicks Download again") do |_first|
  page.driver.with_playwright_page do |pw|
    download = pw.expect_download { pw.locator("#download_payout_batch_again").click }
    @pb_download = { name: download.suggested_filename, bytes: File.binread(download.path) }
  end
end

When("{string} unticks Completed on payment {string}") do |_first, key|
  payment = pb_payment(key)
  visit edit_capital_distribution_payment_path(payment)
  find("#capital_distribution_payment_completed", visible: :all).set(false)
  find("input[type=submit]").click
  expect(page).to have_no_css("#capital_distribution_payment_completed")
end

When("{string} marks every payment of {string} completed") do |_first, title|
  pb_open_distribution(title)
  pb_open_actions
  find("#capital_distribution_payments_completed_btn").click
  find("#confirm_proceed").click
  expect(page).to have_text("marked as completed", wait: 30)
end

Then("the preview lists as ready:") do |table|
  expect(page).to have_css("#payout_ready_rows")
  expect(pb_rows("#payout_ready_rows")).to eq(table.raw)
end

Then("the preview lists as left out:") do |table|
  expect(page).to have_css("#payout_left_out_rows")
  rows = pb_rows("#payout_left_out_rows").map { |row| row.first(3) }
  expect(rows).to eq(table.raw)
end

# E102 — the "What to do" cell (4th) of one investor's left-out row
Then("the left-out row of {string} says what to do {string}") do |name, text|
  row = find("#payout_left_out_rows tbody tr", text: name, match: :first)
  expect(row.all("td")[3].text.strip).to eq(text)
end

Then("the payout preview says {string}") do |text|
  expect(page).to have_css("#payoutDownloadModal", text: pb_text(text))
end

Then("the preview's effective date is {string}") do |date|
  expect(find("#payoutDownloadModal [data-locale-date-target='display']").value).to eq(pb_text(date))
end

Then("the Download File button is disabled saying {string}") do |text|
  expect(page).to have_css("#payout_download_submit[disabled]", text:)
end

Then("the Download File button says {string}") do |text|
  expect(page).to have_css("#payout_download_submit:not([disabled])", text:)
end

Then("the page shows the alert {string}") do |text|
  expect(page).to have_text(pb_text(text))
end

Then("the downloaded file is named {string}") do |name|
  expect(@pb_download[:name]).to eq(name)
end

Then("the Payout Files tab lists:") do |table|
  expect(page).to have_css("#payout_batches_table")
  expect(pb_rows("#payout_batches_table").map { |row| row.first(table.raw.first.size) }).to eq(table.raw.map { |row| row.map { |cell| pb_text(cell) } })
end

Then("the Payout Files tab says {string}") do |text|
  expect(page).to have_css("#payout_batches_card", text: pb_text(text))
end

Then("the batch view lists:") do |table|
  expect(pb_rows("#payout_batch_items")).to eq(table.raw.map { |row| row.map { |cell| pb_text(cell) } })
end

Then("the batch view says {string}") do |text|
  expect(page).to have_css("#payout_batch_card", text: pb_text(text))
end

Then("the distribution has no Payout Files tab") do
  expect(page).to have_css("#payments-tab")
  expect(page).to have_no_css("#payout_files_tab_link")
end

Then("the Actions menu offers {string}") do |text|
  expect(page).to have_css(".dropdown-menu.show #download_payout_file_btn", text:)
end

Then("the Actions menu greys {string} with the tooltip {string}") do |text, tooltip|
  wrapper = page.find(pf_tooltip_css("#download_payout_file_disabled", tooltip))
  expect(wrapper).to have_css("button[disabled]", text:)
end

Then("the Actions menu has no Download Payout File item") do
  expect(page).to have_css(".dropdown-menu.show")
  expect(page).to have_no_css("#download_payout_file_btn, #download_payout_file_disabled, #setup_payout_format_link")
end

Then("the Actions menu links {string} to the payout file format of {string}") do |text, fund_name|
  link = find(".dropdown-menu.show #setup_payout_format_link", text:)
  expect(link[:href]).to end_with(edit_fund_payout_file_format_path(pf_fund(fund_name)))
end

# ── crafted requests ─────────────────────────────────────────────────────────

When("{string} downloads the payout file of {string} directly") do |first, title|
  pb_direct_download(first, title)
end

When("{string} downloads the payout file of {string} directly twice") do |first, title|
  preview_at = 1.minute.ago
  pb_direct_download(first, title, preview_at:)
  @pb_first_response = @pf_direct.response.content_type
  @pf_direct.post(capital_distribution_payout_batches_path(pb_distribution(title)),
                  params: { effective_date: (Date.current + 1).iso8601, preview_at: preview_at.to_i })
end

When("{string} opens Download Payout File for {string} directly") do |first, title|
  @pf_direct = pf_direct_session(first)
  @pf_direct.get(new_capital_distribution_payout_batch_path(pb_distribution(title)))
end

When("{string} requests the {word} of {string} directly") do |first, what, title|
  @pf_direct = pb_session(first)
  distribution = pb_distribution(title)
  case what
  when "preview" then @pf_direct.get(new_capital_distribution_payout_batch_path(distribution))
  when "download" then @pf_direct.post(capital_distribution_payout_batches_path(distribution), params: { effective_date: (Date.current + 1).iso8601 })
  when "tab" then @pf_direct.get(capital_distribution_payout_batches_path(distribution))
  when "batch-file" then @pf_direct.get(download_payout_batch_path(pb_batch(1, title)))
  when "batch" then @pf_direct.get(payout_batch_path(pb_batch(1, title)))
  else raise "unknown request #{what}"
  end
end

Then("the payout request is refused or not found") do
  response = @pf_direct.response
  refused = response.redirect? || response.not_found?
  expect(refused).to be(true), "expected a refusal, got #{response.status}"
  expect(response.content_type.to_s).not_to include("text/plain")
end

Then("the payout file response is a file named {string}") do |name|
  expect(@pf_direct.response.headers["Content-Disposition"]).to include(name)
end

# ── stored state ─────────────────────────────────────────────────────────────

Then("{string} has {int} payout batch(es)") do |title, count|
  expect(PayoutBatch.where(capital_distribution_id: pb_distribution(title).id).count).to eq(count)
end

Then("batch {int} of {string} holds {int} payments for {string} by {string}") do |number, title, count, total, first|
  batch = pb_batch(number, title)
  expect([batch.payments_count, batch.payout_batch_items.count, batch.total.format, batch.created_by_id]).to eq([count, count, total, pf_user(first).id])
end

Then("batch {int} of {string} has the effective date {string}") do |number, title, date|
  expect(pb_batch(number, title).effective_date).to eq(Date.iso8601(date))
end

Then("the downloaded file is the stored file of batch {int}") do |number|
  expect(@pb_download[:bytes]).to eq(pb_batch(number).file.read)
end

Then("{string} has {int} {string} security event(s) for {string}") do |first, count, kind, name|
  events = SecurityEvent.where(kind:, user_id: pf_user(first).id).select { |event| event.details.to_h["name"] == name }
  expect(events.size).to eq(count)
  expect(events.map { |event| event.details.to_h["what"] }.uniq).to eq(["payout_batches#download"]) if count.positive?
end

Then("developers were told about the failed payout file") do
  expect(ExceptionNotifier).to have_received(:notify_exception).at_least(:once)
end

When("the payout alert job runs again for batch {int} of {string}") do |number, title|
  PayoutNotifyJob.perform_now("batch", pb_batch(number, title).id)
end

# ── the file (F3) ────────────────────────────────────────────────────────────

Then("the downloaded file matches {string}") do |fixture|
  expected = Rails.root.join("test/fixtures/payout_files", fixture).read.lines(chomp: true)
  actual = @pb_download[:bytes].lines(chomp: true)
  expected.zip(actual).each_with_index do |(want, got), index|
    expect(got).to eq(want), "line #{index + 1} differs:\n  want #{want.inspect}\n  got  #{got.inspect}"
  end
  expect(actual.size).to eq(expected.size)
end

Then("every line of the file is 94 characters and there are {int} lines") do |count|
  lines = @pb_download[:bytes].lines(chomp: true)
  expect(lines.map(&:size).uniq).to eq([94])
  expect(lines.size).to eq(count)
end

Then("the file's entry for {string} has the {word} {string}") do |folio_or_name, field, value|
  entries = @pb_download[:bytes].lines(chomp: true).select { |line| line.start_with?("6") }
  entry = entries.find { |line| line[39, 15].strip == folio_or_name || line[54, 22].strip == folio_or_name } ||
          raise("no entry for #{folio_or_name}: #{entries}")
  positions = { "amount" => [29, 10], "account" => [12, 17], "id" => [39, 15], "name" => [54, 22], "routing" => [3, 9], "code" => [1, 2] }
  start, width = positions.fetch(field)
  expect(entry[start, width]).to eq(value)
end

Then("the file has {int} ACH batch(es) with the SEC codes {string}") do |count, codes|
  headers = @pb_download[:bytes].lines(chomp: true).select { |line| line.start_with?("5") }
  expect(headers.size).to eq(count)
  expect(headers.map { |line| line[50, 3] }.join(", ")).to eq(codes)
end

Then("the file's {word} control has the entry hash {string}") do |which, hash|
  lines = @pb_download[:bytes].lines(chomp: true)
  line = which == "file" ? lines.find { |l| l.start_with?("9") && !l.match?(/\A9+\z/) } : lines.find { |l| l.start_with?("8") }
  expect(which == "file" ? line[21, 10] : line[10, 10]).to eq(hash)
end

# E49–E51 — the writer on its own, with the shared format of the fund and n identical individual rows
When("the NACHA writer writes {int} individual entries with the routing number {string}") do |count, routing|
  step %(the NACHA writer writes #{count} individual entries of "100.00" with the routing number "#{routing}")
end

When("the NACHA writer writes {int} individual entries of {string} with the routing number {string}") do |count, amount, routing|
  rows = Array.new(count) do |index|
    PayoutEligibility::ReadyRow.new(payment_id: index + 1, kyc_id: index + 1, investor_name: "Investor #{index + 1}", investing_entity: "Investor #{index + 1}",
                                    folio_id: "F-#{index + 1}", routing:, account: "12884421", account_type_label: "Current Account",
                                    account_type_code: :checking, sec_code: "PPD", amount_cents: (BigDecimal(amount) * 100).to_i)
  end
  out = NachaFileWriter.new.write(rows:, format: pf_format("Alpha Growth Fund I"), effective_date: Date.new(2026, 12, 11), batch_number: 1,
                                  distribution: pb_distribution("Q3 2026 Income"), now: Time.current)
  @pb_download = { name: out[:file_name], bytes: out[:bytes] }
end

# ── F6 ───────────────────────────────────────────────────────────────────────

# X30 — an LP contact (portal user) of the payment's investor
Given("{string} is an investor contact of payment {string}") do |first, key|
  investor = pb_commitment(key).investor
  email = "#{first.downcase}.contact@lp.pf.test"
  access = FactoryBot.create(:investor_access, entity: investor.entity, investor:, email:, first_name: first, last_name: "Park", approved: true)
  access.user.password = "password"
  access.user.save!(validate: false)
  (@pb_contacts ||= {})[first] = email
end

# E77 — support's own session, switched to Meera with Login As
When("a support user signed in as {string} downloads the payout file of {string}") do |first, title|
  target = pf_user(first)
  @pb_support = FactoryBot.create(:user, entity: FactoryBot.create(:entity, entity_type: "Investment Fund"))
  @pb_support.add_role :support
  FactoryBot.create(:support_client_mapping, user: @pb_support, entity: target.entity, enabled: true, enable_user_login: true)
  session = ActionDispatch::Integration::Session.new(Rails.application)
  integration_sign_in(session, @pb_support)
  session.post "/users/#{target.id}/login_as"
  expect(session.session[:support_user_id]).to be_present, "impersonation did not start"
  session.post(capital_distribution_payout_batches_path(pb_distribution(title)), params: { effective_date: (Date.current + 1).iso8601 })
  expect(session.response.headers["Content-Disposition"].to_s).to include("attachment")
end

Then("the security event for {string} names the support user") do |name|
  event = SecurityEvent.where(kind: "data.exported").find { |e| e.details.to_h["name"] == name } || raise("no event for #{name}")
  expect([event.user_id, event.impersonator_id]).to eq([pf_user("Meera").id, @pb_support.id])
end

Then("the file's balancing debits are {string}") do |amounts|
  debits = @pb_download[:bytes].lines(chomp: true).select { |line| line.start_with?("627") }
  expect(debits.map { |line| line[29, 10].to_i.to_s }.join(", ")).to eq(amounts)
end

Then("the file's batch control has the debit and credit {string}") do |amount|
  control = @pb_download[:bytes].lines(chomp: true).find { |line| line.start_with?("8") }
  expect([control[20, 12], control[32, 12]]).to eq([amount, amount])
end

When("{string} clicks Download Payout File in the Actions menu and is refused") do |_first|
  find("#download_payout_file_btn").click
end

Then("the refusal popup says {string}") do |text|
  expect(page).to have_css("#payoutRefusalModal.show #payout_refusal_reason", text:)
end
