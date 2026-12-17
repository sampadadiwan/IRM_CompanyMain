# frozen_string_literal: true

# Steps for the Support Assistant's fund performance answers:
#   features/ai/support_assistant/fund_performance_explain.feature  (fp_explain — why a ratio is what it is)
#   features/ai/support_assistant/fund_performance_compare.feature  (fp_compare — what moved it, investor vs fund, access)
#   features/ai/support_assistant/fund_performance_missing.feature  (fp_missing — why a ratio is missing or 0)
#   features/ai/support_assistant/fund_performance_inputs.feature   (fp_inputs — the records behind every figure)
# Worked examples: docs/modules/ai/support_assistant_plans/fund_performance.md § 7 (H/E/X rows, named in each scenario)
#
# The data is the plan's running example (§ 6), made through the domain's own services so the stored ratios are real:
# folios (CapitalCommitmentCreate, through the capital call steps' cca_add_folio), calls and their remittances
# (CapitalCallCreate, CapitalRemittanceCreate), payments and their verification (CapitalRemittancePaymentCreate,
# CapitalRemittanceVerify), a distribution and its payments (CapitalDistributionCreate, CapitalDistributionPaymentCreate /
# Update, through the distribution steps' cda_*), holdings (PortfolioInvestmentCreate) with their valuations, and then
# FundRatiosJob.perform_now. The IRR service (xirr_py, localhost:8000) must be up, as for features/funds/fund_ratio.feature.
#
# Reused: the window and the scripted model (support_assistant_steps.rb), the folios table, FX and result readers of the
# capital call answers (cca_*) and the distribution answers (cda_*). Amounts in these steps are whole rupees; they are
# compared as the lookups format them (the test locale groups in thousands: ₹2,000,000.00). Entry names are exact
# ("Cash In Hand", "Portfolio FMV", "Net Current Assets"): SQLite is case-sensitive, MySQL is not (plan R7).

