# frozen_string_literal: true

# Steps for the Support Assistant's capital distribution answers:
#   features/ai/support_assistant/capital_distribution_diagnosis.feature         (DD — where a distribution is, what it waits for)
#   features/ai/support_assistant/capital_distribution_investor_answers.feature  (DI — an investor's amount, or why none)
#   features/ai/support_assistant/capital_distribution_units.feature             (DU — units redeemed, or why none)
# Worked examples: docs/modules/ai/support_assistant_plans/distributions.md § 7
#
# Reused: the window and the scripted model (support_assistant_steps.rb), the folios table and the exchange-rate steps of
# the capital call answers (capital_call_answer_steps.rb, cca_*), and the distribution journey steps
# (capital_distribution_journey_steps.rb), which read @capital_distribution. Distributions and payments are made through
# the domain's own services (CapitalDistributionCreate runs its job inline; CapitalDistributionPaymentCreate / Update),
# so the stored working the lookups read is real. Amounts in these steps are whole rupees, compared as the lookups format them.

module CapitalDistributionAnswerSteps
  DIST_DATE = Date.new(2026, 12, 15)
  FEE_START = Date.new(2026, 12, 1)
  FEE_END = Date.new(2026, 12, 31)
  BASES = { "commitment" => "Commitment Percentage", "icp" => "Investable Capital Percentage", "upload" => "Upload" }.freeze

  # title → distribution
  def cda_dists = (@cda_dists ||= {})

  def cda_dist(title) = cda_dists.fetch(title) { raise "No distribution #{title.inspect} in #{cda_dists.keys}" }.reload

  # The live payment of a folio in a distribution (a deleted one is not found)
  def cda_payment(title, folio) = cda_dist(title).capital_distribution_payments.find_by!(folio_id: folio)

  def cda_cents(rupees) = rupees.to_s.delete(",").to_d * 100

  def cda_money(rupees, currency = "INR") = Money.new(cda_cents(rupees), currency).format

  # Queues a lookup whose ids are known only when the scenario runs (ScriptedLlm calls the lambda)
  def cda_lookup(tool, &args) = @scripted_llm.calls << [tool, args]

  # What the lookup returned in this turn
  def cda_result(tool)
    _, result = @scripted_llm.last_results.rfind { |name, _| name == tool }
    raise "#{tool} was not looked up" unless result

    JSON.parse(result.to_s)
  end

  def cda_diagnosis = cda_result("diagnose_capital_distribution")

  def cda_explanation = cda_result("explain_distribution_payment")

  def cda_missing_payment = cda_result("why_no_distribution_payment")

  def cda_units = cda_result("why_no_units_redeemed")

  # One ledger entry (a fee line reads these by name and date, an Investable Capital Percentage reads them by date)
  def cda_add_entry(row)
    commitment = cca_commitment(row["folio"])
    AccountEntry.create!(entity_id: @entity.id, fund_id: @fund.id, capital_commitment: commitment, investor_id: commitment.investor_id, folio_id: commitment.folio_id,
                         name: row["name"], entry_type: row["entry_type"].presence || "Tax", reporting_date: Date.parse(row["date"]), amount_cents: cda_cents(row["amount"]))
  end

  # "income=10000000;fvr=4000000;basis=icp;prices=Class A:100;fees=TDS:Tax|Reinvested in the fund:Reinvestment;imported;generate=off;notify=off"
  def cda_build_distribution(title, spec)
    # A bare flag ("imported") reads as true
    opts = spec.to_s.split(";").to_h do |kv|
      key, value = kv.split("=", 2).map(&:strip)
      [key, value || "true"]
    end
    dist = CapitalDistribution.new(fund: @fund, entity: @entity, title:, distribution_date: CapitalDistributionAnswerSteps::DIST_DATE, approved: false,
                                   income_cents: cda_cents(opts.fetch("income", "10000000")), cost_of_investment_cents: cda_cents(opts.fetch("fvr", "4000000")),
                                   reinvestment_cents: cda_cents(opts.fetch("reinvestment", "0")), distribution_on: BASES.fetch(opts.fetch("basis", "commitment")))
    dist.manual_generation = true if opts.key?("imported")
    dist.generate_payments = false if opts["generate"] == "off"
    dist.send_notification_on_complete = false if opts["notify"] == "off"
    dist.unit_prices = opts["prices"].split("|").to_h { |pair| pair.split(":") } if opts["prices"]
    # A fee line is a rule: sum the folio's ledger entries of that name in December and treat them as that type
    opts["fees"].to_s.split("|").each do |fee|
      name, type = fee.split(":")
      dist.distribution_fees.build(entity: @entity, fund: @fund, name:, fee_type: type, start_date: FEE_START, end_date: FEE_END)
    end
    dist
  end

  def cda_create_distribution(title, spec)
    dist = cda_build_distribution(title, spec)
    result = CapitalDistributionCreate.call(capital_distribution: dist)
    raise "Distribution #{title} not created: #{dist.errors.full_messages}" unless result.success?

    @capital_distribution = cda_dists[title] = dist.reload
  end

  # A payment as the job (or an upload) makes it: through CapitalDistributionPaymentCreate, so the fee lines are worked out
  def cda_make_payment(dist, folio, income: 0, fvr: 0, upload: nil)
    commitment = cca_commitment(folio)
    payment = CapitalDistributionPayment.new(fund_id: dist.fund_id, entity_id: dist.entity_id, capital_distribution_id: dist.id, capital_commitment_id: commitment.id,
                                             investor_id: commitment.investor_id, investor_name: commitment.investor_name, folio_id: commitment.folio_id,
                                             income_cents: cda_cents(income), cost_of_investment_cents: cda_cents(fvr), payment_date: dist.distribution_date,
                                             percentage: commitment.percentage.round(2), import_upload_id: upload&.id)
    result = CapitalDistributionPaymentCreate.call(capital_distribution_payment: payment)
    raise "Payment of #{folio} not created: #{payment.errors.full_messages}" unless result.success?

    payment
  end

  # An upload of the distribution's payments; its page partial (broadcast on save) reads the file, so it has one
  def cda_upload(dist, failed_row: nil, message: nil)
    rows = failed_row ? [{ "row" => failed_row, "message" => message }] : []
    ImportUpload.new(entity: @entity, owner: dist, user: @user, name: "Distribution payments", import_type: "CapitalDistributionPayment",
                     status: failed_row ? "Failed" : "Completed", total_rows_count: 3, processed_row_count: 3, failed_row_count: rows.size,
                     import_file: File.open(Dir["public/sample_uploads/*.xlsx"].min, "rb"), row_errors: rows).tap { |upload| upload.save!(validate: false) }
  end

  # Mark one payment completed, as the Payments tab does
  def cda_complete(dist, folio)
    payment = dist.capital_distribution_payments.find_by!(folio_id: folio)
    payment.completed = true
    result = CapitalDistributionPaymentUpdate.call(capital_distribution_payment: payment)
    raise "Payment of #{folio} not completed: #{payment.errors.full_messages}" unless result.success?
  end

  def cda_folios_in(list) = list.split(",").map(&:strip)

  # Runs a block as Meera, the person behind the change (the audit and the maker-checker watcher read her)
  def cda_as_meera(&)
    ApprovalMakerCache.reset
    Current.set(user: @user) { Audited.audit_class.as_user(@user, &) }
    ApprovalMakerCache.reset
  end

  # Runs a block counting the SQL it issues (schema and cached reads left out)
  def cda_count_queries
    count = 0
    subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
      count += 1 unless payload[:name] == "SCHEMA" || payload[:cached]
    end
    yield
    count
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
  end
