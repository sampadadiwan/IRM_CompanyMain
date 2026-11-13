# Builds a brand-new demo fund with the fund ledger switched on and generated financial statements, for demos on
# development / staging (rake fund_ledger:demo_fund; refused in production). Never touches an existing fund: every run
# creates a new one.
#
# What #run builds (amounts are "units" of 1,00,000 in the fund's currency — ₹ lakh for INR, $100k for USD):
#   1. Fund + setup   — INR (April year, Indian AIF chart) or USD (January year, VC/PE chart); the Fund ledger
#                       permission; statements, layouts and the statement formula; system accounts, offset
#                       (settles-against) accounts and mapping rules, so every switch-on check passes; the NAV and
#                       partners' capital tie-outs configured; the starter accounts the demo never uses removed
#   2. History        — go-live = the start of the financial year that holds (today − 3 months), so there is always at
#                       least one finished quarter; before it, Drawdown 1 (45%) and two portfolio buys, carried into
#                       an approved opening balance on the go-live eve that agrees with them
#   3. Each finished quarter since go-live (up to four): a capital call with collections, portfolio buys / sales and
#      quarter-end valuations, a distribution (with TDS on INR), fee / expense / income account entries, and approved
#      journals paying the fee, the TDS and the opening accruals
#   4. Switch on      — through FundLedgerSwitch, as the Setup wizard's last step does
#   5. Statements     — per quarter: a successful accounting run; the bank statement balance, NAV and each LP's closing
#                       capital taken from the ledger's own figures (cash, NAV and capital checks ✓); then Generate (run
#                       inline, so no Sidekiq wait); every quarter but the last is locked, the last stays a ready draft
#                       with every check passed and no warning
#   WITH_ISSUES=1 adds, on the last quarter only: a bank statement 5,000 below the ledger (cash check warning), an
#   unmapped "Director Fees" entry, and journals waiting for approval / in draft / rejected.
#
# Calls, remittances, payments and distributions are inserted directly (rollups filled), so no notices, journeys or
# emails go to LPs. Portfolio buys and sales go through PortfolioInvestmentCreate, so holdings, cost of sold and
# valuations are the app's own. Switch on and Lock send their usual in-app notifications to the fund's users.
require_relative "evergreen_demo_portfolio"

