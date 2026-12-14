# Builds the "Ledger Showcase Fund": one small INR fund whose records walk every path of the fund ledger and of
# statement generation with the ledger on, for demos and for the business / ops explainer
# (docs/operations/fund_ledger_showcase_fund.md). rake fund_ledger:showcase_fund; refused in production. Every run
# creates a new fund; nothing existing is changed (the entity's Fund ledger permission is switched on if it was off).
#
# The story (amounts in ₹ lakh — one unit = 1,00,000):
#   Before go-live  the fund ran statements-only: its own accounts (Cash at bank, Professional fees, Interest income,
#                   Realised gain on investments) and mapping rules — one sends the uploaded bank balance to Cash at bank,
#                   one sends uploaded realised gains to the gain account (both become switch-on conflicts). Drawdown 1
#                   (40%) and a Northwind buy happened then; the ledger never reads them — the opening balance does.
#   Setup           the six wizard steps through the app's own code: template (pre-existing names skipped), system
#                   accounts (Bank changed to the fund's own account, then renamed), offset accounts, start date,
#                   opening balance (sent, reminded, approved by the second person), conflicts fixed, Switch on —
#                   with the refused Switch-on attempts on the way recorded
#   Q1 FY27         a call with Other Fees (one split to income), a short payment, a buy, a sale with an exit cost (split),
#                   a distribution with TDS, carry (split) and a reinvestment, fee / expense / income uploads, valuations,
#                   a bank balance 0.10 short → bank reconciliation warning → locked with a reason (audit support filed)
#   Q2 FY27         the late payment, journals typed (Quick-fill style, with an attachment), imported from Excel (one
#                   refused whole, the file re-uploaded and refused), a reversal, a return of capital (split by a choice
#                   field), a stock conversion, valuations, a bank balance that agrees → locked clean (continuity ✓)
#   October 2026    the open period: a portfolio dividend (warning) and its journal, a new holding, journals waiting /
#                   draft / rejected, no October bank balance yet → generated, left as a draft
#   Finally         the Day book downloads (whole ledger; Bank's account ledger), switch off → regenerate → switch on
#   Refusals        every rule that says no is tried against the real code and its message recorded; the ones that would
#                   change data run inside a transaction that is rolled back, so the fund stays clean
#
# Calls, remittances, payments and distributions are inserted directly (as fund_ledger:demo_fund does), so no LP gets
# a notice. Portfolio trades, valuations and the stock conversion go through the app's own services. Journals, the
# import, splits, switch on/off, Generate, Lock and the downloads go through the app's own actions and send their usual
# alerts to the two users (maker and approver). Background jobs run inline, so nothing waits for Sidekiq.
#
# The run's results (figures, checks, refusal messages, ids) are written to tmp/fund_ledger_showcase/<fund id>.json —
# the doc's figures are read from there, never typed by hand.
require_relative "fund_ledger_demo_fund"