end
World(CapitalDistributionAnswerSteps)

# env.rb leaves account_entries out of the truncation (fee lines and Investable Capital Percentages are ledger entries)
After("@capital_distribution_answers") do
  AccountEntry.where(fund_id: @fund.id).delete_all if @fund
end

# The maker-checker watcher keeps a per-request memo; the Cucumber thread is reused
Before("@capital_distribution_answers") do
  ApprovalMakerCache.reset
end

# ── Setup ───────────────────────────────────────────────────────────────────────

# Columns: folio | name | amount (rupees) | date | entry_type (optional, "Tax")
Given("the folios hold these ledger entries:") do |table|
  table.hashes.each { |row| cda_add_entry(row) }
end

Given("the distribution {string} of {string} was made") do |title, spec|
  cda_create_distribution(title, spec)
end

# E5 — nothing created yet (a distribution that is new may still be generating them)
Given("the payments of the distribution {string} are removed") do |title|
  cda_dist(title).capital_distribution_payments.find_each(&:really_destroy!)
end

# E6, E31 — the payment is not there and never was (the job failed for that folio)
Given("the payment of {string} in {string} was never made") do |folio, title|
  cda_payment(title, folio).really_destroy!
end

# E27 — the payment was deleted by Meera (kept, marked deleted)
Given("Meera deleted the payment of {string} in {string}") do |folio, title|
  payment = cda_payment(title, folio)
  cda_as_meera { payment.destroy }