class FundLedgerDemoFund
  # One unit = 1,00,000 of the fund's currency, in cents
  UNIT = 100_000 * 100
  # The bank statement balance entry: feeds the cash check, never an account (excluded mapping rule)
  BANK_STATEMENT = ["Cash In Hand", "Bank statement balance"].freeze
  # The NAV tie-out's fund-level entry and the partners' capital tie-out's per-LP entries (excluded mapping rules)
  NAV = ["NAV", "NAV Post Carry"].freeze
  CAPITAL = ["Capital Account", "Closing Capital"].freeze
  # The issues mode's unmapped entry
  UNMAPPED = ["Non Deal Expense", "Director Fees"].freeze

  # Per currency: chart template, financial-year start month and the template's own account names
  PROFILES = {
    "INR" => { template: "indian_aif", fy_month: 4,
               names: { retained: "Accumulated P&L", mgmt_fee: "Management fee (incl. GST)", admin: "Trustee and administration fees" } },
    "USD" => { template: "vc_pe_us", fy_month: 1,
               names: { retained: "Accumulated net increase in partners' capital", mgmt_fee: "Management fees", admin: "Fund administration fees" } }
  }.freeze
  # Account names both templates share
  COMMON_NAMES = { accrued: "Accrued expenses", professional: "Professional fees", bank_charges: "Bank and custody charges",
                   interest: "Interest income", dividend: "Dividend income" }.freeze

  # [entry type, entry name, account key] — every account entry the demo uploads goes through one of these
  RULES = [
    ["Fees", "Management Fee", :mgmt_fee], ["Fees", "GST on Mgmt Fee", :mgmt_fee],
    ["Non Deal Expense", "Audit Fees", :professional], ["Non Deal Expense", "Bank Charges", :bank_charges],
    ["Non Deal Expense", "Fund Administration", :admin], ["Income", "Interest", :interest], ["Income", "Dividend", :dividend]
  ].freeze

  # [LP name, commitment in units] — 1,000 units committed in all
  LPS = [["Banyan Family Office", 500], ["Coastal Pension Trust", 300], ["Meridian University Endowment", 200]].freeze

  # Portfolio companies: price per share (units) on the go-live eve or first quarter end, and its rise per quarter
  PRICES = { "Northwind Logistics" => [0.925, 0.025], "Kestrel Health" => [1.2, 0.0], "Aurora Fintech" => [1.25, 0.03],
             "Saffron Foods" => [1.04, 0.03] }.freeze

  # Trades in each finished quarter (index from go-live): [company, shares (− = sale), units paid / received, days in]
  TRADES = {
    0 => [["Aurora Fintech", 100, 120, 31], ["Kestrel Health", -50, 60, 49]],
    1 => [["Saffron Foods", 60, 60, 40]],
    2 => [["Aurora Fintech", 20, 26, 35]],
    3 => [["Northwind Logistics", -100, 98, 50]]
  }.freeze
  # Capital calls per quarter index: [percent of commitment, days in (due), days after due paid]
  CALLS = { 0 => [10, 0, 14], 1 => [8, 14, 14], 2 => [5, 14, 14], 3 => [5, 14, 14] }.freeze
  # Distributions per quarter index: [gross units, days in]
  DISTRIBUTIONS = { 0 => [50, 54], 2 => [40, 60] }.freeze
  # TDS withheld on INR distributions (Indian AIF only — the VC/PE chart has no TDS payable)
  TDS_RATE = 0.04

  attr_reader :entity, :fund, :log

  def initialize(entity:, maker:, approver:, currency: "INR", fund_name: nil, with_issues: false, out: $stdout, today: Time.zone.today)
    @entity = entity
    @maker = maker
    @approver = approver
    @currency = currency
    @profile = PROFILES.fetch(currency) { raise ArgumentError, "CURR must be INR or USD" }
    @fund_name = fund_name.presence || "Ledger Demo Fund #{Time.current.strftime('%Y-%m-%d %H:%M')}"
    @with_issues = with_issues
    @out = out
    @today = today
    @log = []
  end

  # Go-live: the start of the financial year holding (today − 3 months), so at least one quarter has finished
  def go_live
    @go_live ||= begin
      start = Date.new((@today - 3.months).year, @profile[:fy_month], 1)
      start > @today - 3.months ? start.prev_year : start
    end
  end

  # [[start, end], …] — the quarters since go-live that have finished, at most four
  def quarters
    @quarters ||= (0..3).map { |i| [go_live + (3 * i).months, (go_live + ((3 * i) + 2).months).end_of_month] }
                        .select { |_from, to| to < @today }
  end

  def plan
    [
      "Entity #{entity.id} · #{entity.name}; maker #{@maker.email}, approver #{@approver.email}#{' (same user — add a second user for maker–checker)' if @maker == @approver}",
      "New fund \"#{@fund_name}\" (#{@currency}, financial year from month #{@profile[:fy_month]}, #{@profile[:template]} chart)",
      "#{LPS.size} LPs committing 1,000 units; Drawdown 1 (45%) and two portfolio buys before go-live",
      "Go-live #{go_live}; approved opening balance on #{go_live - 1}",
      "Quarters: #{quarters.map { |from, to| "#{from}–#{to}" }.join(', ')} — calls, collections, trades, valuations, " \
      "distributions, fee / expense / income entries, approved journals",
      "Switch the ledger on; generate statements per quarter; lock all but the last (#{quarters.last&.last}), which stays a draft",
      (@with_issues ? "Issues on the last quarter: cash difference 5,000, an unmapped Director Fees entry, journals waiting / draft / rejected" : "Clean: every check passes")
    ]
  end

  def run
    raise ArgumentError, "Fund ledger demo data is never written in production" if Rails.env.production?
    raise ArgumentError, "No finished quarter since #{go_live}" if quarters.empty?

    # Search indexing is skipped for the demo rows (as financial_statements:demo does)
    Chewy.strategy(:bypass) do
      # Everything up to switch-on in one transaction: a failure leaves no half-built fund
      ActiveRecord::Base.transaction do
        create_fund
        setup_accounts
        create_lps
        history_before_go_live
        opening_balance
        quarters.each_with_index { |(from, to), i| quarter(i, from, to) }
        rollups
      end
      switch_on
      statements
    end
    say "Done. Fund #{fund.id} · #{fund.name}"
    say "  Ledger:     /fund_ledger_setting?fund_id=#{fund.id}"
    say "  Statements: /financial_statements?fund_id=#{fund.id}"
    log
  end

  private

  def say(line)
    @log << line
    @out&.puts(line)
  end

  # Units → cents
  def u(value)
    (value.to_d * UNIT).round
  end

  def inr? = @currency == "INR"

  def now = Time.current

  def insert(model, attrs)
    model.insert_all!([attrs.merge(created_at: now, updated_at: now)])
    model.unscoped.where(attrs.slice(:fund_id)).order(:id).last
  end

  ### 1. Fund and setup ###########################################################################

  def create_fund
    @fund = Fund.create!(entity:, name: @fund_name, currency: @currency, unit_types: "A", start_date: go_live - 2.years,
                         first_close_date: go_live - 2.years, details: "Demo fund for the fund ledger and financial statements")
    # The entity offers the fund ledger (the Ledger tab and Switch on need it)
    unless entity.permissions.enable_fund_ledger?
      entity.permissions.set(:enable_fund_ledger)
      entity.save!(validate: false)
      say "Enabled Fund ledger for #{entity.name}"
    end
    say "Fund #{fund.id} created"
  end

  def setup_accounts
    # Starter chart: accounts, system accounts and offset accounts (also creates the statements and the formula)
    result = FundLedgerChartBuilder.apply_template(fund:, key: @profile[:template])
    say "Chart (#{@profile[:template]}): #{result[:created]} accounts, #{result[:system_accounts_set]} system accounts"
    # Financial year, and where the NAV and partners' capital tie-outs read their figures from
    fund.reload.financial_statement_setting.update!(fiscal_year_start_month: @profile[:fy_month], nav_entry_type: NAV[0], nav_entry_name: NAV[1],
                                                    capital_entry_type: CAPITAL[0], capital_entry_name: CAPITAL[1])
    # Mapping rules for every entry the demo uploads; the tie-out entries (bank statement, NAV, LP capital) are excluded
    RULES.each do |type, name, key|
      FinancialStatementMappingRule.create!(fund:, entity:, entry_type: type, name:, account: account(key))
    end
    [BANK_STATEMENT, NAV, CAPITAL].each do |type, name|
      FinancialStatementMappingRule.create!(fund:, entity:, entry_type: type, name:, excluded: true)
    end
    trim_chart
    # Ledger settings: go-live and where the bank statement balance comes from
    FundLedgerSetting.create!(fund:, entity:, go_live_date: go_live,
                              bank_statement_entry_type: BANK_STATEMENT[0], bank_statement_entry_name: BANK_STATEMENT[1])
  end

  # A real fund trims the starter chart to what it uses: every account no system account, rule or demo journal uses is
  # taken off the statements and deleted (as Mapping › Delete account does), so no line warns "no entries feed this line"
  def trim_chart
    used = FundLedgerSystemAccount.where(fund_id: fund.id).pluck(:financial_statement_account_id) +
           FinancialStatementMappingRule.where(fund_id: fund.id).where.not(financial_statement_account_id: nil).pluck(:financial_statement_account_id) +
           [account(:accrued).id, account(:retained).id]
    unused = FinancialStatementAccount.where(fund_id: fund.id).where.not(id: used).to_a
    unused.each do |acc|
      # The account's own guard refuses while it is placed on a statement: remove it from the layout first
      acc.layout_rows.destroy_all
      acc.destroy!
    end
    say "Chart trimmed: #{unused.map(&:name).to_sentence} removed (not used by the demo)"
  end

  # A template account by key (:retained, :mgmt_fee …)
  def account(key)
    name = @profile[:names][key] || COMMON_NAMES.fetch(key)
    @accounts ||= {}
    @accounts[key] ||= FinancialStatementAccount.find_by!(fund_id: fund.id, name:)
  end

  def system_account(kind)
    @system_accounts ||= {}
    @system_accounts[kind] ||= FundLedgerSystemAccount.find_by!(fund_id: fund.id, kind:).account
  end

  ### 2. LPs and history before go-live ###########################################################

  # The entity's LP with this name (created with its own investor entity, as the investor form does); one commitment each
  def create_lps
    @commitments = LPS.each_with_index.map do |(name, units), i|
      investor = entity.investors.find_by(investor_name: name, category: "LP") || begin
        # Stable email: a re-run in the same entity reuses the LP (Entity validates name scoped to email)
        email = "demo+lp#{Digest::MD5.hexdigest(name).first(10)}@example.com"
        investor_entity = Entity.find_by(primary_email: email) || Entity.create!(name:, entity_type: "Investor", primary_email: email)
        entity.investors.create!(investor_name: name, investor_entity:, category: "LP", primary_email: email)
      end
      commitment = insert(CapitalCommitment, entity_id: entity.id, fund_id: fund.id, investor_id: investor.id, investor_name: name,
                                             folio_id: "LD-#{fund.id}-#{i + 1}", unit_type: "A", folio_currency: @currency,
                                             commitment_date: go_live - 2.years, committed_amount_cents: u(units),
                                             orig_committed_amount_cents: u(units), folio_committed_amount_cents: u(units),
                                             orig_folio_committed_amount_cents: u(units), percentage: units / 10.0, onboarding_completed: true)
      { commitment:, investor:, units:, called: 0.to_d, collected: 0.to_d, distributed: 0.to_d }
    end
    say "#{@commitments.size} LPs, 1,000 units committed"
  end

  # Records before go-live: the ledger never reads them (the opening balance stands in), but the fund's screens do
  def history_before_go_live
    # Drawdown 1: 45% called nine months before go-live, all paid two weeks later → 450 contributed
    capital_call(1, 45, go_live - 9.months, paid_after: 14)
    # Northwind 400 @ 0.90 = 360 and Kestrel 50 @ 0.80 = 40 → 400 at cost
    trade("Northwind Logistics", 400, 360, go_live - 22.months)
    trade("Kestrel Health", 50, 40, go_live - 15.months)
    # Valued on the go-live eve: Northwind 0.925 (370), Kestrel 1.20 (60) → 30 above cost, the opening FV adjustment
    value_holdings(go_live - 1, 0)
  end

  # The audited balance sheet at the go-live eve, agreeing with the records above:
  #   Bank 50 + Investments 400 + FV adjustment 30 = Accrued expenses 5 + Contributions 450 + Retained 25
  def opening_balance
    journal = journal("opening", go_live - 1, "Audited balance sheet at #{I18n.l(go_live - 1)}",
                      [[system_account("bank"), 50], [system_account("investments_cost"), 400], [system_account("fv_adjustment"), 30],
                       [account(:accrued), 5], [system_account("contributions"), 450], [account(:retained), 25]])
    approve(journal)
    say "Opening balance approved (journal ##{journal.id})"
  end

  ### 3. Each finished quarter ####################################################################

  def quarter(index, from, to)
    # Fee and TDS of the previous quarter paid early in this one; the opening accruals paid in the first
    pay_previous_quarter(index, from)
    # This quarter's call (and, in the second, the rest of the first call's short payment)
    pct, due_in, paid_after = CALLS.fetch(index)
    capital_call(index + 2, pct, from + due_in, paid_after:, short_lp: index.zero?)
    pay_shortfall(from + 5) if index == 1
    # Trades and the quarter-end valuations of everything still held
    TRADES.fetch(index, []).each { |company, shares, units, day| trade(company, shares, units, from + day) }
    value_holdings(to, index + 1)
    # A distribution in some quarters
    gross, day = DISTRIBUTIONS[index]
    distribution(index, gross, from + day) if gross
    # Fee, expenses and income uploaded as account entries at the quarter end
    entries(index, to)
    say "Quarter #{from} – #{to} recorded"
  end

  # Drawdown n: pct% of every commitment, due on `due`; paid `paid_after` days later. In the first quarter the smallest
  # LP pays 15 of its 20 (the rest arrives next quarter), so Drawdown receivable shows something on the Balance Sheet.
  def capital_call(number, pct, due, paid_after:, short_lp: false)
    amount = u(pct * 10)
    call = insert(CapitalCall, entity_id: entity.id, fund_id: fund.id, name: "Drawdown #{number}", call_date: due - 15, due_date: due,
                               percentage_called: pct, call_basis: "Percentage of Commitment", approved: true, approved_by_user_id: @approver.id,
                               manual_generation: true, call_amount_cents: amount, amount_to_be_called_cents: amount)
    collected_total = 0
    @commitments.each do |lp|
      called = u(lp[:units] * pct / 100.0)
      paid = short_lp && lp == @commitments.last ? called - u(5) : called
      remittance = insert(CapitalRemittance, entity_id: entity.id, fund_id: fund.id, capital_call_id: call.id, investor_id: lp[:investor].id,
                                             capital_commitment_id: lp[:commitment].id, investor_name: lp[:investor].investor_name,
                                             folio_id: lp[:commitment].folio_id, status: paid == called ? "Paid" : "Pending", verified: true,
                                             call_amount_cents: called, collected_amount_cents: paid, folio_call_amount_cents: called,
                                             folio_collected_amount_cents: paid, committed_amount_cents: lp[:commitment].committed_amount_cents,
                                             folio_committed_amount_cents: lp[:commitment].committed_amount_cents, percentage: pct,
                                             remittance_date: due - 15, payment_date: due + paid_after, call_basis: "Percentage of Commitment")
      remittance_payment(remittance, lp, paid, due + paid_after)
      lp[:called] += called
      @short = remittance if paid < called
      collected_total += paid
    end
    call.update_columns(collected_amount_cents: collected_total)
  end

  def remittance_payment(remittance, lp, amount, date)
    insert(CapitalRemittancePayment, entity_id: entity.id, fund_id: fund.id, capital_remittance_id: remittance.id, investor_id: lp[:investor].id,
                                     amount_cents: amount, folio_amount_cents: amount, payment_date: date, reference_no: "DEMO-#{remittance.id}")
    lp[:collected] += amount
  end

  # The rest of the first quarter's short payment (5 units)
  def pay_shortfall(date)
    remittance_payment(@short, @commitments.last, u(5), date)
    @short.update_columns(collected_amount_cents: @short.call_amount_cents, folio_collected_amount_cents: @short.call_amount_cents, status: "Paid")
    CapitalCall.where(id: @short.capital_call_id).update_all(["collected_amount_cents = collected_amount_cents + ?", u(5)])
  end

  # A buy (shares > 0) or sale (shares < 0) through the app's own service; a sale's cost of sold is attributed FIFO at once
  def trade(company, shares, units, date)
    @instruments ||= {}
    if shares.positive?
      # Own instrument per fund: valuations belong to company + instrument, so this fund's prices never mix with another's
      pc, instrument = WithValidationRules.skip do
        EvergreenDemoPortfolio.buy(fund, name: company, shares:, bought_on: date, cost_cents: u(units),
                                         notes: "Ledger demo", instrument_name: "#{company} Equity · #{fund.name}")
      end
      @instruments[company] ||= [pc, instrument, 0]
    else
      pc, instrument, = @instruments.fetch(company)
      pi = PortfolioInvestment.new(entity:, fund:, portfolio_company: pc, investment_instrument: instrument, investment_date: date, quantity: shares,
                                   ex_expenses_base_amount_cents: u(units), category: "Unlisted", sub_category: "Equity", notes: "Ledger demo",
                                   created_by_import: true)
      result = WithValidationRules.skip { PortfolioInvestmentCreate.call(portfolio_investment: pi) }
      raise "Sale of #{company}: #{pi.errors.full_messages.to_sentence.presence || result[:errors]}" unless result.success?
    end
    # Shares still held, for the valuations
    @instruments[company][2] += shares
  end

  # Values every holding still held on `date`; step 0 = the go-live eve, n = the nth quarter end
  def value_holdings(date, step)
    @instruments.each do |company, (pc, instrument, held)|
      next unless held.positive?

      base, rise = PRICES.fetch(company)
      # Companies first valued at a quarter end (bought after go-live) start from their base price there
      @first_step ||= {}
      @first_step[company] ||= step
      price = base + (rise * (step - @first_step[company]))
      EvergreenDemoPortfolio.value(fund, pc, instrument, date:, per_share_cents: u(price), shares: held)
    end
  end

  # Completed payments to every LP, pro rata; INR withholds TDS
  def distribution(index, gross, date)
    tax_rate = inr? ? TDS_RATE : 0
    dist = insert(CapitalDistribution, entity_id: entity.id, fund_id: fund.id, title: "Distribution #{index + 1}", distribution_date: date,
                                       gross_amount_cents: u(gross), distribution_amount_cents: u(gross),
                                       completed_distribution_amount_cents: u(gross), completed: true, approved: true,
                                       approved_by_user_id: @approver.id, manual_generation: true)
    @commitments.each do |lp|
      share = gross * lp[:units] / 1000.0
      insert(CapitalDistributionPayment, entity_id: entity.id, fund_id: fund.id, capital_distribution_id: dist.id, investor_id: lp[:investor].id,
                                         capital_commitment_id: lp[:commitment].id, investor_name: lp[:investor].investor_name,
                                         folio_id: lp[:commitment].folio_id, payment_date: date, completed: true, percentage: lp[:units] / 10.0,
                                         gross_payable_cents: u(share), income_cents: u(share), folio_amount_cents: u(share),
                                         tax_with_fees_cents: u(share * tax_rate), net_payable_cents: u(share * (1 - tax_rate)),
                                         reinvestment_with_fees_cents: 0)
      lp[:distributed] += u(share)
    end
    @tds = u(gross * tax_rate)
  end

  # Quarter-end account entries: management fee (2% a year on 1,000 → 5; + 18% GST on INR), audit, bank charges,
  # administration, interest and dividends (a larger dividend in the second quarter)
  def entries(index, to)
    @fee = u(5) + (inr? ? u(0.9) : 0)
    rows = [["Fees", "Management Fee", 5], ["Non Deal Expense", "Audit Fees", 1.5], ["Non Deal Expense", "Bank Charges", 0.05],
            ["Non Deal Expense", "Fund Administration", 0.6], ["Income", "Interest", 1.2], ["Income", "Dividend", index == 1 ? 3 : 0.8]]
    rows << ["Fees", "GST on Mgmt Fee", 0.9] if inr?
    rows.each { |type, name, units| entry(type, name, to, u(units)) }
  end

  def entry(entry_type, name, date, cents, cumulative: false)
    AccountEntry.create!(entity_id: entity.id, fund:, entry_type:, name:, reporting_date: date, amount_cents: cents, cumulative:,
                         notes: "fund_ledger:demo_fund")
  end

  # Early in each quarter: last quarter's management fee to the manager and its TDS to the government; in the first
  # quarter the 5 of expenses accrued in the opening balance
  def pay_previous_quarter(index, from)
    if index.zero?
      approve(journal("payment", from + 20, "Opening accrued expenses paid", [[account(:accrued), -5], [system_account("bank"), -5]]))
      return
    end
    fee = @fee.to_d / UNIT
    approve(journal("payment", from + 10, "Management fee paid to the manager", [[system_account("fee_payable"), -fee], [system_account("bank"), -fee]]))
    return unless @tds.to_d.positive?

    tds = @tds.to_d / UNIT
    approve(journal("payment", from + 7, "TDS on distributions deposited", [[system_account("tds_payable"), -tds], [system_account("bank"), -tds]]))
    @tds = 0
  end

  # Saved through the app's own action (preparer recorded); lines are [account, units]
  def journal(kind, date, description, lines)
    journal = FundLedgerJournal.new(fund:, entity_id: entity.id)
    attrs = { kind:, journal_date: date, description:,
              lines_attributes: lines.each_with_index.to_h { |(acc, units), i| [i.to_s, { financial_statement_account_id: acc.id, amount_cents: u(units) }] } }
    # The preparer memo is per request; each journal is its own
    ApprovalMakerCache.reset
    result = FundLedgerJournalAction.save(journal, attrs, user: @maker)
    raise "Journal \"#{description}\" not saved: #{result.error}" unless result.ok?

    journal
  end

  # Demo data: approved straight away by the approver (the maker prepared it)
  def approve(journal)
    journal.update_columns(status: "approved", approved_by_id: @approver.id, approved_at: now)
  end

  # Called / collected / distributed totals on each commitment and the fund (inserted rows skip the counters)
  def rollups
    @commitments.each do |lp|
      lp[:commitment].update_columns(call_amount_cents: lp[:called], collected_amount_cents: lp[:collected], folio_call_amount_cents: lp[:called],
                                     folio_collected_amount_cents: lp[:collected], distribution_amount_cents: lp[:distributed])
    end
    fund.update_columns(committed_amount_cents: u(1000), call_amount_cents: @commitments.sum { |lp| lp[:called] },
                        collected_amount_cents: @commitments.sum { |lp| lp[:collected] },
                        distribution_amount_cents: @commitments.sum { |lp| lp[:distributed] }, capital_commitments_count: @commitments.size)
  end

  ### 4. Switch on ################################################################################

  def switch_on
    result = FundLedgerSwitch.call(fund:, user: @maker, on: true)
    raise "Ledger not switched on: #{Array(result[:blockers]).to_sentence}" unless result.success?

    say "Ledger switched on"
  end

  ### 5. Statements per quarter ###################################################################

  def statements
    quarters.each_with_index do |(from, to), i|
      last = i == quarters.size - 1
      issues(from, to) if last && @with_issues
      accounting_run(from, to, locked: !last)
      tie_out_entries(from, to, short: last && @with_issues)
      statement = generate(from, to)
      if last
        say "Statements #{from} – #{to}: #{statement.state} (draft), #{statement.checks_list.count { |c| c['status'] == 'passed' }} checks passed, " \
            "#{statement.warning_checks.size} warnings, #{statement.unmapped_count} unmapped"
      else
        FinancialStatementLock.call(statement, user: @approver)
        say "Statements #{from} – #{to}: locked"
      end
    end
  end

  # The accounting run Generate needs (no formulas run; it only marks the period done). Created unlocked, as the allocate
  # screen does — the rule "allocation_run_already_locked" refuses saving a locked run — then locked by flag.
  def accounting_run(from, to, locked:)
    run = WithValidationRules.skip do
      AllocationRun.create!(entity:, fund:, user: @maker, start_date: from, end_date: to, run_allocations: true, status: "Success")
    end
    run.update_column(:locked, true) if locked
  end

  # The quarter-end figures the tie-out checks compare with, taken from the ledger itself so they agree:
  #   bank statement balance = the ledger's bank (cash check ✓) — or 5,000 short in the issues mode
  #   NAV                    = partners' capital (NAV tie-out ✓)
  #   each LP's closing capital, pro rata by commitment, summing to partners' capital (capital tie-out ✓)
  def tie_out_entries(from, to, short:)
    figures = FinancialStatementCalculator.call(fund:, start_date: from, end_date: to).figures
    bank = figures.dig(system_account("bank").id, "balance").to_d
    entry(*BANK_STATEMENT, to, short ? bank - 500_000 : bank, cumulative: true)
    # Partners' capital as the Balance check counts it: capital accounts + the P&L since inception
    capital = FinancialStatementCalculator.capital_total(figures, FinancialStatementCalculator.saved_mapping(fund).accounts, "balance")
    entry(*NAV, to, capital, cumulative: true)
    # Per LP; the last takes the rounding so the folios add up exactly
    remaining = capital
    @commitments.each_with_index do |lp, i|
      share = i == @commitments.size - 1 ? remaining : (capital * lp[:units] / 1000).round
      remaining -= share
      AccountEntry.create!(entity_id: entity.id, fund:, capital_commitment_id: lp[:commitment].id, investor_id: lp[:investor].id,
                           folio_id: lp[:commitment].folio_id, entry_type: CAPITAL[0], name: CAPITAL[1], reporting_date: to,
                           amount_cents: share, cumulative: true, notes: "fund_ledger:demo_fund")
    end
  end

  # Generate, with the statements run (and its refresh) performed inline instead of on Sidekiq
  def generate(from, to)
    statement = inline_jobs { FinancialStatementGenerate.call(fund:, start_date: from, end_date: to, user: @maker) }.reload
    raise "Statements #{from} – #{to} not ready: #{statement.state} (#{statement.run_error})" unless statement.state == "ready"

    statement
  end

  def inline_jobs
    previous = ActiveJob::Base.queue_adapter
    ActiveJob::Base.queue_adapter = :inline
    yield
  ensure
    ActiveJob::Base.queue_adapter = previous
  end

  # WITH_ISSUES=1, last quarter: an unmapped entry and journals in every other state
  def issues(from, to)
    entry(*UNMAPPED, to, u(0.08))
    waiting = journal("payment", from + 40, "Legal fees paid", [[account(:accrued), -0.4], [system_account("bank"), -0.4]])
    waiting.update_columns(status: "submitted")
    journal("adjustment", to, "Auditor's valuation adjustment (draft)", [[system_account("fv_adjustment"), -1], [system_account("unrealised_gain"), -1]])
    rejected = journal("payment", from + 30, "Courier charges paid from the wrong account", [[account(:accrued), -0.02], [system_account("bank"), -0.02]])
    rejected.update_columns(rejection_reason: "Paid from the operating account, not the collection account")
    say "Issues added: unmapped Director Fees, a journal waiting for approval, a draft, a rejected one; cash 5,000 short"
  end
end