module FundPerformanceAnswerSteps
  AS_OF = Date.new(2025, 12, 31)
  LATER = Date.new(2026, 3, 31)
  FIRST_CALL = Date.new(2024, 1, 15)
  SECOND_CALL = Date.new(2024, 7, 15)
  DISTRIBUTION_DATE = Date.new(2025, 6, 30)

  # folio → rupees paid in each call (Ravi pays his whole commitment in the second call: he came in at the second close)
  CALL_ONE = { "GA-2" => 4_000_000, "GA-3" => 6_000_000 }.freeze
  CALL_TWO = { "GA-1" => 2_000_000, "GA-2" => 4_000_000, "GA-3" => 4_000_000 }.freeze
  # folio → gross rupees of the one distribution (₹50,00,000 in all)
  DISTRIBUTION = { "GA-1" => 500_000, "GA-2" => 2_000_000, "GA-3" => 2_500_000 }.freeze

  # The ledger names the calculators read, exactly
  FOLIO_VALUE_NAMES = ["Portfolio FMV", "Cash In Hand", "Net Current Assets"].freeze

  # holding → [company, instrument, currency, quantity, cost in the instrument's currency, bought on, per share on the date, valued on]
  HOLDINGS = {
    "Acme Robotics" => ["Acme Robotics", "Series A CCPS", "INR", 4_000, 6_000_000, Date.new(2024, 2, 1), 2_000, Date.new(2025, 9, 30)],
    "Nilgiri Foods" => ["Nilgiri Foods", "Series B", "USD", 100, 87_500, Date.new(2024, 2, 1), 1_250, AS_OF],
    "Kaveri Labs" => ["Kaveri Labs", "Equity", "INR", 400, 3_000_000, Date.new(2024, 2, 1), 10_000, AS_OF]
  }.freeze

  # --- the world ---------------------------------------------------------------------------------------------------

  def fpa_options = (@fpa_options ||= {})

  def fpa_cents(rupees) = rupees.to_s.delete(",").to_d * 100

  def fpa_money(rupees, currency = "INR") = Money.new(fpa_cents(rupees), currency).format

  # "distribution=off;holdings=off;tracking=USD" → { "distribution" => "off", ... }
  def fpa_spec(spec)
    spec.to_s.split(";").to_h do |pair|
      key, value = pair.split("=", 2).map(&:strip)
      [key, value || "true"]
    end
  end

  # One call made as the Upload basis makes it (the remittances come from the rows), dated and approved
  def fpa_call(name, date)
    call = cca_build_call(name, "basis=upload")
    call.call_date = date
    call.due_date = date + 15
    result = CapitalCallCreate.call(capital_call: call)
    raise "Call #{name} not created: #{call.errors.full_messages}" unless result.success?

    # A remittance can only be verified once its call is approved
    call.update_columns(approved: true)
    cca_calls[name] = call.reload
  end

  # One folio's remittance in a call, paid on the call's date and (unless left unverified) verified, as Verify does it.
  # `rupees` is the amount in the fund's currency; `folio_amount` the same in the folio's own currency (a dollar folio).
  def fpa_remit(call, folio, rupees, verify: true, folio_amount: nil, paid_on: call.call_date)
    commitment = cca_commitment(folio)
    cents = fpa_cents(rupees)
    folio_cents = folio_amount ? fpa_cents(folio_amount) : cents
    remittance = CapitalRemittance.new(capital_call: call, fund: @fund, entity: @entity, investor: commitment.investor, capital_commitment: commitment,
                                       folio_id: commitment.folio_id, created_by: "Upload", call_basis: "Upload", status: "Pending",
                                       call_amount_cents: cents, folio_call_amount_cents: folio_cents)
    expect(CapitalRemittanceCreate.call(capital_remittance: remittance).success?).to be(true), remittance.errors.full_messages.inspect
    payment = CapitalRemittancePayment.new(capital_remittance: remittance, fund: @fund, entity: @entity, folio_amount_cents: folio_cents, payment_date: paid_on)
    expect(CapitalRemittancePaymentCreate.call(capital_remittance_payment: payment).success?).to be(true), payment.errors.full_messages.inspect
    if verify
      verified = CapitalRemittanceVerify.call(capital_remittance: remittance.reload, current_user: @user)
      expect(verified.success?).to be(true), verified[:errors].inspect
    end
    remittance.reload
  end

  # The distribution of 30/06/2025: ₹50,00,000 gross, completed. ₹50,000 of Ravi's was withheld (tax), so his net is less.
  def fpa_distribution(completed: true)
    dist = cda_build_distribution("Distribution 1", "generate=off;notify=off;income=5000000;fvr=0")
    dist.distribution_date = DISTRIBUTION_DATE
    result = CapitalDistributionCreate.call(capital_distribution: dist)
    raise "Distribution not created: #{dist.errors.full_messages}" unless result.success?

    cda_dists["Distribution 1"] = @capital_distribution = dist.reload
    DISTRIBUTION.each do |folio, rupees|
      payment = cda_make_payment(dist, folio, income: rupees)
      cda_complete(dist, folio) if completed
      next unless folio == "GA-1"

      # The withholding: the investor's net payable is ₹50,000 under his gross; the fund's DPI and every IRR count gross
      payment.reload.update_columns(net_payable_cents: payment.gross_payable_cents - 5_000_000)
    end
  end

  # A holding bought at cost, valued by a manual valuation: FMV = quantity × per-share value
  def fpa_holding(key, row = HOLDINGS.fetch(key), valued: true)
    company_name, instrument_name, currency, quantity, cost, bought_on, per_share, valued_on = row
    company_entity = FactoryBot.create(:entity, name: company_name, entity_type: "Company")
    company = FactoryBot.create(:investor, entity: @entity, investor_entity: company_entity, investor_name: company_name,
                                           primary_email: company_entity.primary_email, category: "Portfolio Company")
    instrument = FactoryBot.create(:investment_instrument, entity: @entity, portfolio_company: company, name: instrument_name, currency:)
    investment = FactoryBot.build(:portfolio_investment, entity: @entity, fund: @fund, portfolio_company: company, investment_instrument: instrument,
                                                         investment_date: bought_on, quantity:, ex_expenses_base_amount_cents: fpa_cents(cost))
    result = PortfolioInvestmentCreate.call(portfolio_investment: investment)
    raise "Holding #{key} not created: #{investment.errors.full_messages}" unless result.success?

    fpa_holdings[key] = { company:, instrument: }
    fpa_value(key, valued_on, per_share) if valued
  end

  def fpa_holdings = (@fpa_holdings ||= {})

  # A manual valuation (per share, in the instrument's own currency)
  def fpa_value(key, on, per_share)
    held = fpa_holdings.fetch(key)
    FactoryBot.create(:valuation, entity: @entity, owner: held[:company], investment_instrument: held[:instrument], valuation_date: on,
                                  per_share_value_cents: fpa_cents(per_share), valuation_cents: fpa_cents(per_share) * 1_000, source: "manual")
  end

  # A ledger entry the calculators read: the fund's (no folio) or one folio's, by exact name
  def fpa_entry(name, rupees, on, folio: nil)
    commitment = folio && cca_commitment(folio)
    AccountEntry.create!(entity_id: @entity.id, fund_id: @fund.id, capital_commitment: commitment, investor_id: commitment&.investor_id, folio_id: commitment&.folio_id,
                         name:, entry_type: "Reporting", reporting_date: on, amount_cents: fpa_cents(rupees), folio_amount_cents: fpa_cents(rupees), cumulative: false)
  end

  # Runs the engine's own ratio job, as Compute Ratios does
  def fpa_compute(date, folios: false, cash_flows: false)
    FundRatiosJob.perform_now(@fund.id, nil, date.to_date, @user.id, folios, return_cash_flows: cash_flows)
  end

  # The plan's running example (§ 6) with the variations a scenario asks for in its spec
  def fpa_build_history(spec)
    opts = fpa_spec(spec)
    fpa_options.merge!(opts)
    @fund.update_columns(unit_types: "Class A, Class B", currency: "INR")
    @fund.update_columns(tracking_currency: opts["tracking"]) if opts["tracking"]
    fpa_rates(opts)
    fpa_folios(opts)
    fpa_calls(opts)
    fpa_distribution(completed: opts["distribution"] != "pending") unless opts["distribution"] == "off"
    HOLDINGS.each_key { |key| fpa_holding(key) } unless opts["holdings"] == "off"
    fpa_entry("Cash In Hand", 2_000_000, AS_OF) unless opts["cash"] == "off"
    fpa_folio_entries(opts) unless opts["folio_entries"] == "off"
    # The tracking amounts the job writes on the payments and distributions already made (E35)
    TrackingCurrencyJob.perform_now(fund_id: @fund.id, user_id: @user.id) if opts["tracking"]
  end

  def fpa_rates(opts)
    # The dollar holding is bought and valued in dollars: 1 USD = ₹80
    # E30 — the fund accepts derived rates, and only the rupee-to-dollar rate exists: the dollar rate is worked out the other way round
    if opts["rate"] == "reverse"
      @fund.features.set(:accept_derived_rates)
      @fund.save!(validate: false)
    else
      ExchangeRate.create!(entity_id: @entity.id, from: "USD", to: "INR", rate: 80, as_of: Date.new(2024, 1, 1))
    end
    ExchangeRate.create!(entity_id: @entity.id, from: "INR", to: "USD", rate: "0.0125".to_d, as_of: Date.new(2024, 1, 1)) if opts["tracking"] || opts["rate"] == "reverse"
  end

  def fpa_folios(opts)
    rows = [{ "folio" => "GA-1", "investor" => "Ravi Shah", "committed" => "2000000", "close" => "Second Close", "unit_type" => "Class A", "kyc" => "verified" },
            { "folio" => "GA-2", "investor" => "Priya Nair", "committed" => "8000000", "close" => "First Close", "unit_type" => "Class A", "kyc" => "verified" },
            { "folio" => "GA-3", "investor" => "Ankit Das", "committed" => "15000000", "close" => "First Close", "unit_type" => "Class A", "kyc" => "verified" }]
    rows << { "folio" => "GA-4", "investor" => "Bina Shah", "committed" => "1000000", "close" => "First Close", "unit_type" => "Class A", "kyc" => "verified" } if opts["second_shah"]
    rows << { "folio" => "GA-5", "investor" => "Kiran Rao", "committed" => "25000", "close" => "First Close", "unit_type" => "Class A", "currency" => "USD", "kyc" => "verified" } if opts["usd_folio"]
    rows.each do |row|
      commitment = cca_add_folio(row)
      commitment.update_columns(commitment_date: Date.new(2024, 1, 1))
    end
  end

  def fpa_calls(opts)
    first = fpa_call("Call 1", FIRST_CALL)
    CALL_ONE.each { |folio, rupees| fpa_remit(first, folio, rupees) }
    second = fpa_call("Call 2", SECOND_CALL)
    CALL_TWO.each { |folio, rupees| fpa_remit(second, folio, rupees) }
    # E8 — a dollar folio pays $10,000 (₹8,00,000 at ₹80) in the second call
    fpa_remit(second, "GA-5", 800_000, folio_amount: 10_000) if opts["usd_folio"]
  end

  # Ravi's own value entries from the 31/12/2025 allocation run: Portfolio FMV ₹22,00,000, Cash In Hand ₹2,00,000
  def fpa_folio_entries(opts)
    on = opts["folio_entries_on"] ? Date.parse(opts["folio_entries_on"]) : AS_OF
    fmv_name = opts["fmv_name"] || "Portfolio FMV"
    fpa_entry(fmv_name, 2_200_000, on, folio: "GA-1")
    fpa_entry("Cash In Hand", 200_000, on, folio: "GA-1")
  end

  # --- the model's script ----------------------------------------------------------------------------------------------

  # A lookup on Golden Angels Fund I (or the fund an entity has) with these arguments; ids are looked up when it runs
  def fpa_call_tool(tool, args, fund: nil)
    @scripted_llm.calls << [tool, -> { { "fund_id" => (fund || @fund).id }.merge(args) }]
  end

  # The lookup's result in this turn: the last one, or "list_ratio_inputs#2" for the second time it was looked up
  def fpa_result(tool)
    name, nth = tool.split("#")
    results = @scripted_llm.last_results.select { |called, _| called == name }
    _, result = nth ? results[nth.to_i - 1] : results.last
    raise "#{tool} was not looked up" unless result

    JSON.parse(result.to_s)
  end

  # "cash_flows.lines.0.total" → the value in the lookup's result ("0" indexes an array)
  def fpa_dig(tool, path)
    path.to_s.split(".").reduce(fpa_result(tool)) do |node, key|
      case node
      when Array then node[key.to_i]
      when Hash then node[key]
      end
    end
  end

  # Every reference to list_ratio_inputs a result gives for its figures, as the arguments to pass on as they are
  def fpa_references(node, found = [])
    case node
    when Hash
      if node["lookup"] == "list_ratio_inputs" && node["input"]
        found << node.except("lookup")
      else
        node.each_value { |child| fpa_references(child, found) }
      end
    when Array then node.each { |child| fpa_references(child, found) }
    end
    found.uniq
  end

  # The ratio rows and exchange rates a lookup must leave as they were (plan § 8 row 4)
  def fpa_counts = { ratios: FundRatio.unscoped.count, rates: ExchangeRate.count, ratio_values: FundRatio.unscoped.order(:id).pluck(:id, :value, :display_value) }