end

# H1 — the investor's KYC is not verified, so no notice is made for it
Given("the KYC of folio {string} is not verified") do |folio|
  commitment = cca_commitment(folio)
  commitment.investor_kyc.update_columns(verified: false, completed_by_investor: false, submission_status: "draft_saved")
end

# E10 — the readiness warning "no bank account number"
Given("the KYC of folio {string} has no bank account number") do |folio|
  cca_commitment(folio).investor_kyc.update_columns(bank_account_number: nil)
end

Given("every payment of the distribution has its notice generated and approved") do
  @capital_distribution.reload.capital_distribution_payments.find_each { |payment| create_distribution_notice(payment, approved: true) }
end

Given("both review tasks of the distribution are marked reviewed") do
  @journey_record = @capital_distribution.reload
  ["Review custom notification", "Check preview"].each do |task|
    instance = journey_instance(@capital_distribution)
    result = WorkflowAcknowledge.call(instance:, step_position: journey_position(instance, task), user: @user)
    expect(result.success?).to be(true), "#{task}: #{result[:errors]} #{instance.step_results.inspect}"
  end
end

Given("the distribution was approved by Meera") do
  @capital_distribution.update_columns(approved: true, approved_by_user_id: @user.id)
end

Given("the payments of {string} in {string} are marked completed") do |folios, title|
  dist = cda_dist(title)
  cda_folios_in(folios).each { |folio| cda_complete(dist, folio) }
end

Given("the payments of {string} in {string} were emailed") do |folios, title|
  cda_dist(title).capital_distribution_payments.where(folio_id: cda_folios_in(folios)).update_all(notification_sent: true)
end

# H5, H10 — Redeem Units, by the engine the button runs
Given("Redeem Units was run on the distribution {string}") do |title|
  DefaultUnitAllocationEngine.new.allocate_distribution(cda_dist(title), "Redemption", @user.id)
end

# E8 — the journey up to Approve distribution is done: notices generated and approved, both reviews marked
Given("the distribution waits only for its approval") do
  step "every payment of the distribution has its notice generated and approved"
  step "the distribution's journey is evaluated"
  step "both review tasks of the distribution are marked reviewed"
end

# E7 — Meera raised the Income after the payments were made; nothing shared it out again
Given("Meera changed the income of the distribution {string} to {string} rupees") do |title, rupees|
  dist = cda_dist(title)
  cda_as_meera { dist.update!(income_cents: cda_cents(rupees)) }
end

# E9 — with maker-checker on, a figure edit on an approved distribution takes its approval back
Given("Meera changed the face value of the approved distribution {string} to {string} rupees") do |title, rupees|
  dist = cda_dist(title)
  dist.update_columns(approved: true, approved_by_user_id: @user.id)
  cda_as_meera { dist.reload.update!(cost_of_investment_cents: cda_cents(rupees)) }
end

# E23 — Meera changed one payment's income by hand
Given("Meera changed the income of the payment of {string} in {string} to {string} rupees") do |folio, title, rupees|
  payment = cda_payment(title, folio)
  payment.income_cents = cda_cents(rupees)
  cda_as_meera do
    result = CapitalDistributionPaymentUpdate.call(capital_distribution_payment: payment)
    raise "Payment not changed: #{payment.errors.full_messages}" unless result.success?
  end
end

# E14, E15 — the percentage the commitment stored when the distribution was made
Given("the stored percentage of folio {string} is {string}") do |folio, percentage|
  cca_commitment(folio).update_columns(percentage: percentage.to_d)
end

# E22, H8 — a commitment made after the distribution: the percentages of all commitments move, the payments do not
Given("{string} joined the fund after the distribution with folio {string}, committing {string} rupees") do |investor, folio, rupees|
  cca_add_folio("folio" => folio, "investor" => investor, "committed" => rupees, "close" => "First Close", "unit_type" => "Class A", "kyc" => "verified")
end

