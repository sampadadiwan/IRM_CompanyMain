# Fills one fund with realistic fund-ledger data so every accounting screen has something to show — for development
# and demos only (rake fund_ledger:seed_demo; refused in production). Dry run by default: #plan lists what #run would
# do. Everything it adds is named "Ledger demo …" so it can be told apart from the fund's own data.
#
# What #run adds (amounts in the fund's currency, scaled from the worked example in
# openspec/changes/fund-ledger-derived/business-rules.md, 1 "lakh" = 1,00,000 units):
#   1. the entity's Fund ledger permission
#   2. a starter chart (Indian AIF template for INR funds, VC/PE otherwise) — existing accounts kept
#   3. go-live = the first day of the current financial year; an approved opening balance on the day before
#   4. a demo capital call (due go-live, 95% collected two weeks later) and a distribution with 10% TDS on its income
#   5. demo fee, GST, audit-fee, bank-charge and interest entries, mapped through demo mapping rules
#   6. manual journals in every state: approved payment, waiting for approval, draft, rejected
#   7. switches the ledger on (if the switch-on checks pass; otherwise prints why) and records a bank statement balance
#      5,000 below CapHive's bank figure, so the cash check has a warning to show
# Rows for calls, payments and distributions are inserted directly (no notices, journeys or folder callbacks).
class FundLedgerDemoSeeder
  LAKH = 100_000 * 100 # cents
  DEMO_TYPE = "Ledger Demo".freeze

  attr_reader :fund, :log

  def initialize(fund, out: $stdout)
    @fund = fund
    @out = out
    @log = []
  end

  def plan
    go_live = go_live_date
    [
      "Fund #{fund.id} · #{fund.name} (#{fund.currency}) · entity #{fund.entity.name}",
      "Enable the Fund ledger permission for #{fund.entity.name}",
      "Apply the #{template_key} starter chart (accounts the fund has are kept)",
      "Go-live #{go_live}; approved opening balance on #{go_live - 1}",
      "Demo capital call due #{go_live} (100 lakh, 95 collected #{go_live + 14}) and a distribution on #{go_live + 54} (50 lakh gross#{', 2 lakh TDS' if fund.currency == 'INR'})",
      "Demo entries (#{DEMO_TYPE} …): management fee 4 + GST 0.72, audit fees 2, bank charges 0.05, interest 1.20 on #{quarter_end(go_live)}",
      "Manual journals: approved fee payment, TDS deposit waiting for approval, draft adjustment, rejected journal",
      "Switch the ledger on; set the bank statement balance 5,000 below CapHive's bank figure (cash check warning)"
    ]
  end

  def run
    raise ArgumentError, "Fund ledger demo data is never written in production" if Rails.env.production?

    go_live = go_live_date
    ActiveRecord::Base.transaction do
      enable_permission
      chart
      FundLedgerSetting.find_or_create_by!(fund_id: fund.id) { |s| s.entity_id = fund.entity_id }
                       .update!(go_live_date: go_live, bank_statement_entry_type: DEMO_TYPE, bank_statement_entry_name: "Bank statement balance")
      opening_journal(go_live)
      mapping_rules
      records(go_live)
      entries(go_live)
      journals(go_live)
    end
    switch_on
    cash_statement(go_live)
    say "Done. Open Financial Statements › Ledger for #{fund.name}; generate statements for #{go_live} – #{quarter_end(go_live)} to see them."
    log
  end

  private

  def say(line)
    @log << line
    @out&.puts(line)
  end

  def template_key
    fund.currency == "INR" ? "indian_aif" : "vc_pe_us"
  end

  def fs_setting
    @fs_setting ||= FinancialStatementSetting.find_by(fund_id: fund.id) || FinancialStatementSetup.default_setting(fund)
  end

  def go_live_date
    fs_setting.fiscal_year_start(Time.zone.today)
  end

  def quarter_end(date)
    (date + 2.months).end_of_month
  end

  def lakh(value)
    (value.to_d * LAKH).round(2)
  end

  # The fund's account set as this system account ("bank" → its Bank)
  def system_account(kind)
    FundLedgerSystemAccount.find_by(fund_id: fund.id, kind:)&.account
  end

  def account(name)
    FinancialStatementAccount.where(fund_id: fund.id).find_by(name:)
  end

  def users
    @users ||= User.where(entity_id: fund.entity_id, active: true).order(:id).limit(2).to_a
  end

  def enable_permission
    entity = fund.entity
    return if entity.permissions.enable_fund_ledger?

    entity.permissions.set(:enable_fund_ledger)
    entity.save!(validate: false)
    say "Enabled Fund ledger for #{entity.name}"
  end

  def chart
    result = FundLedgerChartBuilder.apply_template(fund:, key: template_key)
    say "Chart (#{template_key}): #{result[:created]} accounts created, #{result[:skipped]} kept, #{result[:system_accounts_set]} system accounts set"
  end

  # Opening balance on the go-live eve: bank 50, investments 400 + 30 fair value, payables 5 → capital 450 + 25 profit
  def opening_journal(go_live)
    return say("Opening balance already there") if FundLedgerJournal.exists?(fund_id: fund.id, kind: "opening")

    lines = [[system_account("bank"), 50], [system_account("investments_cost"), 400], [system_account("fv_adjustment"), 30],
             [account("Accrued expenses"), 5], [system_account("contributions"), 450],
             [account("Accumulated P&L") || account("Accumulated net increase in partners' capital"), 25]]
    journal = save_journal("opening", go_live - 1, "Ledger demo — audited Balance Sheet at #{go_live - 1}", lines)
    approve(journal)
    say "Opening balance journal ##{journal.id} approved"
  end

  def mapping_rules
    fees = ["Management fee (incl. GST)", "Management fees"]
    { "Management Fee" => fees, "GST on Mgmt Fee" => fees,
      "Audit Fees" => ["Professional fees"], "Bank Charges" => ["Bank and custody charges"], "Interest" => ["Interest income"] }.each do |name, targets|
      target = targets.lazy.filter_map { |t| account(t) }.first
      next unless target

      FinancialStatementMappingRule.find_or_create_by!(fund_id: fund.id, entry_type: DEMO_TYPE, name:) do |rule|
        rule.entity_id = fund.entity_id
        rule.account = target
      end
    end
    # The bank statement balance feeds the cash check, never an account
    FinancialStatementMappingRule.find_or_create_by!(fund_id: fund.id, entry_type: DEMO_TYPE, name: "Bank statement balance") do |rule|
      rule.entity_id = fund.entity_id
      rule.excluded = true
    end
  end

  # A demo LP (the fund's first commitment, else a new one), a call with 95% collected, a distribution with TDS
  def records(go_live)
    investor_id, commitment_id = lp
    # TDS on distributions is an Indian AIF thing (the VC/PE template has no TDS payable system account)
    tds = fund.currency == "INR" ? 2 : 0
    now = Time.current
    CapitalCall.insert_all!([{ entity_id: fund.entity_id, fund_id: fund.id, name: "Ledger demo drawdown", due_date: go_live,
                               call_date: go_live, created_at: now, updated_at: now }])
    call = CapitalCall.unscoped.where(fund_id: fund.id, name: "Ledger demo drawdown").order(:id).last
    # insert_all! skips CapitalRemittance#set_call_amount, which is what normally defaults
    # remittance_date to the call date — set it here or the remittance page has no Drawdown Date
    CapitalRemittance.insert_all!([{ entity_id: fund.entity_id, fund_id: fund.id, capital_call_id: call.id, investor_id:,
                                     capital_commitment_id: commitment_id, call_amount_cents: lakh(100), status: "Pending",
                                     remittance_date: go_live,
                                     created_at: now, updated_at: now }])
    remittance = CapitalRemittance.unscoped.where(capital_call_id: call.id).order(:id).last
    CapitalRemittancePayment.insert_all!([{ entity_id: fund.entity_id, fund_id: fund.id, capital_remittance_id: remittance.id,
                                            amount_cents: lakh(95), payment_date: go_live + 14, created_at: now, updated_at: now }])
    CapitalDistribution.insert_all!([{ entity_id: fund.entity_id, fund_id: fund.id, title: "Ledger demo distribution",
                                       distribution_date: go_live + 54, created_at: now, updated_at: now }])
    distribution = CapitalDistribution.unscoped.where(fund_id: fund.id, title: "Ledger demo distribution").order(:id).last
    CapitalDistributionPayment.insert_all!([{ entity_id: fund.entity_id, fund_id: fund.id, capital_distribution_id: distribution.id,
                                              investor_id:, capital_commitment_id: commitment_id, payment_date: go_live + 54, completed: true,
                                              gross_payable_cents: lakh(50), net_payable_cents: lakh(50 - tds), tax_with_fees_cents: lakh(tds),
                                              reinvestment_with_fees_cents: 0, created_at: now, updated_at: now }])
    say "Demo call (100 called, 95 collected) and distribution (50 gross, #{tds} TDS) added"
  end

  def lp
    commitment = CapitalCommitment.where(fund_id: fund.id).first
    return [commitment.investor_id, commitment.id] if commitment

    now = Time.current
    suffix = SecureRandom.hex(3)
    investor_entity = Entity.create!(name: "Ledger Demo LP #{suffix}", entity_type: "Investor", primary_email: "ledger-demo-#{suffix}@example.com")
    Investor.insert_all!([{ entity_id: fund.entity_id, investor_entity_id: investor_entity.id, investor_name: investor_entity.name,
                            category: "LP", created_at: now, updated_at: now }])
    investor = Investor.unscoped.where(entity_id: fund.entity_id, investor_name: investor_entity.name).first
    CapitalCommitment.insert_all!([{ entity_id: fund.entity_id, fund_id: fund.id, investor_id: investor.id, folio_id: "LEDGER-DEMO",
                                     created_at: now, updated_at: now }])
    [investor.id, CapitalCommitment.unscoped.where(fund_id: fund.id, folio_id: "LEDGER-DEMO").first.id]
  end

  def entries(go_live)
    q_end = quarter_end(go_live)
    { "Management Fee" => 4, "GST on Mgmt Fee" => 0.72, "Audit Fees" => 2, "Bank Charges" => 0.05, "Interest" => 1.2 }.each do |name, value|
      AccountEntry.create!(entity_id: fund.entity_id, fund:, entry_type: DEMO_TYPE, name:, reporting_date: q_end, amount_cents: lakh(value))
    end
    say "Demo entries added on #{q_end}"
  end

  def journals(go_live)
    fee = save_journal("payment", go_live + 70, "Ledger demo — management fee paid to manager",
                       [[system_account("fee_payable"), -4.72], [system_account("bank"), -4.72]])
    approve(fee)
    tds = save_journal("payment", go_live + 98, "Ledger demo — #{fund.currency == 'INR' ? 'TDS deposited' : 'accrued expenses paid'}",
                       [[system_account("tds_payable") || account("Accrued expenses"), -2], [system_account("bank"), -2]])
    tds.update_columns(status: "submitted")
    save_journal("adjustment", quarter_end(go_live), "Ledger demo — auditor's valuation adjustment (draft)",
                 [[system_account("fv_adjustment"), -1], [system_account("unrealised_gain"), -1]])
    rejected = save_journal("payment", go_live + 40, "Ledger demo — legal fees paid from the wrong account",
                            [[account("Accrued expenses"), -0.5], [system_account("bank"), -0.5]])
    rejected.update_columns(rejection_reason: "Paid from the operating account, not the collection account")
    say "Journals: ##{fee.id} approved, ##{tds.id} waiting for approval, a draft and a rejected one"
  end

  def save_journal(kind, date, description, lines)
    journal = FundLedgerJournal.new(fund:, entity_id: fund.entity_id)
    attrs = { kind:, journal_date: date, description:,
              lines_attributes: lines.each_with_index.to_h { |(acc, value), i| [i.to_s, { financial_statement_account_id: acc&.id, amount_cents: lakh(value) }] } }
    ApprovalMakerCache.reset
    result = FundLedgerJournalAction.save(journal, attrs, user: users.last)
    raise "Demo journal not saved: #{result.error}" unless result.ok?

    journal
  end

  # Demo data: approved directly by the firm's first user (the preparer is the last one when there are two)
  def approve(journal)
    journal.update_columns(status: "approved", approved_by_id: users.first&.id, approved_at: Time.current)
  end

  def switch_on
    result = FundLedgerSwitch.call(fund:, user: users.first, on: true)
    if result.success?
      say "Ledger switched on"
    else
      say "Ledger NOT switched on — the Ledger tab lists why: #{Array(result[:blockers]).to_sentence}"
    end
  end

  # The bank statement balance: CapHive's bank figure minus 5,000, so the cash check warns (and the drill-down shows why)
  def cash_statement(go_live)
    q_end = quarter_end(go_live)
    return unless FundLedgerSetting.find_by(fund_id: fund.id)&.active?

    result = FinancialStatementCalculator.call(fund:, start_date: go_live, end_date: q_end)
    bank = result.figures.dig(system_account("bank").id, "balance").to_d
    AccountEntry.create!(entity_id: fund.entity_id, fund:, entry_type: DEMO_TYPE, name: "Bank statement balance", reporting_date: q_end,
                         amount_cents: bank - 500_000, cumulative: true)
    say "Bank statement balance #{FundLedgerFormat.money(bank - 500_000, fund.currency)} (CapHive's bank figure less 5,000)"
  end
end