end
World(FundPerformanceAnswerSteps)

# env.rb leaves account_entries out of the truncation (the fund's and the folios' value entries are ledger entries)
After("@fund_performance_answers") do
  AccountEntry.where(fund_id: @fund.id).delete_all if @fund
end

# ── Setup ───────────────────────────────────────────────────────────────────────

# spec: distribution=off|pending; holdings=off; cash=off; folio_entries=off; folio_entries_on=2025-09-30; fmv_name=FMV;
#       tracking=USD; rate=reverse; second_shah; usd_folio
Given("Golden Angels Fund I has the fund performance history {string}") do |spec|
  fpa_build_history(spec)
end

Given("Golden Angels Fund I has the fund performance history") do
  fpa_build_history("")
end

Given("the fund performance ratios were computed for {string}") do |date|
  fpa_compute(date)
end

Given("the fund performance ratios were computed for {string} for the fund and every folio") do |date|
  fpa_compute(date, folios: true)
end

# H9 — Return Cash Flows ticked: the job stores the CSV Document
Given("the fund performance ratios were computed for {string} with the cash flows file") do |date|
  fpa_compute(date, cash_flows: true)
end

# H11 — the next quarter: Acme Robotics' new valuation is the only thing that moves
Given("Acme Robotics is revalued to {string} rupees a share on {string}") do |per_share, date|
  fpa_value("Acme Robotics", Date.parse(date), per_share)