# E17, E29 — a payment as an upload leaves it, with the upload it came from
Given("{string} was uploaded for {string} rupees of income in {string}") do |folio, rupees, title|
  dist = cda_dist(title)
  upload = ImportUpload.where(owner: dist).first || cda_upload(dist)
  cda_make_payment(dist, folio, income: rupees, upload:)
end

# E18 — a payment from before the distribution kept its totals (the distribution's own are 0)
Given("{string} has an older payment of {string} rupees in {string}") do |folio, rupees, title|
  cda_make_payment(cda_dist(title), folio, income: rupees)
end

# E4 — the payment upload failed on a row; the rows that did import point at it
Given("the payment upload of {string} failed on row {int} with {string}") do |title, row, message|
  dist = cda_dist(title)
  upload = cda_upload(dist, failed_row: row, message:)
  cda_make_payment(dist, "GA-1", income: "100000", upload:)
end

# E25 — a unit transfer leaves a note and the original payment's id on the payment it split off
Given("the payment of {string} in {string} was split off the payment of {string}") do |folio, title, from_folio|
  payment = cda_payment(title, folio)
  original = cda_payment(title, from_folio)
  note = "Transfer from #{from_folio} to #{folio}, transfer_ratio: 0.5, original payment ID: #{original.id}"
  payment.update_column(:json_fields, (payment.json_fields || {}).merge("transfer_notes" => note, "orig_id" => original.id))
end

# E30 — nobody entered a rate: the job cannot convert into the folio's currency
Given("Golden Angels has no exchange rates left") do
  # Commitments and payments already made point at the rate they used
  CapitalCommitment.where(fund_id: @fund.id).update_all(exchange_rate_id: nil)
  CapitalDistributionPayment.where(entity_id: @entity.id).where.not(exchange_rate_id: nil).update_all(exchange_rate_id: nil)
  ExchangeRate.where(entity_id: @entity.id).delete_all
end

# E13, E32 — the distribution was made by an evergreen dealing date
Given("the distribution {string} was made by a dealing date") do |title|
  date = CapitalDistributionAnswerSteps::DIST_DATE
  DealingDate.create!(entity_id: @entity.id, fund: @fund, date:, cutoff_at: date - 5.days, payment_timing: "before", has_redemptions: true,
                      status: "confirmed", confirmed_at: Time.current, redemption_distribution: cda_dist(title))
end

# E38 — the dealing date's fill cancelled these units: no price list, the fill is the working
Given("{string} redeemed {int} {string} units in {string} through a dealing date fill at {string} rupees a unit") do |folio, quantity, unit_type, title, nav|
  dist = cda_dist(title)
  payment = cda_payment(title, folio)
  commitment = payment.capital_commitment
  date = CapitalDistributionAnswerSteps::DIST_DATE
  dealing = DealingDate.create!(entity_id: @entity.id, fund: @fund, date:, cutoff_at: date - 5.days, payment_timing: "before", has_redemptions: true,
                                status: "confirmed", confirmed_at: Time.current, redemption_distribution: dist)
  order = DealingOrder.create!(entity_id: @entity.id, fund: @fund, investor: commitment.investor, capital_commitment: commitment, dealing_date: dealing,
                               unit_type:, kind: "redemption", status: "dealt", units: quantity, received_at: date - 10.days)
  unit = FundUnit.create!(entity_id: @entity.id, fund: @fund, capital_commitment: commitment, investor_id: commitment.investor_id, owner: payment, unit_type:,
                          quantity: -quantity, price_cents: cda_cents(nav), issue_date: date, reason: "Dealing date redemption")
  DealingFill.create!(entity_id: @entity.id, fund: @fund, dealing_date: dealing, dealing_order: order, kind: "redemption", unit_type:, units: quantity,
                      amount_cents: cda_cents(nav) * quantity, nav_per_unit_cents: cda_cents(nav), capital_distribution_payment_id: payment.id, fund_unit: unit)
end