class FundLedgerShowcaseFund < FundLedgerDemoFund
  GO_LIVE = Date.new(2026, 4, 1)
  # The three periods since go-live: two quarters (locked) and the open month
  PERIODS = {
    "q1" => [Date.new(2026, 4, 1), Date.new(2026, 6, 30)],
    "q2" => [Date.new(2026, 7, 1), Date.new(2026, 9, 30)],
    "oct" => [Date.new(2026, 10, 1), Date.new(2026, 10, 31)]
  }.freeze

  # [LP name, commitment in units] — 1,000 units in all
  LPS = [["Banyan Family Office", 600], ["Coastal Pension Trust", 400]].freeze

  # The uploaded bank balance (statements-only days: mapped to Cash at bank; with the ledger: the bank statement balance)
  BANK_BALANCE = ["Cash In Hand", "HDFC statement balance"].freeze
  # Uploaded realised gains (statements-only days) — a conflict once the ledger works gains out itself
  GAIN_UPLOAD = ["Gain", "Realised Gain"].freeze

  # The fund's own accounts from its statements-only days: [key, name, type]
  OWN_ACCOUNTS = [
    [:cash, "Cash at bank", "asset"], [:professional, "Professional fees", "expense"],
    [:interest, "Interest income", "income"], [:realised, "Realised gain on investments", "gain_loss"]
  ].freeze
  BANK_NAME = "HDFC Current A/c 0123".freeze

  # Mapping rules: [entry type, entry name, account key] (template names resolved after the template is applied)
  RULES = [
    ["Non Deal Expense", "Audit Fees", :professional], ["Income", "Interest", :interest],
    ["Fees", "Management Fee", :mgmt_fee], ["Fees", "GST on Mgmt Fee", :mgmt_fee],
    ["Non Deal Expense", "Bank Charges", :bank_charges]
  ].freeze

  # Template account names (Indian AIF chart) the story uses
  NAMES = {
    mgmt_fee: "Management fee (incl. GST)", bank_charges: "Bank and custody charges", accrued: "Accrued expenses",
    retained: "Accumulated P&L", carry: "Carry payable", dividend: "Dividend income", template_bank: "Bank",
    investments: "Investments – cost", fv: "Fair value adjustment", contributions: "Unit capital contributed",
    other_fees: "Other fees collected", fee_payable: "Management fee payable", tds: "TDS payable"
  }.freeze

  # Accounts the story adds by hand (Mapping tab › Add account): [key, name, type]
  ADDED_ACCOUNTS = [[:exit_costs, "Deal and exit costs", "expense"], [:return_of_capital, "Return of capital", "capital"]].freeze
  # The custom fields the splits read, as an admin would add them under Form Types: [label, field type, options]
  CUSTOM_FIELDS = { "exit_cost" => ["Exit cost", "NumberField", nil],
                    "distribution_type" => ["Distribution Type", "Select", "Income,Return of capital"] }.freeze

  # Template accounts the story never uses, deleted (Mapping › Delete account) so no statement line sits empty
  UNUSED = ["Interest / dividend receivable", "TDS receivable", "Trustee and administration fees", "Stamp duty", "Other expenses"].freeze

  RESULTS_DIR = Rails.root.join("tmp/fund_ledger_showcase")

  # Runs every job at once, including those scheduled for later (Noticed's delayed emails), so a demo run never waits
  # for Sidekiq and leaves nothing queued behind it
  class NowAdapter < ActiveJob::QueueAdapters::InlineAdapter
    def enqueue_at(job, _timestamp) = enqueue(job)
  end

  attr_reader :results

  def initialize(entity:, maker:, approver:, fund_name: nil, with_conversion: false, out: $stdout, today: Time.zone.today)
    @with_conversion = with_conversion
    super(entity:, maker:, approver:, currency: "INR", fund_name: fund_name.presence || "Ledger Showcase Fund #{Time.current.strftime('%Y-%m-%d %H:%M')}",
          out:, today:)
    @results = { "periods" => {}, "refusals" => [], "journals" => {}, "setup" => {}, "downloads" => {}, "switch" => {} }
  end

  def go_live = GO_LIVE

  def plan
    [
      "Entity #{entity.id} · #{entity.name}; maker #{@maker.email}, approver #{@approver.email}#{' (same user — journals need a second person: pass APPROVER_ID)' if @maker == @approver}",
      "New fund \"#{@fund_name}\" (INR, April year, Indian AIF chart) with a statements-only past and 2 LPs (1,000 units)",
      "Setup wizard steps 1–6 with the refused Switch-on attempts; ledger start date #{I18n.l(GO_LIVE)}; opening balance approved",
      "Q1 FY27: call with Other Fees, short payment, buy, sale with exit cost, distribution (TDS, carry, reinvestment), uploads, " \
      "valuations, bank balance 0.10 short → locked with a reason",
      "Q2 FY27: late payment, typed + imported journals (one refused, file re-uploaded), reversal, return of capital#{', stock conversion' if @with_conversion} → locked clean",
      "October 2026: dividend, new holding, journals waiting / draft / rejected → draft statements",
      "Switch off → Q1 regenerated → switch on (before Q1 is locked); Day book downloads; ~25 refusal paths recorded (rolled back)",
      "Results: #{RESULTS_DIR}/<fund id>.json"
    ]
  end

  def run
    raise ArgumentError, "Fund ledger demo data is never written in production" if Rails.env.production?
    raise ArgumentError, "The showcase needs today after #{I18n.l(PERIODS['oct'].last)}" unless @today > PERIODS["oct"].last
    raise ArgumentError, "Journals need a second person: pass a different APPROVER_ID" if @maker == @approver

    # letter_opener must not try to open a browser for the alerts' emails
    ENV["LAUNCHY_DRY_RUN"] = "true"
    # An Indian AIF: the ledger's words and messages are the India site's (APP_LOCALE "en"), whatever this box runs as
    locale = ENV.fetch("APP_LOCALE", nil)
    ENV["APP_LOCALE"] = "en"
    Chewy.strategy(:bypass) do
      I18n.with_locale(:en) do
        inline_jobs do
          statements_only_past
          setup_wizard
          quarter_one
          quarter_two
          october
          refusals
          downloads
          switch_on_refused_with_locks
          roll_up_counters
        end
      end
    end
    write_results
    ENV["APP_LOCALE"] = locale
    say "Done. Fund #{fund.id} · #{fund.name}"
    say "  Ledger:     /fund_ledger_setting?fund_id=#{fund.id}"
    say "  Statements: /financial_statements?fund_id=#{fund.id}"
    say "  Results:    #{results_path}"
    log
  end

  private

  ### 0. Helpers ##################################################################################

  # The records are inserted directly (fixed dates, no callbacks), so the totals CapHive's counter_culture roll-ups
  # keep — the fund page's Committed / Called / Collected / Distributed, each commitment's, each call's — are worked
  # out at the end the way the app does after an import: CapitalRemittancesCountersJob for remittances, counter_culture's
  # own reconciler (scoped the same way) for distribution payments and commitments. Without it the fund page reads ₹0
  # while the ledger shows the money (docs/operations/fund_ledger_showcase_tieout.md)
  def roll_up_counters
    CapitalRemittancesCountersJob.perform_now([fund.id])
    # Parents with a fund_id (distribution, commitment) by fund; the fund itself by id
    CapitalDistributionPayment.counter_culture_fix_counts where: { fund_id: fund.id }, exclude: [:fund, %i[capital_commitment investor_kyc]]
    CapitalDistributionPayment.counter_culture_fix_counts where: { id: fund.id }, only: [:fund]
    CapitalCommitment.counter_culture_fix_counts where: { id: fund.id }, only: [:fund]
    say "Roll-ups: fund #{fund.reload.committed_amount_cents / 100} committed, #{fund.call_amount_cents / 100} called, " \
        "#{fund.collected_amount_cents / 100} collected, #{fund.distribution_amount_cents / 100} distributed"
  end

  def entry(entry_type, name, date, cents, cumulative: false)
    AccountEntry.create!(entity_id: entity.id, fund:, entry_type:, name:, reporting_date: date, amount_cents: cents, cumulative:,
                         notes: "fund_ledger:showcase_fund")
  end

  # An account by story key: the fund's own, an added one, or a template one
  def acc(key)
    @accounts ||= {}
    @accounts[key] ||= begin
      own = OWN_ACCOUNTS.find { |k, _n, _t| k == key } || ADDED_ACCOUNTS.find { |k, _n, _t| k == key }
      name = if key == :cash
               @renamed ? BANK_NAME : "Cash at bank"
             else
               own&.dig(1) || NAMES.fetch(key)
             end
      FinancialStatementAccount.find_by!(fund_id: fund.id, name:)
    end
  end

  def system(kind)
    FundLedgerSystemAccount.find_by!(fund_id: fund.id, kind:).account
  end

  def ledger_setting = FundLedgerSetting.find_by!(fund_id: fund.id)

  # A refusal the real code gave: what was tried, the rule, and the message the user sees
  def refused(path, message)
    @results["refusals"] << { "path" => path, "message" => message.to_s }
    say "  refused (#{path}): #{message}"
  end

  # Runs the block and undoes everything it wrote (for refusal paths that need data changed first)
  def rolled_back
    value = nil
    ActiveRecord::Base.transaction(requires_new: true) do
      value = yield
      raise ActiveRecord::Rollback
    end
    value
  end

  # Lines are [account, units] in each account's natural sign (asset / expense up = +; liability / capital / income up = +)
  def journal_attrs(kind, date, description, lines)
    { kind:, journal_date: date, description:,
      lines_attributes: lines.each_with_index.to_h { |(account, units), i| [i.to_s, { financial_statement_account_id: account.id, amount_cents: u(units) }] } }
  end

  # A journal saved by `by` through the app's own action (preparer recorded); not submitted
  def draft_journal(kind, date, description, lines, by: @maker)
    journal = FundLedgerJournal.new(fund:, entity_id: entity.id)
    # The preparer memo is per request; each journal is its own
    ApprovalMakerCache.reset
    result = FundLedgerJournalAction.save(journal, journal_attrs(kind, date, description, lines), user: by)
    raise "Journal \"#{description}\" not saved: #{result.error}" unless result.ok?

    journal
  end

  def submit(journal, by: @maker)
    result = FundLedgerJournalAction.submit(journal.reload, user: by)
    raise "Journal ##{journal.id} not submitted: #{result.error}" unless result.ok?

    journal
  end

  def approve(journal, by: @approver)
    ApprovalMakerCache.reset
    result = FundLedgerJournalAction.approve(journal.reload, user: by)
    raise "Journal ##{journal.id} not approved: #{result.error}" unless result.ok?

    journal
  end

  # Typed, submitted by the maker, approved by the approver; `key` names it in the results
  def approved_journal(key, kind, date, description, lines)
    journal = approve(submit(draft_journal(kind, date, description, lines)))
    note_journal(key, journal)
    journal
  end

  def note_journal(key, journal)
    journal.reload
    @results["journals"][key] = { "id" => journal.id, "status" => journal.status_label, "date" => journal.journal_date.iso8601,
                                  "description" => journal.description, "kind" => journal.kind_label, "import_ref" => journal.import_ref,
                                  "lines" => journal.lines.map { |l| [l.account.name, (l.amount_cents.to_d / UNIT).to_f] } }
  end

  ### 1. The statements-only past #################################################################

  def statements_only_past
    create_fund
    # Financial Statements as the fund had them before the ledger: statements, layouts and formula; its own accounts
    setup = FinancialStatementSetup.new(fund)
    setup.ensure!
    fund.reload.financial_statement_setting.update!(fiscal_year_start_month: 4, nav_entry_type: NAV[0], nav_entry_name: NAV[1],
                                                    capital_entry_type: CAPITAL[0], capital_entry_name: CAPITAL[1])
    OWN_ACCOUNTS.each do |_key, name, type|
      account = FinancialStatementAccount.create!(fund:, entity_id: entity.id, name:, account_type: type)
      setup.place_account(account)
    end
    # Its mapping rules then: the bank balance and realised gains were uploaded straight into accounts
    rule(["Non Deal Expense", "Audit Fees"], acc(:professional))
    rule(%w[Income Interest], acc(:interest))
    rule(BANK_BALANCE, acc(:cash))
    rule(GAIN_UPLOAD, acc(:realised))
    [NAV, CAPITAL].each { |pair| rule(pair, nil, excluded: true) }
    # Uploads of those days (the ledger never reads anything dated before go-live)
    entry("Non Deal Expense", "Audit Fees", GO_LIVE - 1, u(3))
    entry(*BANK_BALANCE, GO_LIVE - 1, u(95), cumulative: true)
    create_lps
    # Drawdown 1: 40% called on 15 Jun 2025, due 1 Jul, paid 10 Jul → 400 contributed
    capital_call("Drawdown 1", 40, Date.new(2025, 7, 1), payments: { 0 => [[Date.new(2025, 7, 10), 240]], 1 => [[Date.new(2025, 7, 10), 160]] })
    # Northwind: 400 shares at 0.75 = 300 at cost; valued 0.80 on the go-live eve → 320 (20 above cost)
    buy(:northwind, "Northwind Logistics", 400, 300, Date.new(2025, 8, 1))
    value(:northwind, GO_LIVE - 1, 0.80)
    say "Statements-only past: #{OWN_ACCOUNTS.size} own accounts, mapping rules, Drawdown 1, Northwind bought"
  end

  def rule(pair, account, excluded: false)
    FinancialStatementMappingRule.create!(fund:, entity:, entry_type: pair[0], name: pair[1], account:, excluded:)
  end

  def create_lps
    @lps = LPS.each_with_index.map do |(name, units), i|
      investor = entity.investors.find_by(investor_name: name, category: "LP") || begin
        email = "demo+lp#{Digest::MD5.hexdigest(name).first(10)}@example.com"
        investor_entity = Entity.find_by(primary_email: email) || Entity.create!(name:, entity_type: "Investor", primary_email: email)
        entity.investors.create!(investor_name: name, investor_entity:, category: "LP", primary_email: email)
      end
      commitment = insert(CapitalCommitment, entity_id: entity.id, fund_id: fund.id, investor_id: investor.id, investor_name: name,
                                             folio_id: "LS-#{fund.id}-#{i + 1}", unit_type: "A", folio_currency: "INR",
                                             commitment_date: Date.new(2024, 4, 1), committed_amount_cents: u(units),
                                             orig_committed_amount_cents: u(units), folio_committed_amount_cents: u(units),
                                             orig_folio_committed_amount_cents: u(units), percentage: units / 10.0, onboarding_completed: true)
      { commitment:, investor:, units:, called: 0, collected: 0, distributed: 0 }
    end
  end

  # A call of pct% of every commitment, due on `due`. fees: { lp index => [[fee name, units]] } (Other Fees, charged on
  # top, kept as CapHive keeps them: other_fee + its audit rows). payments: { lp index => [[date, units]] }
  def capital_call(name, pct, due, payments:, fees: {})
    called_total = u(pct * 10)
    call = insert(CapitalCall, entity_id: entity.id, fund_id: fund.id, name:, call_date: due - 14, due_date: due, percentage_called: pct,
                               call_basis: "Percentage of Commitment", approved: true, approved_by_user_id: @approver.id, manual_generation: true,
                               call_amount_cents: called_total, amount_to_be_called_cents: called_total)
    collected_total = 0
    other_total = 0
    @lps.each_with_index do |lp, i|
      called = u(lp[:units] * pct / 100.0)
      lp_fees = fees.fetch(i, [])
      other = lp_fees.sum { |_n, units| u(units) }
      audit = lp_fees.map { |fee_name, units| [[fee_name, due.iso8601, u(units).to_f]] }
      paid_rows = payments.fetch(i, [])
      paid = paid_rows.sum { |_d, units| u(units) }
      remittance = insert(CapitalRemittance, entity_id: entity.id, fund_id: fund.id, capital_call_id: call.id, investor_id: lp[:investor].id,
                                             capital_commitment_id: lp[:commitment].id, investor_name: lp[:investor].investor_name,
                                             folio_id: lp[:commitment].folio_id, status: paid >= called + other ? "Paid" : "Pending", verified: true,
                                             call_amount_cents: called, other_fee_cents: other, collected_amount_cents: paid,
                                             folio_call_amount_cents: called, folio_other_fee_cents: other, folio_collected_amount_cents: paid,
                                             committed_amount_cents: lp[:commitment].committed_amount_cents,
                                             folio_committed_amount_cents: lp[:commitment].committed_amount_cents, percentage: pct,
                                             remittance_date: due - 14, payment_date: paid_rows.last&.first, call_basis: "Percentage of Commitment",
                                             json_fields: audit.any? ? { "other_fees_audit" => audit } : {})
      paid_rows.each { |date, units| remittance_payment(remittance, lp, u(units), date) }
      lp[:called] += called
      collected_total += paid
      other_total += other
      (@remittances ||= {})[[name, i]] = remittance
    end
    # The call's totals as CapHive's own remittance roll-up keeps them: the Other Fees too, or the call page hides them and
    # shows a negative Due Amount (call − collected, with the fees collected on top)
    call.update_columns(collected_amount_cents: collected_total, other_fee_cents: other_total)
    call
  end

  def remittance_payment(remittance, lp, cents, date)
    insert(CapitalRemittancePayment, entity_id: entity.id, fund_id: fund.id, capital_remittance_id: remittance.id, investor_id: lp[:investor].id,
                                     amount_cents: cents, folio_amount_cents: cents, payment_date: date, reference_no: "LS-#{remittance.id}-#{date.iso8601}")
    lp[:collected] += cents
  end

  # A later payment against an existing remittance (the rollups follow)
  def late_payment(call_name, lp_index, date, units)
    remittance = @remittances.fetch([call_name, lp_index])
    remittance_payment(remittance, @lps[lp_index], u(units), date)
    remittance.update_columns(collected_amount_cents: remittance.collected_amount_cents + u(units),
                              folio_collected_amount_cents: remittance.folio_collected_amount_cents + u(units), status: "Paid", payment_date: date)
    CapitalCall.where(id: remittance.capital_call_id).update_all(["collected_amount_cents = collected_amount_cents + ?", u(units)])
  end

  # Completed payments; rows: per LP { gross:, tax:, carry:, reinvest: } in units; json: custom fields on every payment
  def distribution(title, date, rows, json: {})
    gross_total = rows.sum { |r| u(r[:gross]) }
    dist = insert(CapitalDistribution, entity_id: entity.id, fund_id: fund.id, title:, distribution_date: date, gross_amount_cents: gross_total,
                                       distribution_amount_cents: gross_total, completed_distribution_amount_cents: gross_total, completed: true,
                                       approved: true, approved_by_user_id: @approver.id, manual_generation: true)
    net_total = 0
    reinvest_total = 0
    # The custom fields (Distribution Type) show on each payment's page only when the form type has the field
    form_type_id = json.any? ? custom_fields_form_type(CapitalDistributionPayment, json.keys).id : nil
    @lps.each_with_index do |lp, i|
      r = rows[i]
      gross, tax, carry, reinvest = [r[:gross], r.fetch(:tax, 0), r.fetch(:carry, 0), r.fetch(:reinvest, 0)].map { |v| u(v) }
      net_total += gross - tax - carry - reinvest
      reinvest_total += reinvest
      fields = json.dup
      # Every amount kept back is a fee row, kept as CapHive keeps them (CapitalDistributionFees): [name, date, cents, type]
      # in ae_audit — the payment page lists them under Other Account Entries — plus the *_with_fees totals below
      audit = []
      audit << [["TDS", date.iso8601, tax.to_f, "Tax"]] if tax.positive?
      audit << [["Carry Paid in distribution", date.iso8601, carry.to_f, "Expense"]] if carry.positive?
      audit << [["Reinvested in the fund", date.iso8601, reinvest.to_f, "Reinvestment"]] if reinvest.positive?
      fields["ae_audit"] = audit if audit.any?
      insert(CapitalDistributionPayment, entity_id: entity.id, fund_id: fund.id, capital_distribution_id: dist.id, investor_id: lp[:investor].id,
                                         capital_commitment_id: lp[:commitment].id, investor_name: lp[:investor].investor_name,
                                         folio_id: lp[:commitment].folio_id, payment_date: date, completed: true, percentage: lp[:units] / 10.0,
                                         gross_payable_cents: gross, income_cents: gross, folio_amount_cents: gross, tax_with_fees_cents: tax,
                                         expense_with_fees_cents: carry, reinvestment_with_fees_cents: reinvest,
                                         # As CapitalDistributionFees works them out: net income after tax and expenses;
                                         # every fee row's effect on the net
                                         income_with_fees_cents: gross - tax - carry, net_of_account_entries_cents: -(tax + carry + reinvest),
                                         net_payable_cents: gross - tax - carry - reinvest, json_fields: fields, form_type_id:)
      lp[:distributed] += gross
    end
    # The distribution's totals as CapHive's payment roll-ups keep them (CapitalDistributionPayment counter_culture): Net
    # Distribution is the net paid, not the gross; income and reinvestment add up the payments
    dist.update_columns(distribution_amount_cents: net_total, completed_distribution_amount_cents: net_total, income_cents: gross_total,
                        reinvestment_cents: reinvest_total)
    dist
  end

  # The entity's form type for a record class, with a field for each key. A custom field's value is shown on the
  # record's page (display_custom_fields) only when its form type lists the field — without this the split's figure
  # (the exit cost, the Return of capital tag) is in the data but on no screen, and the ledger can't be ticked to it
  def custom_fields_form_type(klass, keys)
    form_type = entity.form_types.where(name: klass.name).last || FormType.create!(entity:, name: klass.name)
    keys.each do |key|
      label, field_type, options = CUSTOM_FIELDS.fetch(key)
      form_type.form_custom_fields.find_or_create_by!(name: key) do |field|
        field.label = label
        field.field_type = field_type
        field.meta_data = options
      end
    end
    form_type
  end

  # Holdings: key => [portfolio company, instrument, the buy, shares held]
  def holdings = (@holdings ||= {})

  # A buy through the app's own service, on the fund's own instrument (valuations are per company + instrument)
  def buy(key, company, shares, units, date, instrument: "Equity")
    pc, instrument = WithValidationRules.skip do
      EvergreenDemoPortfolio.buy(fund, name: company, shares:, bought_on: date, cost_cents: u(units), notes: "Ledger showcase",
                                       instrument_name: "#{company} #{instrument} · #{fund.name}")
    end
    pi = PortfolioInvestment.where(fund_id: fund.id, investment_instrument_id: instrument.id).order(:id).last
    holdings[key] = [pc, instrument, pi, shares]
  end

  # A sale through the app's own service; cost of sold FIFO. json: custom fields on the sale (e.g. the exit cost)
  def sell(key, shares, units, date, json: {})
    pc, instrument, buy_pi, held = holdings.fetch(key)
    pi = PortfolioInvestment.new(entity:, fund:, portfolio_company: pc, investment_instrument: instrument, investment_date: date, quantity: -shares,
                                 ex_expenses_base_amount_cents: u(units), category: "Unlisted", sub_category: "Equity", notes: "Ledger showcase",
                                 created_by_import: true)
    result = WithValidationRules.skip { PortfolioInvestmentCreate.call(portfolio_investment: pi) }
    raise "Sale: #{pi.errors.full_messages.to_sentence.presence || result[:errors]}" unless result.success?

    # The exit cost is a custom field: the sale's page lists it only when the form type has the field (as an admin adds it)
    pi.update_columns(json_fields: (pi.json_fields || {}).merge(json), form_type_id: custom_fields_form_type(PortfolioInvestment, json.keys).id) if json.any?
    holdings[key] = [pc, instrument, buy_pi, held - shares]
    pi
  end

  def value(key, date, per_share)
    pc, instrument, _pi, held = holdings.fetch(key)
    EvergreenDemoPortfolio.value(fund, pc, instrument, date:, per_share_cents: u(per_share), shares: held)
  end

  ### 2. Setup wizard #############################################################################

  def setup_wizard
    # Step 1 — Accounts: the Indian AIF template; the fund's own names are skipped
    template = FundLedgerChartBuilder.apply_template(fund:, key: "indian_aif")
    @results["setup"]["template"] = template
    say "Step 1: template — #{template[:created]} created, #{template[:skipped]} skipped, #{template[:system_accounts_set]} system accounts set"
    trim_template
    # The refused Switch on: everything still missing, as the Overview's "Before you can switch on" lists it
    attempt_switch_on("Switch on right after step 1")

    # Step 2 — System accounts: the suggestions, then Bank changed to the fund's own account and renamed
    check = FundLedgerSwitchCheck.new(fund)
    suggestions = FundLedgerSystemAccountSuggester.new(fund, FinancialStatementAccount.where(fund_id: fund.id).to_a,
                                                       check.system_accounts.transform_values(&:account)).call(check.required_kinds)
    @results["setup"]["suggestions"] = suggestions.transform_values { |account, reason| [account&.name, reason] }
    # X1: a system account on an account of the wrong type is refused (the model's own check)
    wrong = FundLedgerSystemAccount.find_by!(fund_id: fund.id, kind: "bank")
    wrong.account = acc(:professional)
    refused("System account on an expense account", wrong.errors.full_messages.to_sentence) unless wrong.valid?
    # Change: Bank → the fund's own Cash at bank (step 2's account pick)
    FundLedgerSystemAccount.find_by!(fund_id: fund.id, kind: "bank").update!(account: acc(:cash))
    # Rename (System accounts card): same account, the bank's real name
    acc(:cash).update!(name: BANK_NAME)
    @renamed = true
    @accounts.delete(:cash)
    # The template's own "Bank" is now spare, but Mapping › Delete account refuses it while the template's expense and
    # income accounts still settle against it
    template_bank = FinancialStatementAccount.find_by!(fund_id: fund.id, name: NAMES[:template_bank])
    template_bank.layout_rows.destroy_all
    refused("Delete the template's Bank while accounts still pay from it", template_bank.errors.full_messages.to_sentence) unless template_bank.destroy
    say "Step 2: system accounts — Bank changed to Cash at bank, renamed #{BANK_NAME}"

    # Accounts added by hand (Mapping › Add account) for the splits
    placement = FinancialStatementSetup.new(fund)
    ADDED_ACCOUNTS.each do |_key, name, type|
      account = FinancialStatementAccount.create!(fund:, entity_id: entity.id, name:, account_type: type)
      placement.place_account(account)
    end
    # The template's fee / expense / income names get their uploads' mapping rules
    RULES.each { |type, name, key| rule([type, name], acc(key)) unless FinancialStatementMappingRule.exists?(fund_id: fund.id, entry_type: type, name:) }

    # X6: an offset account must be an asset or liability
    bad = FundLedgerAccountSetting.new(fund:, entity_id: entity.id, account: acc(:exit_costs), settles_against_account_id: acc(:mgmt_fee).id)
    refused("Offset account that is an expense", bad.errors.full_messages.to_sentence) unless bad.valid?
    # Step 3 — Offset accounts: every row that is paid from the bank now points at the fund's own bank (the template's
    # rows pointed at the template Bank), the fund's own expense / income accounts get theirs; owed rows keep the payable
    repoint = FundLedgerAccountSetting.where(fund_id: fund.id, settles_against_account_id: template_bank.id)
                                      .includes(:account).to_h { |row| [row.account, system("bank")] }
    offsets(repoint.merge(acc(:professional) => system("bank"), acc(:interest) => system("bank"), acc(:exit_costs) => system("bank")))
    # Now spare: off the statements and deleted
    template_bank.reload.destroy!
    # Mapping › Edit › Ledger box: tax types on the fund's own income / gain accounts; the bank's export shows charges
    # as negatives, so Bank and custody charges flips the sign
    tax_type(acc(:interest), "interest")
    tax_type(acc(:realised), "ltcg")
    acc(:bank_charges).update!(flip_sign: true)
    say "Step 3: offset accounts set; tax types Interest / LTCG; Bank and custody charges flips the sign"

    # Step 4 — Start date & bank: the ledger start date (a mid-year date refused first), fees part of capital, bank skipped
    setting = FundLedgerSetting.find_or_initialize_by(fund_id: fund.id) { |s| s.entity_id = entity.id }
    setting.assign_attributes(go_live_date: Date.new(2026, 10, 1), drawdown_fee_treatment: "capital")
    refused("Ledger start date in the middle of the financial year", setting.errors.full_messages.to_sentence) unless setting.valid?
    setting.update!(go_live_date: GO_LIVE, drawdown_fee_treatment: "capital")
    # The journals read the start date through fund.fund_ledger_setting: drop any cached (empty) association
    fund.reload
    say "Step 4: ledger start date #{I18n.l(GO_LIVE)}"

    # Step 5 — Opening balance: the audited Balance Sheet on 31 Mar 2026, sent for approval, approvers reminded
    opening = draft_journal("opening", GO_LIVE - 1, "Audited Balance Sheet at #{I18n.l(GO_LIVE - 1, locale: :en)}",
                            [[system("bank"), 95], [system("investments_cost"), 300], [system("fv_adjustment"), 20],
                             [acc(:accrued), 5], [system("contributions"), 400], [acc(:retained), 10]])
    submit(opening)
    FundLedgerNotices.journal_submitted(opening, @maker)
    attempt_switch_on("Switch on while the opening balance waits for approval")
    # X10: the preparer can't approve
    ApprovalMakerCache.reset
    own = FundLedgerJournalAction.approve(opening.reload, user: @maker)
    refused("The preparer approves the opening balance", own.error) unless own.ok?
    approve(opening)
    note_journal("opening", opening)
    say "Step 5: opening balance ##{opening.id} sent, reminded, approved by #{@approver.email}"

    # Step 6 — Review & switch on: the two conflicts fixed the Overview's way, then Switch on
    attempt_switch_on("Switch on with the two mapping conflicts")
    resolve_conflicts
    result = FundLedgerSwitch.call(fund:, user: @maker, on: true)
    raise "Ledger not switched on: #{Array(result[:blockers]).to_sentence}" unless result.success?

    # E13: a second click changes nothing (no second alert)
    FundLedgerSwitch.call(fund:, user: @maker, on: true)
    say "Step 6: ledger switched on"
  end

  # Template accounts the story never uses: off the statements and deleted
  def trim_template
    FinancialStatementAccount.where(fund_id: fund.id, name: UNUSED).find_each do |account|
      FundLedgerAccountSetting.where(financial_statement_account_id: account.id).delete_all
      account.layout_rows.destroy_all
      account.destroy!
    end
  end

  def attempt_switch_on(path)
    result = FundLedgerSwitch.call(fund:, user: @maker, on: true)
    raise "Switch on was expected to be refused (#{path})" if result.success?

    refused(path, Array(result[:blockers]).to_sentence)
  end

  # As the wizard's step 3 saves each row
  def offsets(pairs)
    pairs.each do |account, target|
      row = FundLedgerAccountSetting.find_or_initialize_by(financial_statement_account_id: account.id) do |r|
        r.fund = fund
        r.entity_id = entity.id
      end
      row.update!(settles_against_account_id: target.id)
    end
  end

  def tax_type(account, type)
    row = FundLedgerAccountSetting.find_or_initialize_by(financial_statement_account_id: account.id) do |r|
      r.fund = fund
      r.entity_id = entity.id
    end
    row.update!(tax_type: type)
  end

  # The Overview's conflict buttons (FundLedgerSettingsController#resolve_conflict): the uploaded bank balance becomes the
  # bank statement balance; the uploaded gains are excluded
  def resolve_conflicts
    conflicts = FundLedgerSwitchCheck.new(fund).conflicts
    @results["setup"]["conflicts"] = conflicts.pluck(:why)
    conflicts.each do |conflict|
      rule = conflict[:rule]
      ActiveRecord::Base.transaction do
        ledger_setting.update!(bank_statement_entry_type: rule.entry_type, bank_statement_entry_name: rule.name) if conflict[:bank]
        rule.update!(excluded: true, financial_statement_account_id: nil)
      end
      say "  conflict fixed: #{rule.key_label} → #{conflict[:bank] ? 'Use as bank statement balance' : 'Exclude'}"
    end
  end

  ### 3. Q1 FY27 — locked with a reason ###########################################################

  def quarter_one
    from, to = PERIODS["q1"]
    # The opening accruals paid (Quick fill "Bill paid from the bank")
    approved_journal("accrued_paid", "payment", Date.new(2026, 4, 20), "Opening accrued expenses paid",
                     [[acc(:accrued), -5], [system("bank"), -5]])
    # Drawdown 2: 10% (100), due 15 Apr, with Other Fees — stamp duty on both LPs and Coastal's default interest.
    # Banyan pays all 60.06; Coastal pays 30 of its 40.24 (the rest arrives in July)
    capital_call("Drawdown 2", 10, Date.new(2026, 4, 15),
                 fees: { 0 => [["Stamp Duty", 0.06]], 1 => [["Stamp Duty", 0.04], ["Default Interest", 0.20]] },
                 payments: { 0 => [[Date.new(2026, 4, 25), 60.06]], 1 => [[Date.new(2026, 4, 30), 30]] })
    # Aurora Fintech: 80 CCPS at 1.00 (converted to equity in September)
    buy(:aurora, "Aurora Fintech", 80, 80, Date.new(2026, 5, 10), instrument: "CCPS")
    # Half of Northwind sold for 175 (cost 150 → gain 25); the broker kept a 2.00 exit cost, recorded on the sale
    @sale = sell(:northwind, 200, 175, Date.new(2026, 5, 20), json: { "exit_cost" => "2,00,000" })
    # Distribution 1 (gross 50): TDS 2, carry 1 kept back for the manager, Coastal reinvests 5 → 42 paid out
    distribution("Distribution 1", Date.new(2026, 6, 5), [{ gross: 30, tax: 1.2, carry: 0.6 }, { gross: 20, tax: 0.8, carry: 0.4, reinvest: 5 }])
    # The splits (Overview › Posting rules › Split)
    split("call_other_fees", "fee", "Default Interest", acc(:interest))
    split("distribution_deductions", "fee", "Carry Paid in distribution", acc(:carry))
    split("sale_bank", "amount", "exit_cost", acc(:exit_costs))
    split("distribution_gross", "category", "distribution_type", acc(:return_of_capital), value: "Return of capital")
    # Quarter-end uploads: the manager's fee and GST (owed), audit fee (paid), bank charges (negative in the bank's export), interest
    entry("Fees", "Management Fee", to, u(5))
    entry("Fees", "GST on Mgmt Fee", to, u(0.9))
    entry("Non Deal Expense", "Audit Fees", to, u(1.5))
    entry("Non Deal Expense", "Bank Charges", to, -u(0.05))
    entry("Income", "Interest", to, u(1.2))
    # Quarter-end valuations: Northwind 200 at 0.825 (165), Aurora CCPS at cost
    value(:northwind, to, 0.825)
    value(:aurora, to, 1.0)

    # HDFC's statement shows 0.10 less: June bank charges whose advice hasn't arrived
    period_statements("q1", bank_short: 0.10)
    # Switch off and on while Q1 is still a draft (the regenerated draft is the one locked below)
    statement = switch_off_and_on
    # Lock refused without a reason, then locked with one; the audit support is filed (its job runs inline)
    begin
      FinancialStatementLock.call(statement.reload, user: @approver)
    rescue FinancialStatementLock::Refused => e
      refused("Lock with a bank reconciliation warning and no reason", e.message)
    end
    reason = "HDFC debited Rs 10,000 of June bank charges on 30 Jun; the advice is awaited and will be booked in Q2"
    FinancialStatementLock.call(statement.reload, user: @approver, reason:)
    note_statement("q1", statement)
    say "Q1 FY27 #{from} – #{to}: locked with a reason"
  end

  def split(part, basis, name, account, value: nil)
    FundLedgerSplit.create!(fund:, entity_id: entity.id, part:, basis:, name:, value:, account:)
  end

  # The accounting run, the tie-out uploads (bank statement, NAV, each LP's capital) and Generate for one period
  def period_statements(key, bank_short: 0, bank_statement: true)
    from, to = PERIODS.fetch(key)
    accounting_run(from, to, locked: false)
    tie_outs(from, to, bank_short:, bank_statement:)
    statement = generate(from, to)
    note_statement(key, statement)
    statement
  end

  # Figures taken from the ledger itself, so the NAV and capital tie-outs agree; the bank statement is the ledger's bank
  # less `bank_short` (none in October: its statement hasn't been uploaded yet)
  def tie_outs(from, to, bank_short:, bank_statement:)
    figures = FinancialStatementCalculator.call(fund:, start_date: from, end_date: to).figures
    bank = figures.dig(system("bank").id, "balance").to_d
    entry(*BANK_BALANCE, to, bank - u(bank_short), cumulative: true) if bank_statement
    capital = FinancialStatementCalculator.capital_total(figures, FinancialStatementCalculator.saved_mapping(fund).accounts, "balance")
    entry(*NAV, to, capital, cumulative: true)
    remaining = capital
    @lps.each_with_index do |lp, i|
      share = i == @lps.size - 1 ? remaining : (capital * lp[:units] / 1000).round
      remaining -= share
      AccountEntry.create!(entity_id: entity.id, fund:, capital_commitment_id: lp[:commitment].id, investor_id: lp[:investor].id,
                           folio_id: lp[:commitment].folio_id, entry_type: CAPITAL[0], name: CAPITAL[1], reporting_date: to,
                           amount_cents: share, cumulative: true, notes: "fund_ledger:showcase_fund")
    end
  end

  # The period's figures by account name (units), checks, state and ids, for the doc
  def note_statement(key, statement)
    statement.reload
    names = FinancialStatementAccount.where(fund_id: fund.id).pluck(:id, :name).to_h
    @results["periods"][key] = {
      "id" => statement.id, "label" => statement.period_label, "state" => statement.state, "status" => statement.status,
      "lock_reason" => statement.lock_reason, "unmapped" => statement.unmapped_count,
      "checks" => statement.checks_list.map { |c| c.slice("key", "status", "note", "diff", "bank", "statement") },
      "figures" => statement.figures.to_h.filter_map do |id, f|
        name = names[id.to_i]
        next unless name

        [name, f.to_h.slice("opening", "period", "balance").transform_values { |v| (v.to_d / UNIT).round(4).to_f }]
      end.to_h
    }
  end

  ### 4. Q2 FY27 — locked clean ###################################################################

  def quarter_two
    from, to = PERIODS["q2"]
    # X11: a journal dated in locked Q1 can't be approved (tried, then undone)
    rolled_back do
      late = submit_quietly(draft_journal("payment", Date.new(2026, 6, 25), "Courier charges paid in June", [[acc(:professional), 0.02], [system("bank"), -0.02]]))
      ApprovalMakerCache.reset
      result = FundLedgerJournalAction.approve(late.reload, user: @approver)
      refused("Approve a journal dated inside locked Q1", result.error) unless result.ok?
    end
    # Coastal's remaining 10.24 of Drawdown 2 arrives in July (owed at 30 Jun, so in Drawdown receivable then)
    late_payment("Drawdown 2", 1, Date.new(2026, 7, 5), 10.24)
    # Q1's fee paid to the manager (Quick fill "Management fee paid"), with the invoice attached
    fee = approved_journal("fee_paid", "payment", Date.new(2026, 7, 10), "Management fee paid",
                           [[system("fee_payable"), -5.9], [system("bank"), -5.9]])
    attach_invoice(fee)
    # The TDS deposit and the carry payment come from the accountant's Excel (one journal in it is refused whole)
    import_journals
    # Stamp duty collected with Drawdown 2 paid onward (Quick fill "Other fees paid onward")
    approved_journal("stamp_duty_paid", "payment", Date.new(2026, 7, 15), "Stamp duty paid onward",
                     [[system("other_fees"), -0.1], [system("bank"), -0.1]])
    # A legal fee booked as 3.00 instead of 0.30: reversed (an approved journal is never edited), then entered again
    wrong = approved_journal("legal_wrong", "payment", Date.new(2026, 7, 20), "Legal opinion fee paid",
                             [[acc(:professional), 3], [system("bank"), -3]])
    reversal = FundLedgerJournalAction.reverse(wrong, user: @maker, date: Date.new(2026, 7, 25))
    raise "Reversal not created: #{reversal.error}" unless reversal.ok?

    approve(submit(reversal.journal))
    note_journal("legal_reversal", reversal.journal)
    approved_journal("legal_right", "payment", Date.new(2026, 7, 25), "Legal opinion fee paid (corrected)",
                     [[acc(:professional), 0.3], [system("bank"), -0.3]])
    # Distribution 2: a return of capital (20), marked by its Distribution Type field — split to Return of capital
    distribution("Distribution 2", Date.new(2026, 8, 15), [{ gross: 12 }, { gross: 8 }], json: { "distribution_type" => "Return of capital" })
    # Aurora's CCPS converted into 80 equity shares on 1 Sep: the ledger posts nothing (cost carries over). Only with
    # WITH_CONVERSION=1: today a conversion makes AggregatePortfolioInvestment#as_of report the CCPS holding's cost as 0 for
    # dates BEFORE the conversion (quantity 80, cost 0 on 30 Jun), so locked Q1's fair value adjustment recomputes 15 → 95
    # and Q2's continuity check fails — an app bug outside the ledger, see docs/operations/fund_ledger_showcase_fund.md
    convert_aurora(Date.new(2026, 9, 1)) if @with_conversion
    # Quarter-end uploads (the June bank charges are booked now, as the Q1 lock reason said)
    entry("Fees", "Management Fee", to, u(5))
    entry("Fees", "GST on Mgmt Fee", to, u(0.9))
    entry("Non Deal Expense", "Audit Fees", to, u(1.5))
    entry("Non Deal Expense", "Bank Charges", to, -u(0.1))
    entry("Income", "Interest", to, u(1.3))
    value(:northwind, to, 0.85)
    value(@with_conversion ? :aurora_equity : :aurora, to, 1.1)

    statement = period_statements("q2")
    FinancialStatementLock.call(statement.reload, user: @approver)
    note_statement("q2", statement)
    say "Q2 FY27 #{from} – #{to}: locked"
  end

  # Submitted without the approvers' alert (used inside rolled-back refusal paths only)
  def submit_quietly(journal)
    result = FundLedgerJournalAction.submit(journal.reload, user: @maker, notify: false)
    raise "Journal ##{journal.id} not submitted: #{result.error}" unless result.ok?

    journal
  end

  def attach_invoice(journal)
    path = Rails.root.join("tmp/fund_ledger_showcase/invoice_q1_fy27.pdf")
    FileUtils.mkdir_p(path.dirname)
    File.binwrite(path, simple_pdf(["Golden Capital Advisors - Tax invoice GCA/FY27/014", "Management fee Q1 FY27 (Apr-Jun 2026)",
                                    "Fee Rs 5,00,000 + GST 18% Rs 90,000 = Rs 5,90,000", "Billed to: #{fund.name}"]))
    Document.create!(entity:, owner: journal, name: "Management fee invoice Q1 FY27", user: @maker, file: File.open(path))
  end

  # The accountant's file: TDS deposited and carry paid (both fine), and one whose lines don't balance (refused whole).
  # Uploaded by the maker, approved by the approver; the same file uploaded again is refused row by row
  def import_journals
    rows = [
      ["J-TDS-Q1", Date.new(2026, 7, 7), "Payment", "TDS on Distribution 1 deposited", NAMES[:tds], 200_000, nil],
      ["J-TDS-Q1", Date.new(2026, 7, 7), "Payment", "TDS on Distribution 1 deposited", BANK_NAME.downcase, nil, 200_000],
      ["J-CARRY-Q1", Date.new(2026, 7, 12), "Payment", "Carry paid to the GP", NAMES[:carry], 100_000, nil],
      ["J-CARRY-Q1", Date.new(2026, 7, 12), "Payment", "Carry paid to the GP", BANK_NAME, nil, 100_000],
      ["J-COURIER", Date.new(2026, 7, 14), "Payment", "Courier charges paid", "Professional fees", 2_000, nil],
      ["J-COURIER", Date.new(2026, 7, 14), "Payment", "Courier charges paid", BANK_NAME, nil, 1_999.70]
    ]
    first = upload_journals("Accountant journals July 2026", rows)
    imported = FundLedgerJournal.where(fund_id: fund.id, import_upload_id: first.id).order(:id).to_a
    @results["setup"]["import"] = { "upload_id" => first.id, "rows" => first.total_rows_count, "failed" => first.failed_row_count,
                                    "imported" => imported.map(&:import_ref), "row_messages" => import_messages(first) }
    # H27: the uploader is the preparer
    ApprovalMakerCache.reset
    own = FundLedgerJournalAction.approve(imported.first.reload, user: @maker)
    refused("The uploader approves an imported journal", own.error) unless own.ok?
    imported.each do |journal|
      approve(journal)
      note_journal(journal.import_ref, journal)
    end
    # E75: the same file again — every Journal Ref already imported
    again = upload_journals("Accountant journals July 2026 (uploaded again)", rows)
    @results["setup"]["import_again"] = { "upload_id" => again.id, "rows" => again.total_rows_count, "failed" => again.failed_row_count,
                                          "row_messages" => import_messages(again) }
    refused("The same journal file uploaded twice", import_messages(again).values.flatten.first)
    say "Q2: journals imported from Excel (#{imported.size} of 3; the unbalanced one refused whole; the re-upload refused)"
  end

  def upload_journals(name, rows)
    path = Rails.root.join("tmp/fund_ledger_showcase/#{name.parameterize}.xlsx")
    FileUtils.mkdir_p(path.dirname)
    package = Axlsx::Package.new
    package.workbook.add_worksheet(name: "Journals") do |sheet|
      sheet.add_row ["Journal Ref*", "Date*", "Kind*", "Description*", "Account*", "Debit", "Credit"]
      rows.each { |row| sheet.add_row row }
    end
    package.serialize(path.to_s)
    ApprovalMakerCache.reset
    # The upload's own after-commit job is scheduled (2 s wait), which the inline adapter can't do: collect it, run it now
    upload = with_adapter(:test) do
      ImportUpload.create!(entity:, owner: fund, import_type: "FundLedgerJournal", name:, user_id: @maker.id, import_file: File.open(path))
    end
    ImportUploadJob.perform_now(upload.id)
    upload.reload
  end

  # { Journal Ref => [status texts] } from the upload's Results file
  def import_messages(upload)
    return {} unless upload.import_results

    path = Rails.root.join("tmp/fund_ledger_showcase/results_#{upload.id}.xlsx")
    File.binwrite(path, upload.import_results.open(&:read))
    sheet = Roo::Spreadsheet.open(path.to_s)
    status_col = sheet.row(1).compact.size
    ((sheet.first_row + 1)..sheet.last_row).map { |r| sheet.row(r) }.group_by(&:first).transform_values { |list| list.map { |r| r[status_col].to_s } }
  end

  def with_adapter(adapter)
    previous = ActiveJob::Base.queue_adapter
    ActiveJob::Base.queue_adapter = adapter
    yield
  ensure
    ActiveJob::Base.queue_adapter = previous
  end

  # The app's StockConverter: the CCPS holding's shares move to a new equity instrument at the same cost
  def convert_aurora(date)
    pc, ccps, buy_pi, held = holdings.fetch(:aurora)
    equity = EvergreenDemoPortfolio.instrument(fund, pc, name: "Aurora Fintech Equity · #{fund.name}")
    conversion = StockConversion.new(entity:, fund:, from_portfolio_investment: buy_pi, from_instrument: ccps, to_instrument: equity,
                                     from_quantity: held, to_quantity: held, conversion_date: date, notes: "CCPS converted to equity")
    result = WithValidationRules.skip { StockConverter.call(stock_conversion: conversion) }
    raise "Stock conversion: #{conversion.errors.full_messages.to_sentence.presence || result[:errors]}" unless result.success?

    holdings[:aurora] = [pc, ccps, buy_pi, 0]
    holdings[:aurora_equity] = [pc, equity, conversion.reload.to_portfolio_investment, held]
  end

  ### 5. October 2026 — the open period ###########################################################

  def october
    from, to = PERIODS["oct"]
    # Northwind pays a 1.50 dividend (a portfolio cashflow the ledger doesn't read) — entered as a journal too
    pc, instrument, buy_pi, = holdings.fetch(:northwind)
    insert(PortfolioCashflow, entity_id: entity.id, fund_id: fund.id, portfolio_company_id: pc.id,
                              aggregate_portfolio_investment_id: buy_pi.aggregate_portfolio_investment_id, investment_instrument_id: instrument.id,
                              amount_cents: u(1.5), payment_date: Date.new(2026, 10, 12), tag: "Actual")
    approved_journal("dividend", "adjustment", Date.new(2026, 10, 12), "Dividend received from Northwind Logistics",
                     [[system("bank"), 1.5], [acc(:dividend), 1.5]])
    # A new holding, not valued yet at the month end
    buy(:saffron, "Saffron Foods", 30, 30, Date.new(2026, 10, 20))
    # Q2's fee paid: waiting for the approver
    waiting = submit(draft_journal("payment", Date.new(2026, 10, 10), "Management fee paid", [[system("fee_payable"), -5.9], [system("bank"), -5.9]]))
    note_journal("fee_waiting", waiting)
    # A legal fee accrued: still a draft
    note_journal("legal_draft", draft_journal("adjustment", to, "Legal fees accrued for October", [[acc(:professional), 0.4], [acc(:accrued), 0.4]]))
    # Courier charges from the wrong account: rejected with a reason (back to draft)
    courier = submit(draft_journal("payment", Date.new(2026, 10, 15), "Courier charges paid", [[acc(:professional), 0.02], [system("bank"), -0.02]]))
    ApprovalMakerCache.reset
    rejected = FundLedgerJournalAction.reject(courier.reload, user: @approver, reason: "Paid from the operating account, not HDFC 0123")
    raise "Not rejected: #{rejected.error}" unless rejected.ok?

    note_journal("courier_rejected", courier)
    @results["journals"]["courier_rejected"]["rejection_reason"] = courier.reload.rejection_reason
    # No October bank statement yet: the reconciliation compares with the latest one (30 Sep)
    period_statements("oct", bank_statement: false)
    say "October #{from} – #{to}: draft statements generated"
  end

  ### 6. Refusals that need data changed first (all rolled back) ##################################

  def refusals
    q1_from, q1_to = PERIODS["q1"]
    q2_from, q2_to = PERIODS["q2"]
    oct_from, oct_to = PERIODS["oct"]
    # Journal form rules (nothing saved when refused)
    journal_refusal("Lines that don't balance", "payment", oct_to, [[system("fee_payable"), -4.72], [system("bank"), -4.42]])
    journal_refusal("A journal with one line", "payment", oct_to, [[system("bank"), -1]])
    journal_refusal("A payment dated before the ledger start date", "payment", GO_LIVE - 1, [[acc(:accrued), -1], [system("bank"), -1]])
    journal_refusal("A second opening balance", "opening", GO_LIVE - 1, [[system("bank"), 1], [acc(:retained), 1]])
    # X9: the start date can't change while the ledger is on
    setting = ledger_setting
    setting.go_live_date = Date.new(2027, 4, 1)
    refused("Change the ledger start date while the ledger is on", setting.errors.full_messages.to_sentence) unless setting.valid?
    # X8: a period across the start date can't be generated
    rolled_back do
      FinancialStatementGenerate.call(fund:, start_date: Date.new(2026, 1, 1), end_date: q1_to, user: @maker)
    rescue FinancialStatementGenerate::Refused => e
      refused("Generate 1 Jan – 30 Jun 2026 (across the ledger start date)", e.message)
    end
    # Generate on a locked period
    begin
      FinancialStatementGenerate.call(fund:, start_date: q1_from, end_date: q1_to, user: @maker)
    rescue FinancialStatementGenerate::Refused => e
      refused("Regenerate locked Q1", e.message)
    end
    # E86: a Q1 collection corrected after Q1 was locked → Q2's continuity check fails
    rolled_back do
      CapitalRemittancePayment.where(fund_id: fund.id, payment_date: Date.new(2026, 4, 30)).update_all(amount_cents: u(29))
      check = calc_check(q2_from, q2_to, "continuity")
      refused("Q2 after a Q1 collection is corrected (30 → 29)", "Continuity #{check['status']}: #{check['note']}")
    end
    # E48: no bank statement balance set up → the reconciliation is skipped
    rolled_back do
      ledger_setting.update_columns(bank_statement_entry_type: nil, bank_statement_entry_name: nil)
      check = calc_check(q1_from, q1_to, "cash")
      refused("Bank reconciliation with no bank statement balance set up", "#{check['status']}: #{check['note']}")
    end
    # E84: money kept back from a distribution that no Expense fee or split explains
    rolled_back do
      # The carry no longer recorded as an Expense fee: the 1.00 kept back is explained by nothing
      CapitalDistributionPayment.where(fund_id: fund.id, payment_date: Date.new(2026, 6, 5)).find_each do |payment|
        payment.update_columns(expense_with_fees_cents: 0, json_fields: payment.json_fields.except("ae_audit"))
      end
      refused("Money kept back from a distribution that no fee or split explains", warning_note(q1_from, q1_to, "fl_unexplained_deductions"))
    end
    # E83: a payment paid more than gross after tax
    rolled_back do
      CapitalDistributionPayment.where(fund_id: fund.id, payment_date: Date.new(2026, 8, 15)).limit(1)
                                .update_all(["net_payable_cents = gross_payable_cents + ?", u(0.5)])
      refused("A distribution paid more than its gross", warning_note(q2_from, q2_to, "fl_negative_deductions"))
    end
    # E82: a split asking for more than its line has
    rolled_back do
      CapitalDistributionPayment.where(fund_id: fund.id, payment_date: Date.new(2026, 6, 5)).find_each do |payment|
        payment.update_columns(json_fields: payment.json_fields.merge("tds_field" => "5,00,000"))
      end
      split("distribution_deductions", "amount", "tds_field", system("tds_payable"))
      refused("A split bigger than its line", warning_note(q1_from, q1_to, "fl_split_misfit"))
    end
    # E63 / X17: an uploaded entry on an account with no offset account — single-sided, the Balance check fails
    rolled_back do
      FundLedgerAccountSetting.where(financial_statement_account_id: acc(:professional).id).update_all(settles_against_account_id: nil)
      entry("Non Deal Expense", "Audit Fees", oct_to, u(0.5))
      check = calc_check(oct_from, oct_to, "balance")
      refused("An expense upload whose account has no offset account", "Balance #{check['status']} (difference #{check['diff']})")
    end
    # The preparer list: someone who edited a journal can't approve it either
    rolled_back do
      journal = FundLedgerJournal.find(@results["journals"]["fee_waiting"]["id"])
      ApprovalMakerCache.reset
      FundLedgerJournalAction.save(journal, { description: "Management fee paid (Q2)" }, user: @approver)
      submit_quietly(journal)
      ApprovalMakerCache.reset
      result = FundLedgerJournalAction.approve(journal.reload, user: @approver)
      refused("Approve a journal you edited", result.error) unless result.ok?
    end
    say "Refusals recorded: #{@results['refusals'].size}"
  end

  def journal_refusal(path, kind, date, lines)
    journal = FundLedgerJournal.new(fund:, entity_id: entity.id)
    result = FundLedgerJournalAction.save(journal, journal_attrs(kind, date, path, lines), user: @maker)
    refused(path, result.error) unless result.ok?
  end

  def calc_check(from, to, key)
    FinancialStatementCalculator.call(fund:, start_date: from, end_date: to).checks.find { |c| c["key"] == key } || {}
  end

  def warning_note(from, to, key)
    calc_check(from, to, key)["note"] || "(no #{key} warning)"
  end

  ### 7. Day book downloads ######################################################################

  def downloads
    from = GO_LIVE - 1
    to = PERIODS["oct"].last
    whole = { "from" => from.iso8601, "to" => to.iso8601 }
    bank = whole.merge("account_id" => system("bank").id)
    [["day_book", whole], ["bank_ledger", bank]].each do |key, filters|
      before = Document.maximum(:id).to_i
      FundLedgerDayBookDownloadJob.new.perform(fund_id: fund.id, filters:, user_id: @maker.id)
      document = Document.where("id > ?", before).order(:id).last
      @results["downloads"][key] = { "filters" => filters, "document_id" => document&.id, "name" => document&.name }
    end
    # The day book's totals for the doc (what the page shows)
    book = FundLedgerDayBookFilter.new(fund, ledger_setting, { from: from.iso8601, to: to.iso8601 })
    @results["downloads"]["counts"] = book.counts
    @results["downloads"]["totals"] = { "debits" => (book.debit_total.to_d / UNIT).to_f, "credits" => (book.credit_total.to_d / UNIT).to_f }
    say "Day book downloads filed (whole ledger, Bank's account ledger)"
  end

  ### 8. Switch off and on ########################################################################

  # Q1 as a draft: switch off → Q1 regenerated from mapped entries only (no derived figures) → switch on → regenerated
  # with the ledger. Done before any lock: once a quarter since the ledger start date is locked, Switch on is refused
  # until it is unlocked (recorded at the end by switch_on_refused_with_locks)
  def switch_off_and_on
    from, to = PERIODS["q1"]
    FundLedgerSwitch.call(fund:, user: @maker, on: false)
    off = inline_generate(from, to)
    @results["switch"]["off"] = { "checks" => off.checks_list.map { |c| c.slice("key", "status", "note", "diff") },
                                  "bank" => (off.figures.dig(system("bank").id, "balance").to_d / UNIT).to_f,
                                  "figures" => figures_by_name(off) }
    result = FundLedgerSwitch.call(fund:, user: @maker, on: true)
    raise "Ledger not switched back on: #{Array(result[:blockers]).to_sentence}" unless result.success?

    on = inline_generate(from, to)
    note_statement("q1", on)
    say "Switched off (Q1 regenerated without the ledger) and on again (regenerated with it)"
    on
  end

  # Once Q1 and Q2 are locked, switching off and on again would be refused: the switch-on check (read only) says why
  def switch_on_refused_with_locks
    refused("Switch the ledger on again after switching it off, with Q1 and Q2 locked", FundLedgerSwitchCheck.new(fund).blockers.to_sentence)
  end

  def figures_by_name(statement)
    names = FinancialStatementAccount.where(fund_id: fund.id).pluck(:id, :name).to_h
    statement.figures.to_h.filter_map do |id, f|
      [names[id.to_i], (f["balance"].to_d / UNIT).round(4).to_f] if names[id.to_i]
    end.to_h
  end

  def inline_generate(from, to)
    statement = FinancialStatementGenerate.call(fund:, start_date: from, end_date: to, user: @maker).reload
    raise "Statements #{from} – #{to} not ready: #{statement.state} (#{statement.run_error})" unless statement.state == "ready"

    statement
  end

  ### 9. Results ##################################################################################

  def results_path = RESULTS_DIR.join("#{fund.id}.json")

  def write_results
    FileUtils.mkdir_p(RESULTS_DIR)
    @results["fund"] = { "id" => fund.id, "name" => fund.name, "entity_id" => entity.id, "maker" => @maker.email, "approver" => @approver.email }
    File.write(results_path, JSON.pretty_generate(@results))
  end

  # A one-page PDF with a few lines of text (Helvetica, ASCII), for the invoice attachment
  def simple_pdf(lines)
    text = lines.each_with_index.map { |line, i| "BT /F1 12 Tf 72 #{760 - (i * 20)} Td (#{line.gsub(/[()\\]/) { |c| "\\#{c}" }}) Tj ET" }.join("\n")
    objects = ["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
               "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>",
               "<< /Length #{text.bytesize} >>\nstream\n#{text}\nendstream", "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]
    pdf = +"%PDF-1.4\n"
    offsets = objects.each_with_index.map do |body, i|
      offset = pdf.bytesize
      pdf << "#{i + 1} 0 obj\n#{body}\nendobj\n"
      offset
    end
    xref = pdf.bytesize
    pdf << "xref\n0 #{objects.size + 1}\n0000000000 65535 f \n"
    offsets.each { |o| pdf << format("%010d 00000 n \n", o) }
    pdf << "trailer\n<< /Size #{objects.size + 1} /Root 1 0 R >>\nstartxref\n#{xref}\n%%EOF\n"
  end
end

# The builder's jobs run through NowAdapter (see the class)
class FundLedgerShowcaseFund
  private

  def inline_jobs
    previous = ActiveJob::Base.queue_adapter
    ActiveJob::Base.queue_adapter = NowAdapter.new
    yield
  ensure
    ActiveJob::Base.queue_adapter = previous
  end
end