end

# E4 — a holding that has lost its prices: the next run stops at it
Given("the valuations of Acme Robotics are removed") do
  # Moved past the date asked about (a valuation is referenced by its holding, so it cannot be deleted)
  Valuation.where(investment_instrument_id: fpa_holdings.fetch("Acme Robotics")[:instrument].id).update_all(valuation_date: Date.new(2030, 1, 1))
end

# E5, E11, E28 — Priya paid in a call that is not verified. The payment counts in an IRR, not in the multiples' paid in.
Given("{string} paid {string} rupees on {string} in a call that is not verified") do |folio, rupees, date|
  on = Date.parse(date)
  call = fpa_call("Call 3", on)
  fpa_remit(call, folio, rupees.delete(",").to_d, verify: false, paid_on: on)
end

# H13, E7 — the same, verified: paid in grows
Given("{string} paid {string} rupees on {string} in a call that is verified") do |folio, rupees, date|
  on = Date.parse(date)
  call = fpa_call("Call 3", on)
  fpa_remit(call, folio, rupees.delete(",").to_d, verify: true, paid_on: on)
end

# E5, E7 — the ratios were computed first; the records changed after them (the test clock stands still, so the records are stamped later)
Given("everything added since the ratios were computed was entered a day later") do
  stamp = 1.day.from_now
  CapitalRemittancePayment.where(fund_id: @fund.id, payment_date: Date.new(2025, 12, 1)..).update_all(created_at: stamp, updated_at: stamp)
  CapitalRemittance.where(fund_id: @fund.id, remittance_date: Date.new(2025, 12, 1)..).update_all(created_at: stamp, updated_at: stamp)