# X1, X2 — the other firm: a distribution and one payment, only their ids matter
Given("Blue Peak Capital has the fund {string} with the distribution {string} and a payment for folio {string}") do |fund_name, title, folio|
  entity = FactoryBot.create(:entity, name: "Blue Peak Capital", entity_type: "Investment Fund")
  @other_fund = FactoryBot.create(:fund, entity:, name: fund_name, currency: "INR")
  investor = FactoryBot.create(:investor, entity:, investor_entity: FactoryBot.create(:entity, name: "Blue Peak LP", entity_type: "Family Office"))
  commitment = FactoryBot.build(:capital_commitment, fund: @other_fund, entity:, investor:, folio_id: folio)
  commitment.save!(validate: false)
  @other_distribution = CapitalDistribution.new(fund: @other_fund, entity:, title:, distribution_date: CapitalDistributionAnswerSteps::DIST_DATE, income_cents: 1_000_000_00)
  @other_distribution.save!(validate: false)
  @other_payment = CapitalDistributionPayment.new(fund: @other_fund, entity:, capital_distribution: @other_distribution, capital_commitment: commitment, investor:,
                                                  investor_name: investor.investor_name, folio_id: folio, income_cents: 1_000_000_00, net_payable_cents: 1_000_000_00)
  @other_payment.save!(validate: false)
end

# ── The model's script ─────────────────────────────────────────────────────────

Given("the model will diagnose the distribution {string}") do |title|
  cda_lookup("diagnose_capital_distribution") { { "capital_distribution_id" => cda_dist(title).id } }
end

Given("the model will explain the payment of {string} in {string}") do |investor, title|
  cda_lookup("explain_distribution_payment") { { "capital_distribution_id" => cda_dist(title).id, "investor_name" => investor } }
end

Given("the model will ask why {string} has no payment in {string}") do |investor, title|
  cda_lookup("why_no_distribution_payment") { { "capital_distribution_id" => cda_dist(title).id, "investor_name" => investor } }
end

Given("the model will ask why {string} has no units redeemed in {string}") do |investor, title|
  cda_lookup("why_no_units_redeemed") { { "capital_distribution_id" => cda_dist(title).id, "investor_name" => investor } }
end

# H13 — the notices guide's own lookup, for one investor's payment in the distribution
Given("the model will ask why the distribution notice of {string} in {string} was not sent") do |folio, title|
  cda_lookup("explain_notice_status") do
    { "record_type" => "CapitalDistributionPayment", "record_id" => cda_payment(title, folio).id, "notice" => "distribution_notice" }
  end
end

# X1 — every distribution lookup, about the other firm's distribution
Given("the model will ask every distribution lookup about Blue Peak's distribution") do
  cda_lookup("diagnose_capital_distribution") { { "capital_distribution_id" => @other_distribution.id } }
  %w[explain_distribution_payment why_no_distribution_payment why_no_units_redeemed].each do |tool|
    cda_lookup(tool) { { "capital_distribution_id" => @other_distribution.id, "investor_name" => "Blue Peak LP" } }
  end
end

# X2 — the other firm's payment asked for by its id
Given("the model will explain and ask the units of Blue Peak's payment by its id") do
  cda_lookup("explain_distribution_payment") { { "capital_distribution_payment_id" => @other_payment.id } }
  cda_lookup("why_no_units_redeemed") { { "capital_distribution_payment_id" => @other_payment.id } }
end

# E12 — one check raises while the distribution is looked at: only that step is lost
Given("the check {string} will raise while the distribution is looked at") do |check|
  klass = WorkflowChecks::Registry.fetch("capital_distribution.#{check}").class
  allow_any_instance_of(klass).to receive(:call).and_raise(StandardError, "the check broke")
end

# ── Asked of the assistant ─────────────────────────────────────────────────────

# The state of the distribution, to show an ask changed nothing (X4)
Then("the distribution {string} is still not approved") do |title|
  expect(cda_dist(title).approved).to be(false)
end

Then("no payment of the distribution {string} is completed and no units are redeemed") do |title|
  dist = cda_dist(title)
  expect(dist.capital_distribution_payments.where(completed: true)).to be_none
  expect(FundUnit.where(owner_type: "CapitalDistributionPayment", owner_id: dist.capital_distribution_payments.select(:id))).to be_none
end

# ── Diagnosis (DD) ─────────────────────────────────────────────────────────────

Then("the distribution is {string}, waiting on {string}") do |overall, step|
  result = cda_diagnosis
  expect(result["overall"]).to eq(overall)
  expect(result.dig("current_step", "name")).to eq(step)
end

Then("the distribution is {string} with no step waiting") do |overall|
  result = cda_diagnosis
  expect(result["overall"]).to eq(overall)
  expect(result["current_step"]).to be_nil
end