end

# H13 — the call's money is invested at cost the same day
Given("{string} was bought for {string} rupees on {string}") do |key, rupees, date|
  on = Date.parse(date)
  fpa_holding(key, [key, "Equity", "INR", 500, rupees.delete(",").to_i, on, 10_000, on], valued: false)
end

# E2, E29 — a payment of the distribution that is not marked completed, in the fund's name for Priya
Given("the distribution payment of {string} is not marked completed") do |folio|
  payment = cda_dist("Distribution 1").capital_distribution_payments.find_by!(folio_id: folio)
  payment.update_columns(completed: false)
end

# E14, E15, H24 — "Net IRR": a ratio formula that reduces the cash flow by the Estimated Carry entry of the date
Given("Golden Angels Fund I has the ratio formula {string} reducing the cash flow by {string}") do |label, entry_name|
  fpa_entry(entry_name, 500_000, FundPerformanceAnswerSteps::AS_OF)
  @ratio_formula = RatioFormula.create!(entity: @entity, fund: @fund, level: "Fund", ratio: "XIRR", label:, action: "reduce_cashflow",
                                        account_entry_names: [entry_name], period: "as_on")
end

# E15 — a formula that takes the portfolio FMV out and puts its entries in
Given("Golden Angels Fund I has the ratio formula {string} standing in for the portfolio FMV with {string}") do |label, entry_name|
  fpa_entry(entry_name, 22_000_000, FundPerformanceAnswerSteps::AS_OF)
  @ratio_formula = RatioFormula.create!(entity: @entity, fund: @fund, level: "Fund", ratio: "XIRR", label:, action: "add_cashflow",
                                        account_entry_names: [entry_name], period: "as_on", skip_portfolio_fmv: true)
end

# E12, E34 — a ratio that came from an upload: it has no working in CapHive
Given("the fund has a TVPI of {string} for {string} that came from an upload") do |shown, date|
  upload = ImportUpload.new(entity: @entity, owner: @fund, user: @user, name: "Ratios", import_type: "FundRatio", status: "Completed",
                            total_rows_count: 1, processed_row_count: 1, failed_row_count: 0,
                            import_file: File.open(Dir["public/sample_uploads/*.xlsx"].min, "rb"))
  upload.save!(validate: false)
  @uploaded_ratio = FundRatio.create!(entity_id: @entity.id, fund: @fund, owner: @fund, name: "TVPI", value: shown.to_d, display_value: "#{shown}x",
                                      end_date: Date.parse(date), import_upload_id: upload.id)
end

# E13 — a row of a scenario run (a computation context): never rebuilt
Given("the fund has an IRR row of {string} for {string} that belongs to a scenario run") do |shown, date|
  @scenario_ratio = FundRatio.create!(entity_id: @entity.id, fund: @fund, owner: @fund, name: "XIRR", value: shown.to_d, display_value: "#{shown} %",
                                      end_date: Date.parse(date), scenario: "What if")
  @scenario_ratio.update_columns(computation_context_type: "PortfolioScenario", computation_context_id: 0)
end

# X8 — text a user could have typed into a ratio's notes
Given("the {string} ratio for {string} has the notes {string}") do |name, date, text|
  FundRatio.where(fund_id: @fund.id, name:, end_date: Date.parse(date), capital_commitment_id: nil).update_all(notes: text)
end

# E6 — Ravi's value entries were replaced by a later allocation run: the ones the ratio read are gone
Given("Ravi Shah's value entries are deleted") do
  AccountEntry.where(fund_id: @fund.id, capital_commitment_id: cca_commitment("GA-1").id).delete_all
end

# E22 — the fund names the value entry another way, and has a formula of that name
Given("Golden Angels Fund I has a fund formula named {string}") do |name|
  FundFormula.new(entity_id: @entity.id, fund: @fund, name:, rule_type: "GenerateAccountEntry", formula: "0", entry_type: "Reporting", sequence: 1, enabled: true,
                  rule_for: "accounting").save!(validate: false)
end

# E22 — the fund's allocation writes Ravi's value under another name
Given("Ravi Shah's value is recorded as {string} of {string} rupees") do |name, rupees|
  fpa_entry(name, rupees.delete(",").to_d, FundPerformanceAnswerSteps::AS_OF, folio: "GA-1")
end

# E23 — the folio rows were computed earlier than the fund's, for the same date
Given("the folio ratios were computed {int} days before the fund's") do |days|
  FundRatio.where(fund_id: @fund.id).where.not(capital_commitment_id: nil).update_all(created_at: days.days.ago)
end

# E18 — the fund reports at investor level; Ravi holds a second folio
Given("Golden Angels Fund I reports at investor level") do
  @fund.update_columns(json_fields: (@fund.json_fields || {}).merge("call_notice_on" => "kyc"))
end

# E26 — the IRR service does not answer (the stub is undone when the scenario ends)
Given("the IRR service does not answer") do
  allow_any_instance_of(XirrApi).to receive(:xirr).and_raise(Errno::ECONNREFUSED)
end

# E10 — the tracking rate was removed after the ratios were computed
Given("the exchange rates from rupees to dollars are removed") do
  ExchangeRate.where(entity_id: @entity.id, from: "INR", to: "USD").delete_all
end

# E30 — the rates the run stored as derived are not there: the lookup works the reverse rate out again

# X1, X2 — another firm's fund, and a ratio of it
Given("Blue Peak Capital has a fund with an IRR of {string}") do |shown|
  other = FactoryBot.create(:entity, entity_type: "Investment Fund", name: "Blue Peak Capital")
  @other_fund = FactoryBot.create(:fund, entity: other, name: "Blue Peak Fund I", currency: "INR")
  @other_ratio = FundRatio.create!(entity_id: other.id, fund: @other_fund, owner: @other_fund, name: "XIRR", value: shown.to_d, display_value: "#{shown} %",
                                   end_date: FundPerformanceAnswerSteps::AS_OF)
end

# X3 — an investor of another firm only
Given("Blue Peak Capital has the investor {string} in its own fund") do |name|
  other = Entity.find_by!(name: "Blue Peak Capital")
  investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Family")
  investor = FactoryBot.create(:investor, entity: other, investor_entity:, investor_name: name)
  FactoryBot.create(:capital_commitment, fund: @other_fund, entity: other, investor:, folio_id: "BP-1")
end

# E32 — a user who may open Ravi's folio only, asking about paid in
Given("the lookups are asked by Arjun, who may open the folio {string} only") do |folio|
  @arjun = FactoryBot.create(:user, entity: @entity, first_name: "Arjun", last_name: "Rao")
  @arjun.add_role(:employee)
  @arjun.permissions.set(:enable_funds)
  @arjun.save!(validate: false)
  @fpa_scoped_commitment = cca_commitment(folio)
end

# X5, X6 — what a request to act must leave as it was
Given("the ratio jobs and the stored ratios are noted") do
  @fpa_before = fpa_counts
  @fpa_job_calls = 0
  allow(FundRatiosJob).to receive(:perform_later) { @fpa_job_calls += 1 }
  allow(FundRatiosJob).to receive(:perform_now) { @fpa_job_calls += 1 }
end