Then("the distribution's journey is {string}") do |journey|
  expect(cda_diagnosis["journey"]).to eq(journey)
end

Then("the distribution's waiting step says {string}") do |message|
  expect(cda_diagnosis.dig("current_step", "message")).to include(message)
end

Then("the distribution's waiting step button is {string}") do |label|
  expect(cda_diagnosis.dig("current_step", "action", "label")).to eq(label)
end

Then("the distribution's waiting step button opens {string}") do |path|
  expect(cda_diagnosis.dig("current_step", "action", "view_link")).to include(path)
end

# Columns: step | state  (only the rows listed are checked)
Then("the distribution's steps are:") do |table|
  steps = cda_diagnosis["steps"].to_h { |step| [step["name"], step["state"]] }
  table.hashes.each { |row| expect(steps[row["step"]]).to eq(row["state"]), "#{row['step']}: #{steps.inspect}" }
end

Then("the distribution's steps are only {string}") do |names|
  expect(cda_diagnosis["steps"].pluck("name")).to eq(names.split(", "))
end

# A finding of that severity whose text includes the message and which names the investors listed ("" for none)
Then("the distribution has a {string} saying {string} naming {string}") do |severity, message, names|
  findings = cda_diagnosis["findings"].select { |finding| finding["severity"] == severity }
  finding = findings.find { |candidate| candidate["message"].to_s.include?(message) }
  expect(finding).to be_present, "no #{severity} with #{message.inspect} in #{findings.inspect}"
  named = Array(finding["investors"]).pluck("investor").join(", ")
  names.split(", ").each { |name| expect(named).to include(name) }
end

Then("the distribution's finding {string} names the folio {string} linking to {string}") do |message, folio, link|
  finding = cda_diagnosis["findings"].find { |candidate| candidate["message"].to_s.include?(message) }
  expect(finding).to be_present
  row = Array(finding["investors"]).find { |investor| investor["folio_id"] == folio }
  expect(row).to be_present, finding["investors"].inspect
  expect(row["view_link"]).to start_with(link)
end

Then("the distribution's finding {string} points to the guide {string}") do |message, guide|
  finding = cda_diagnosis["findings"].find { |candidate| candidate["message"].to_s.include?(message) }
  expect(finding).to be_present
  expect(finding["see_guide"]).to eq(guide)
end

Then("the distribution's finding {string} has the failed row {int} reading {string}") do |message, row, text|
  finding = cda_diagnosis["findings"].find { |candidate| candidate["message"].to_s.include?(message) }
  expect(finding).to be_present
  expect(finding["failed_rows"]).to include("row" => row, "message" => text)
end

Then("the distribution's finding {string} says to {string}") do |message, note|
  finding = cda_diagnosis["findings"].find { |candidate| candidate["message"].to_s.include?(message) }
  expect(finding).to be_present
  expect(finding["note"]).to include(note)
end

Then("the distribution's diagnosis has no finding saying {string}") do |message|
  expect(cda_diagnosis["findings"].to_json).not_to include(message)
end

Then("the diagnosis does not say {string}") do |text|
  expect(cda_diagnosis.to_json).not_to include(text)
end

Then("the diagnosis says {string}") do |text|
  expect(cda_diagnosis.to_json).to include(text)
end

Then("the distribution shows {string} rupees marked paid of {string} rupees net payable") do |paid, net|
  summary = cda_diagnosis["distribution"]
  expect(summary).to include("marked_paid" => cda_money(paid), "net_payable" => cda_money(net))
end

Then("the distribution's finding about the dealing date links to {string}") do |path|
  finding = cda_diagnosis["findings"].first
  expect(finding["message"]).to include("dealing date")
  expect(finding["view_link"]).to start_with(path)
end

# ── An investor's amount (DI) ──────────────────────────────────────────────────

# Columns: label (part of it) | amount (rupees; "-" before it for a cut). The lines listed appear in this order.
Then("the payment is worked out as:") do |table|
  lines = cda_explanation["lines"]
  position = -1
  table.hashes.each do |row|
    found = lines.each_index.find { |i| i > position && lines[i]["label"].include?(row["label"]) }
    expect(found).to be_present, "no line #{row['label'].inspect} after line #{position} in #{lines.inspect}"
    expected = row["amount"].start_with?("-") ? "-#{cda_money(row['amount'].delete('-'))}" : cda_money(row["amount"])
    expect(lines[found]["amount"]).to eq(expected)
    position = found
  end