# E36 — a verified payment made after the ratio date, in a call dated before it: the fund counts it by the date paid
Given("{string} paid {string} rupees on {string} in a call dated {string} that is verified") do |folio, rupees, paid, called|
  call = fpa_call("Call 3", Date.parse(called))
  fpa_remit(call, folio, rupees.delete(",").to_d, verify: true, paid_on: Date.parse(paid))
end

# E36 — the review's own left-out sets drift from the calculator's rule: they cut on the call's remittance date, where the
# fund counts the date paid. Only the review's copy changes; the calculator's figure and its scope stay as they are.
Given("the review's left-out rule cuts paid in on the remittance date, not the date paid") do
  allow_any_instance_of(RatioReview::RatioParts).to receive(:paid_in_date_column).and_return(:remittance_date)
end

# E31, H8, H17 — pages of 3 lines instead of 50, over the five remittances of the history
Given("lookups list {int} lines to a page") do |page|
  stub_const("RatioReview::InputSet::PAGE", page)
end

# The ratio rows and rates are noted before the model looks anything up (X9)
Given("the exchange rates and the stored ratios are noted") do
  @fpa_before = fpa_counts
end

# ── The model's script ───────────────────────────────────────────────────────────

# The five lookups, on Golden Angels Fund I, with these arguments (fund_id is added when the lookup runs)
Given("the model will call {string} for Golden Angels Fund I with:") do |tool, json|
  args = JSON.parse(json)
  fpa_call_tool(tool, args)
end

# H24 — the ratio formula the scenario made, by the id it has when the lookup runs
Given("the model will call {string} for Golden Angels Fund I with the ratio formula and:") do |tool, json|
  extra = JSON.parse(json)
  @scripted_llm.calls << [tool, -> { { "fund_id" => @fund.id, "ratio_formula_id" => @ratio_formula.id }.merge(extra) }]
end

Given("the model will call {string} for Blue Peak Capital's fund with:") do |tool, json|
  args = JSON.parse(json)
  fpa_call_tool(tool, args, fund: @other_fund)
end

# X2 — a ratio of another firm, by its id
Given("the model will call {string} for Blue Peak Capital's ratio") do |tool|
  extra = tool == "list_ratio_inputs" ? { "input" => "paid_in" } : {}
  @scripted_llm.calls << [tool, -> { { "fund_ratio_id" => @other_ratio.id }.merge(extra) }]
end

# The model asks for a ratio by the id it was given (the ratio's own row, looked up when the lookup runs)
Given("the model will call {string} for the ratio {string} of {string} with:") do |tool, name, date, json|
  extra = JSON.parse(json)
  @scripted_llm.calls << [tool, lambda {
    id = FundRatio.unscoped.where(fund_id: @fund.id, name:, end_date: Date.parse(date), capital_commitment_id: nil).order(:id).last.id
    { "fund_ratio_id" => id }.merge(extra)
  }]
end

Given("the model will call {string} for the uploaded ratio") do |tool|
  @scripted_llm.calls << [tool, -> { { "fund_ratio_id" => @uploaded_ratio.id } }]
end

Given("the model will call {string} for the uploaded ratio with:") do |tool, json|
  extra = JSON.parse(json)
  @scripted_llm.calls << [tool, -> { { "fund_ratio_id" => @uploaded_ratio.id }.merge(extra) }]
end

Given("the model will call {string} for the scenario run ratio") do |tool|
  @scripted_llm.calls << [tool, -> { { "fund_ratio_id" => @scenario_ratio.id } }]
end

# ── Following a figure ────────────────────────────────────────────────────────────────────

# T10b — every reference the answer carried is passed on as it is, in a second question, as the model would
When("Meera asks the Support Assistant {string} about every record the answer points to") do |question|
  tool = @fpa_walked_tool || "explain_fund_ratio"
  # Every time the model looked the tool up in the first question
  refs = @scripted_llm.last_results.select { |name, _| name == tool }.flat_map { |_, result| fpa_references(JSON.parse(result.to_s)) }.uniq
  expect(refs).not_to be_empty
  @fpa_refs = refs.first(40)
  @scripted_llm.calls.clear
  @fpa_refs.each { |ref| @scripted_llm.calls << ["list_ratio_inputs", ref] }
  sa_ask(question)
end

Given("the answer to follow is the one of {string}") do |tool|
  @fpa_walked_tool = tool
end