end

Then("the payment has no line {string}") do |label|
  expect(cda_explanation["lines"].pluck("label").join("\n")).not_to include(label)
end

Then("the payment has no lines at all") do
  expect(cda_explanation["lines"]).to be_empty
end

Then("the payment was explained as {string}") do |mode|
  expect(cda_explanation["mode"]).to eq(mode)
end

Then("the net payable is {string} rupees and the gross payable {string} rupees") do |net, gross|
  expect(cda_explanation).to include("net_payable" => cda_money(net), "gross_payable" => cda_money(gross))
end

Then("the net payable is {string} rupees") do |net|
  expect(cda_explanation["net_payable"]).to eq(cda_money(net))
end

Then("the payment explanation says {string}") do |text|
  expect(cda_explanation.to_json).to include(text)
end

Then("the payment explanation does not say {string}") do |text|
  expect(cda_explanation.to_json).not_to include(text)
end

Then("the payment explanation gives the folio amount {string} dollars at the rate {string}") do |dollars, rate|
  expect(cda_explanation).to include("folio_currency" => "USD", "folio_amount" => cda_money(dollars, "USD"), "rate" => rate)
end

Then("the percentage moved from {string} to {string} since") do |from, to|
  expect(cda_explanation["changed_since"]).to include("percentage_then" => from, "percentage_now" => to)
end

Then("the payment was edited by {string} from {string} to {string} rupees") do |name, from, to|
  edited = cda_explanation["edited"]
  expect(edited).to be_present
  expect(edited["by"]).to eq(name)
  expect(edited["changes"]).to include(include("figure" => "Income", "from" => cda_money(from), "to" => cda_money(to)))
end

Then("the payment explanation offers the folios {string}") do |folios|
  expect(cda_explanation["candidates"].pluck("folio_id")).to eq(folios.split(", "))
end

Then("the payment explanation names no investor, the closest names being {string}") do |names|
  result = cda_explanation
  expect(result["not_found"]).to be_present
  names.split(", ").each { |name| expect(result["closest_names"]).to include(name) }
end

Then("the payment is marked completed on {string}") do |date|
  status = cda_explanation["status"]
  expect(status["completed"]).to be(true)
  expect(status["payment_date"]).to eq(I18n.l(Date.parse(date)))
end

# ── Why there is no payment (DI) ───────────────────────────────────────────────

Then("the reason there is no payment is {string}") do |reason|
  expect(cda_missing_payment["reason"]).to eq(reason)
end

Then("the reason for no payment says {string}") do |text|
  expect(cda_missing_payment.to_json).to include(text)
end

# ── Units (DU) ─────────────────────────────────────────────────────────────────

Then("the units redeemed are {string} {string} at {string} rupees on {string}") do |quantity, unit_type, price, date|
  unit = cda_units["units"].first
  expect(unit).to include("unit_type" => unit_type, "price" => cda_money(price), "issued_on" => I18n.l(Date.parse(date)))
  expect(unit["quantity"].to_d).to eq(quantity.to_d)
end

Then("the units worked out as {string}") do |text|
  expect(cda_units["worked_out_as"]).to include(text)
end

Then("no units are redeemed because {string}") do |reason|
  expect(cda_units["units"]).to be_nil
  expect(cda_units["reasons"]).to eq([reason])
end

Then("no units are redeemed and nothing stored stands in the way") do
  expect(cda_units["units"]).to be_nil
  expect(cda_units["reasons"].join).to include("Nothing in the stored figures blocks it")
end

Then("the units answer tells Meera to {string}") do |todo|
  expect(Array(cda_units["what_to_do"]).join("\n")).to include(todo)
end

Then("the units answer says the reasons are read from stored figures only") do
  expect(cda_units["reasons_note"]).to include("stored figures")
end

Then("the units answer says {string}") do |text|
  expect(cda_units.to_json).to include(text)
end

# ── The lookups of the other firm ──────────────────────────────────────────────

Then("every distribution lookup about Blue Peak reads {string}") do |text|
  %w[diagnose_capital_distribution explain_distribution_payment why_no_distribution_payment why_no_units_redeemed].each do |tool|
    expect(@scripted_llm.last_results.select { |name, _| name == tool }.map { |_, result| result.to_s }.join("\n")).to include(text)
  end
end