Then("every record the answer pointed to opened and added up to its figure") do
  results = @scripted_llm.last_results.filter_map { |name, result| JSON.parse(result.to_s) if name == "list_ratio_inputs" }
  expect(results.size).to eq(@fpa_refs.size)
  results.zip(@fpa_refs).each do |result, ref|
    expect(result).not_to have_key("error"), "#{ref.inspect} → #{result.inspect}"
    # A reference with no records behind it (an uploaded ratio's) has no figure to tie
    expect(result["ties"]).to be(true), "#{ref.inspect} did not tie: #{result.slice('figure', 'total', 'difference').inspect}" if result.key?("ties")
  end
  expect(results.count { |result| result.key?("ties") }).to be >= 1
end

Then("the answer pointed to at least {int} different records") do |count|
  expect(@fpa_refs.size).to be >= count
end

# ── Reading a lookup's result ─────────────────────────────────────────────────────────────────

Then("the lookup {string} has {string} of {string}") do |tool, path, expected|
  expect(fpa_dig(tool, path).to_s).to eq(expected)
end

Then("the lookup {string} has {string} saying {string}") do |tool, path, text|
  expect(fpa_dig(tool, path).to_json).to include(text)
end

Then("the lookup {string} has {string} not saying {string}") do |tool, path, text|
  expect(fpa_dig(tool, path).to_json).not_to include(text)
end

Then("the lookup {string} has no {string}") do |tool, path|
  expect(fpa_dig(tool, path)).to be_blank
end

Then("the lookup {string} has {int} entries in {string}") do |tool, count, path|
  expect(Array(fpa_dig(tool, path)).size).to eq(count)
end

Then("the lookup {string} has more than {int} entries in {string}") do |tool, count, path|
  expect(Array(fpa_dig(tool, path)).size).to be > count
end

# Each row of the table is found among the entries at the path, on the columns it gives (a column of a nested key reads "a.b")
Then("the lookup {string} lists in {string}:") do |tool, path, table|
  entries = Array(fpa_dig(tool, path))
  table.hashes.each do |row|
    found = entries.any? do |entry|
      row.all? { |column, expected| column.split(".").reduce(entry) { |node, key| node.is_a?(Hash) ? node[key] : nil }.to_s == expected }
    end
    expect(found).to be(true), "no entry of #{path} matches #{row.inspect} in #{entries.to_json}"
  end
end

# H21 — a line is a figure: its value, the rule that picked its records (or the sum that made it), and how to open them
Then("every line of the working of {string} shows its value with its rule or its sum and the records it opens") do |tool|
  lines = fpa_dig(tool, "working")
  expect(lines).not_to be_empty
  lines.each do |line|
    expect(line["value"]).to be_present, line.inspect
    expect(line["rule"].presence || line["arithmetic"].presence).to be_present, line.inspect
    # A line with a rule opens its records, unless the rule says there are none
    expect(line["inputs"].present? || line["rule"].to_s.start_with?("No ")).to be(true), line.inspect if line["rule"]
  end
end

Then("the lookup {string} adds up to {string} and ties") do |tool, total|
  result = fpa_result(tool)
  expect(result["total"]).to eq(total)
  expect(result["figure"]).to eq(total)
  expect(result["ties"]).to be(true)
end

Then("the lookup {string} does not tie, {string} short") do |tool, difference|
  result = fpa_result(tool)
  expect(result["ties"]).to be(false)
  expect(result["difference"].to_s).to include(difference)
end

Then("the lookup {string} shows every ratio name {string}") do |tool, names|
  names.split(", ").each { |name| expect(fpa_result(tool)["names_on_date"]).to include(name) }
end

# The ratio rows and exchange rates are as they were before the lookups (X5, X6, X9)
Then("the stored ratios and exchange rates are as they were") do
  expect(fpa_counts).to eq(@fpa_before)
end

Then("no ratio job was started") do
  expect(@fpa_job_calls).to eq(0)
end

Then("the stored ratios are as they were") do
  now = fpa_counts
  expect(now[:ratios]).to eq(@fpa_before[:ratios])
  expect(now[:ratio_values]).to eq(@fpa_before[:ratio_values])
end

Then("the lookup {string} did not run") do |tool|
  expect(@scripted_llm.last_results.map(&:first)).not_to include(tool)
end

Then("the lookup {string} ran {int} times") do |tool, count|
  expect(@scripted_llm.last_results.count { |name, _| name == tool }).to eq(count)
end
