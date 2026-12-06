# Puts an EXISTING fund's books on the fund ledger and generates its financial statements — the one ledger task that
# may run in production (rake fund_ledger:fund_books; first used for US fund 10, entity 2). Built on FundLedgerDemoSeeder
# (seed_demo): its permission, chart, journal and switch-on steps are reused as they are; what differs is that the
# fund's OWN records are the books, and only a few plausible made-up rows are added on top.
#
# What #run does (dry run by default: #plan prints it, with the fund's real entry types and where each would map):
#   1. Setup     — the Fund ledger permission; the starter chart (seed_demo's); any system account the fund's records
#                  still need (e.g. withholding tax payable) and an "Other income" account when an income entry has no
#                  home; a settles-against account (Cash) on every income / expense account that has none
#   2. Go-live   — the start of the financial year holding the fund's first record, so every real call, collection,
#                  distribution, trade and entry goes through the ledger; the opening balance on its eve is a zero
#                  journal (nothing existed before). A go-live the fund already has is kept.
#   3. Mapping   — a rule for every fund-level (entry type, name) the fund has (REAL_RULES); balance-sheet / NAV / gain
#                  entries are excluded (the ledger works them out from the records); a rule that feeds a ledger-filled
#                  account is switched to excluded, as the Ledger tab's conflict fix does. Existing rules are kept.
#   4. Made up   — on each of the last four finished quarters: management fee, audit, administration, bank-charge and
#                  interest entries (entry type "Ledger Demo"), and approved journals paying the fee and a GP-paid
#                  organisation cost; on the last quarter one journal waiting for approval, a draft and a rejected one.
#                  Amounts scale with the fund's commitments (one unit = 0.1% of committed), so they look plausible.
#   5. Switch on — through FundLedgerSwitch, as the Setup wizard's last step does
#   6. Statements— per quarter: an existing successful accounting run covering it, else one added (tagged RUN_TAG);
#                  the bank statement balance = the ledger's own bank figure (cash check ✓); Generate, run inline.
#                  Every set stays a draft — nothing is locked.
# All of it runs muted: no bell, email or live toast reaches the fund's users (#muted).
#
# #undo removes only what step 4 / 6 made up: the "Ledger Demo" entries, the "Ledger demo — …" journals, the draft
# statement sets of those quarters (with their statement lines and runs) and the accounting runs tagged RUN_TAG. The
# chart, rules, go-live, opening balance and switch stay; the fund's own records are never touched.

class FundLedgerFundBooks < FundLedgerDemoSeeder
  # Accounting runs this task adds, so #undo finds them (never the Financial Statements tag: Generate would skip them)
  RUN_TAG = "Ledger demo".freeze
  # Every made-up journal's description starts with this (#undo's key)
  JOURNAL_PREFIX = "Ledger demo — ".freeze
  OTHER_INCOME = "Other income".freeze
  QUARTERS = 4
  # Dates before this are typos (a "0025" for 2025), never a fund's real first record: go-live ignores them
  EARLIEST_PLAUSIBLE = Date.new(1990, 1, 1)

  # Entry types (matched on the type) the ledger works out itself from CapHive's records, or that are not a P&L figure
  # at all — mapped to "excluded", so they are never counted twice and never listed as Unmapped
  # (Word lists, not /x regexps: /x drops the spaces inside "fair value" or "since inception")
  EXCLUDED_TYPES = /#{Regexp.union(['cash', 'bank', 'fmv', 'fair value', 'valuation', 'nav', 'capital', 'payable', 'receivable',
                                    'investment', 'portfolio', 'commitment', 'unit', 'ratio', 'percent', 'irr', 'moic', 'tvpi',
                                    'dpi', 'rvpi', 'gain', 'loss', 'tds', 'withholding', 'carry', 'balance', 'report', 'summary',
                                    'statistic', 'waterfall']).source}/i
  # Names of summary figures (a period's or since-inception total of other entries): counting them would count the
  # underlying entries twice, e.g. "Quarterly Management Fees" beside the "Management Fees" it adds up
  SUMMARY_NAMES = /\b(#{Regexp.union(['ytd', 'year to date', 'since inception', 'quarterly', 'monthly', 'annual', 'as on date',
                                      'as of', 'as at', 'cumulative', 'total', 'opening balance', 'closing balance',
                                      'per investor']).source})\b/i
  # Names of carry-waterfall and valuation figures, whatever their entry type ("Expense / Carry", "Income / Aggregate
  # Catch up"): computed splits of the fund's value, not income earned or costs incurred
  NON_PNL_NAMES = /#{Regexp.union(['carry', 'catch up', 'catch-up', 'catchup', 'hurdle', 'distributable', 'preferred return',
                                   'waterfall', 'return of capital', 'aggregate', 'unrealized', 'unrealised', 'realized gain',
                                   'realised gain', 'fmv', 'fair value', 'nav']).source}/i

  # [pattern on "type name", chart account] — first match wins; checked after EXCLUDED_TYPES
  REAL_RULES = [
    [/management fee/i, "Management fees"],
    [/audit|legal|professional|consult|valuer|tax advis/i, "Professional fees"],
    [/admin|trustee|registrar|fund accounting/i, "Fund administration fees"],
    [/bank charge|custod|bank fee/i, "Bank and custody charges"],
    [/organi[sz]ation|formation|set ?up cost|placement/i, "Organisation costs"],
    [/interest/i, "Interest income"],
    [/dividend/i, "Dividend income"]
  ].freeze
  INCOME_ACCOUNTS = ["Interest income", "Dividend income"].freeze
  # The catch-alls, by entry type, when no pattern above matched
  INCOME_TYPE = /income|revenue/i
  EXPENSE_TYPE = /expense|fee|cost|charge/i

  # The made-up quarter-end entries: [name, units, account]; units scale with the fund (#unit_cents)
  DEMO_ENTRIES = [
    ["Management Fee", 4, "Management fees"], ["Audit Fees", 0.5, "Professional fees"],
    ["Fund Administration", 0.6, "Fund administration fees"], ["Bank Charges", 0.05, "Bank and custody charges"],
    ["Interest", 1.2, "Interest income"], ["Dividend", 0.8, "Dividend income"]
  ].freeze
  BANK_STATEMENT = "Bank statement balance".freeze
  # The US (VC/PE) template's names above, as the Indian AIF template calls them (a fund on its own chart may have either)
  ALIASES = { "Management fees" => ["Management fee (incl. GST)"], "Fund administration fees" => ["Trustee and administration fees"],
              "Organisation costs" => ["Other expenses"], "Due to general partner" => ["Accrued expenses"],
              "Accumulated net increase in partners' capital" => ["Accumulated P&L"],
              "Interest and dividends receivable" => ["Interest / dividend receivable"] }.freeze

  def initialize(fund, maker: nil, approver: nil, out: $stdout, today: Time.zone.today)
    super(fund, out:)
    @today = today
    # seed_demo's helpers prepare as users.last and approve as users.first: put the chosen pair in that order
    @users = [approver, maker].compact.presence
  end

  # Who prepares the journals and runs (nil when the entity has no active user)
  def maker
    users.last
  end

  ### Plan (dry run) ##############################################################################

  def plan
    lines = ["Fund #{fund.id} · #{fund.name} (#{fund.currency}) · entity #{fund.entity_id} #{fund.entity.name}"]
    lines << "Maker #{users.last&.email}, approver #{users.first&.email}#{' (same user)' if users.first == users.last}"
    lines << (ledger_setting&.enabled? ? "Ledger is already ON — setup steps kept, only the made-up rows and statements are added" : "Ledger is off — will be set up and switched on")
    lines << "Go-live #{go_live_date} (#{existing_go_live ? 'kept' : "start of the financial year of the first record, #{first_activity || 'none'}"}); zero opening balance on #{go_live_date - 1}"
    lines << "Note: #{implausible_entries} entries are dated before #{EARLIEST_PLAUSIBLE.year} (a typo year?) — ignored for go-live, so never on the ledger" if implausible_entries.positive?
    lines << "Quarters: #{quarters.map { |from, to| "#{from}–#{to}" }.join(', ').presence || 'none finished since go-live'}"
    lines << "Mapping of the fund's own entries (#{real_pairs.size} pairs):"
    real_pairs.each { |type, name| lines << "    #{type} / #{name} → #{planned_target(type, name)}" }
    lines << "Made up per quarter (unit = #{FundLedgerFormat.money(unit_cents, fund.currency)}): " \
             "#{DEMO_ENTRIES.map { |name, units, _| "#{name} #{units}" }.join(', ')}; fee-payment and GP-cost journals"
    lines << "Last quarter: a journal waiting for approval, a draft and a rejected one"
    lines << "Switch on (muted); generate statements for each quarter, all left as drafts"
    lines
  end

  ### Run #########################################################################################

  def run
    raise ArgumentError, "No finished quarter since go-live #{go_live_date}" if quarters.empty?
    # A second run would add every made-up entry, journal and bank statement balance again
    raise ArgumentError, "Fund #{fund.id} already has made-up rows — run with UNDO=1 EXECUTE=1 first" if made_up_rows?

    muted do
      # Setup to the made-up rows in one transaction: a failure leaves the fund as it was
      ActiveRecord::Base.transaction do
        enable_permission
        chart
        go_live_and_opening
        missing_accounts
        map_real_entries
        mapping_rules
        offsets
        resolve_conflicts
        quarters.each_with_index { |(from, to), i| made_up_quarter(i, from, to) }
      end
      switch_on
      statements if ledger_setting.reload.enabled?
    end
    say "Done. Ledger: /fund_ledger_setting?fund_id=#{fund.id} · Statements: /financial_statements?fund_id=#{fund.id}"
    log
  end

  # Removes only the made-up rows (see the header); muted as well
  def undo
    muted do
      ActiveRecord::Base.transaction do
        # 1. Draft statement sets of the task's quarters, their "Financial Statement" lines and statement runs
        ends = quarters.map(&:last)
        FinancialStatement.where(fund_id: fund.id, end_date: ends).where.not(status: "locked").find_each do |statement|
          AccountEntry.where(fund_id: fund.id, entry_type: FinancialStatementCalculator::FS_ENTRY_TYPE, reporting_date: statement.end_date)
                      .find_each(&:destroy)
          statement.destroy!
          AllocationRun.where(fund_id: fund.id, end_date: statement.end_date)
                       .where("tag_list LIKE ?", "%#{FundFormula::FINANCIAL_STATEMENTS_TAG}%").find_each(&:destroy!)
          say "Removed draft statements #{statement.start_date} – #{statement.end_date}"
        end
        # 2. The accounting runs this task added
        runs = AllocationRun.where(fund_id: fund.id, tag_list: RUN_TAG)
        say "Removed #{runs.count} accounting runs tagged #{RUN_TAG}"
        runs.find_each(&:destroy!)
        # 3. Made-up journals (lines go with them)
        journals = FundLedgerJournal.where(fund_id: fund.id).where("description LIKE ?", "#{JOURNAL_PREFIX}%")
        say "Removed #{journals.count} made-up journals"
        journals.find_each(&:destroy!)
        # 4. Made-up entries (a few dozen rows; destroy keeps the search index in step)
        entries = AccountEntry.where(fund_id: fund.id, entry_type: DEMO_TYPE)
        say "Removed #{entries.count} made-up #{DEMO_TYPE} entries"
        entries.find_each(&:destroy)
      end
    end
    log
  end

  private

  # The made-up journals or entries of an earlier run (or of seed_demo, which uses the same names)
  def made_up_rows?
    FundLedgerJournal.where(fund_id: fund.id).exists?(["description LIKE ?", "#{JOURNAL_PREFIX}%"]) ||
      AccountEntry.exists?(fund_id: fund.id, entry_type: DEMO_TYPE)
  end

  ### Users and amounts ###########################################################################

  def users
    @users ||= User.where(entity_id: fund.entity_id, active: true).order(:id).limit(2).to_a
  end

  # One made-up unit = 0.1% of the fund's commitments (a 2% fee is then 5 units a quarter); $100k / ₹1 lakh when the
  # fund has no commitments yet
  def unit_cents
    @unit_cents ||= begin
      committed = fund.committed_amount_cents.to_d
      committed.positive? ? (committed / 1000).round : LAKH
    end
  end

  # seed_demo's amounts are in units of LAKH; here a unit follows the fund's size
  def lakh(value)
    (value.to_d * unit_cents).round
  end

  # A chart account by name, falling back to the other template's name for it (ALIASES)
  def account(name)
    [name, *ALIASES.fetch(name, [])].lazy.filter_map { |n| super(n) }.first
  end

  ### Dates #######################################################################################

  def ledger_setting
    @ledger_setting = FundLedgerSetting.find_by(fund_id: fund.id) if @ledger_setting.nil? || @ledger_setting.new_record?
    @ledger_setting
  end

  def existing_go_live
    ledger_setting&.go_live_date
  end

  # The fund's financial-year start month (its saved statements setting, else the fund's own default)
  def fy_setting
    FinancialStatementSetting.find_by(fund_id: fund.id) || FinancialStatementSetup.default_setting(fund)
  end

  # The earliest dated record the ledger reads — one MIN per table (all indexed by fund_id); typo dates before
  # EARLIEST_PLAUSIBLE are skipped (#implausible_entries counts them for the dry run)
  def first_activity
    plausible = (EARLIEST_PLAUSIBLE..)
    @first_activity ||= [
      CapitalCall.where(fund_id: fund.id, call_date: plausible).minimum(:call_date),
      CapitalCall.where(fund_id: fund.id, due_date: plausible).minimum(:due_date),
      CapitalRemittancePayment.where(fund_id: fund.id, payment_date: plausible).minimum(:payment_date),
      CapitalDistributionPayment.where(fund_id: fund.id, payment_date: plausible).minimum(:payment_date),
      PortfolioInvestment.where(fund_id: fund.id, investment_date: plausible).minimum(:investment_date),
      fund_entries.where(reporting_date: plausible).minimum(:reporting_date)
    ].compact.min
  end

  # Fund-level entries dated before EARLIEST_PLAUSIBLE: before go-live, so the ledger never reads them
  def implausible_entries
    @implausible_entries ||= fund_entries.where(reporting_date: ...EARLIEST_PLAUSIBLE).count
  end

  # Kept when the fund already has one; else the financial year holding the first record (today's when none)
  def go_live_date
    @go_live_date ||= existing_go_live || fy_setting.fiscal_year_start(first_activity || @today)
  end

  # [[start, end], …] — the last QUARTERS financial quarters that have finished, none before go-live
  def quarters
    @quarters ||= begin
      fy_start = fy_setting.fiscal_year_start(@today)
      (-8..3).map { |i| [fy_start + (3 * i).months, (fy_start + ((3 * i) + 2).months).end_of_month] }
             .select { |from, to| to < @today && from >= go_live_date }.last(QUARTERS)
    end
  end

  ### 1–3. Setup ##################################################################################

  # Fund-level entries the statements read (never folio rows, never the statements' own or the made-up ones)
  def fund_entries
    AccountEntry.where(fund_id: fund.id, capital_commitment_id: nil, deleted_at: nil)
                .where.not(entry_type: [FinancialStatementCalculator::FS_ENTRY_TYPE, DEMO_TYPE])
  end

  # Distinct (entry type, name) pairs, deduped in SQL (CLAUDE.md); order unscoped for MySQL's DISTINCT
  def real_pairs
    @real_pairs ||= fund_entries.unscope(:order).distinct.pluck(:entry_type, :name).sort_by { |t, n| [t.to_s, n.to_s] }
  end

  # The chart account name a pair goes to, or :excluded
  def target_for(type, name)
    return :excluded if type.to_s.match?(EXCLUDED_TYPES) || name.to_s.match?(SUMMARY_NAMES) || name.to_s.match?(NON_PNL_NAMES)

    text = "#{type} #{name}"
    expense = text.match?(EXPENSE_TYPE)
    REAL_RULES.each do |pattern, account|
      next unless text.match?(pattern)
      # Interest / dividends on an expense-type entry (interest on a loan) are a cost, never income
      next if expense && INCOME_ACCOUNTS.include?(account)

      return account
    end
    # The catch-alls: the entry type first, then the name (an "Accounting / Operating Expenses" entry is an expense)
    return OTHER_INCOME if type.to_s.match?(INCOME_TYPE)
    return "Other expenses" if type.to_s.match?(EXPENSE_TYPE)
    return OTHER_INCOME if name.to_s.match?(INCOME_TYPE)
    return "Other expenses" if name.to_s.match?(EXPENSE_TYPE)

    # Anything else (formula outputs, statistics…) is not a P&L figure
    :excluded
  end

  # What the dry run prints for a pair: the rule it already has, or the one it would get
  def planned_target(type, name)
    rule = existing_rules[[type, name.to_s]] || existing_rules[[type, ""]]
    return "kept: existing rule → #{rule.excluded ? 'Excluded' : rule.account&.name}" if rule

    target = target_for(type, name)
    target == :excluded ? "Excluded" : target
  end

  def existing_rules
    @existing_rules ||= FinancialStatementMappingRule.where(fund_id: fund.id).includes(:account).index_by { |r| [r.entry_type, r.name.to_s] }
  end

  # Go-live and a zero opening balance (nothing existed before the fund's first record); both kept if already there
  def go_live_and_opening
    setting = FundLedgerSetting.find_or_create_by!(fund_id: fund.id) { |s| s.entity_id = fund.entity_id }
    setting.update!(go_live_date:) if setting.go_live_date.blank?
    # The cash check reads the bank statement from the made-up entry, unless the fund already names its own
    setting.update!(bank_statement_entry_type: DEMO_TYPE, bank_statement_entry_name: BANK_STATEMENT) unless setting.bank_statement_configured?
    @ledger_setting = setting
    say "Go-live #{setting.go_live_date}"
    return say("Opening balance already there") if FundLedgerJournal.exists?(fund_id: fund.id, kind: "opening")

    journal = save_journal("opening", setting.go_live_eve, "Opening balance — nothing held before the fund's first record",
                           [[system_account("bank"), 0], [system_account("contributions"), 0],
                            [account("Accumulated net increase in partners' capital"), 0]])
    approve(journal)
    say "Opening balance journal ##{journal.id} (zero) approved"
  end

  # System accounts the fund's own records need beyond the template (e.g. withholding tax on a US distribution), and
  # "Other income" when an income entry has nowhere else to go — through the chart builder, as Accounts › Add does
  def missing_accounts
    specs = FundLedgerSwitchCheck.new(fund, ledger_setting).gaps.map do |gap|
      { "name" => gap[:label], "type" => gap[:type], "system_account" => gap[:kind] }
    end
    specs << { "name" => OTHER_INCOME, "type" => "income", "settles_against" => "Cash" } if real_pairs.any? { |t, n| !existing_rules.key?([t, n.to_s]) && !existing_rules.key?([t, ""]) && target_for(t, n) == OTHER_INCOME }
    return if specs.empty?

    result = FundLedgerChartBuilder.new(fund).build(specs)
    say "Added #{result[:created]} accounts (#{specs.pluck('name').to_sentence}); #{result[:system_accounts_set]} system accounts set"
  end

  # A rule for every real pair that has none (exact or any-name)
  def map_real_entries
    created = 0
    real_pairs.each do |type, name|
      next if existing_rules.key?([type, name.to_s]) || existing_rules.key?([type, ""])

      target = target_for(type, name)
      rule = FinancialStatementMappingRule.new(fund:, entity_id: fund.entity_id, entry_type: type, name:)
      if target == :excluded
        rule.excluded = true
      else
        rule.account = account(target) || raise("Chart has no #{target} account for #{type} / #{name}")
      end
      rule.save!
      created += 1
    end
    say "Mapped #{created} of the fund's #{real_pairs.size} entry pairs (the rest already had rules)"
  end

  # seed_demo's demo rules, plus the made-up entries it does not upload, plus the bank statement (excluded)
  def mapping_rules
    DEMO_ENTRIES.each do |name, _units, target|
      FinancialStatementMappingRule.find_or_create_by!(fund_id: fund.id, entry_type: DEMO_TYPE, name:) do |rule|
        rule.entity_id = fund.entity_id
        rule.account = account(target)
      end
    end
    FinancialStatementMappingRule.find_or_create_by!(fund_id: fund.id, entry_type: DEMO_TYPE, name: BANK_STATEMENT) do |rule|
      rule.entity_id = fund.entity_id
      rule.excluded = true
    end
  end

  # X2: every income / expense account settles against something — Cash where none is set
  def offsets
    bank = system_account("bank")
    unruled = FundLedgerSwitchCheck.new(fund, ledger_setting).unruled
    unruled.each do |acc|
      FundLedgerAccountSetting.find_or_initialize_by(financial_statement_account_id: acc.id) { |s| s.assign_attributes(fund_id: fund.id, entity_id: fund.entity_id) }
                              .update!(settles_against_account_id: bank.id)
    end
    say "Settles-against set to #{bank.name} on #{unruled.map(&:name).to_sentence.presence || 'no account (all set)'}"
  end

  # X4: a rule feeding an account the ledger fills itself becomes excluded (the Ledger tab's "Exclude" fix)
  def resolve_conflicts
    conflicts = FundLedgerSwitchCheck.new(fund, ledger_setting).conflicts
    conflicts.each { |c| c[:rule].update!(excluded: true, financial_statement_account_id: nil) }
    say "Excluded #{conflicts.size} conflicting rules: #{conflicts.map { |c| c[:rule].key_label }.to_sentence}" if conflicts.any?
  end

  ### 4. Made-up rows #############################################################################

  def made_up_quarter(index, from, to)
    # Quarter-end entries (notes tag them as made up)
    DEMO_ENTRIES.each do |name, units, _target|
      AccountEntry.create!(entity_id: fund.entity_id, fund:, entry_type: DEMO_TYPE, name:, reporting_date: to, amount_cents: lakh(units),
                           notes: "fund_ledger:fund_books (made up)")
    end
    fee = DEMO_ENTRIES.first[1]
    # Last quarter's management fee paid to the manager early in this one (the first quarter has none to pay)
    if index.positive?
      approve(save_journal("payment", from + 10, "#{JOURNAL_PREFIX}management fee paid to the manager",
                           [[system_account("fee_payable"), -fee], [system_account("bank"), -fee]]))
    end
    # An organisation cost the GP paid for the fund, owed back to it, and repaid three weeks later
    gp = account("Due to general partner")
    approve(save_journal("journal", from + 20, "#{JOURNAL_PREFIX}placement agent costs paid by the GP for the fund",
                         [[account("Organisation costs"), 0.3], [gp, 0.3]]))
    approve(save_journal("payment", from + 41, "#{JOURNAL_PREFIX}GP reimbursed for placement agent costs",
                         [[gp, -0.3], [system_account("bank"), -0.3]]))
    accruals(index, from, to)
    last_quarter_states(from, to) if index == quarters.size - 1
    say "Made-up entries and journals added for #{from} – #{to}"
  end

  # Quarter-end accruals an administrator books, each settled early in the next quarter: interest earned on the
  # money-market account but not yet received, and the tax-return preparer's fee owed but not yet paid
  def accruals(index, from, to)
    receivable = account("Interest and dividends receivable")
    accrued = account("Accrued expenses")
    if index.positive?
      approve(save_journal("receipt", from + 5, "#{JOURNAL_PREFIX}accrued interest received",
                           [[system_account("bank"), 0.15], [receivable, -0.15]]))
      approve(save_journal("payment", from + 25, "#{JOURNAL_PREFIX}tax return preparation fee paid",
                           [[accrued, -0.2], [system_account("bank"), -0.2]]))
    end
    approve(save_journal("journal", to, "#{JOURNAL_PREFIX}interest accrued, not yet received",
                         [[receivable, 0.15], [account("Interest income"), 0.15]]))
    approve(save_journal("journal", to, "#{JOURNAL_PREFIX}tax return preparation fee accrued",
                         [[account("Professional fees"), 0.2], [accrued, 0.2]]))
  end

  # The last quarter shows every other journal state
  def last_quarter_states(from, to)
    accrued = account("Accrued expenses")
    waiting = save_journal("journal", from + 45, "#{JOURNAL_PREFIX}custody fee accrued",
                           [[account("Bank and custody charges"), 0.1], [accrued, 0.1]])
    waiting.update_columns(status: "submitted")
    save_journal("adjustment", to, "#{JOURNAL_PREFIX}auditor's valuation adjustment (draft)",
                 [[system_account("fv_adjustment"), -1], [system_account("unrealised_gain"), -1]])
    rejected = save_journal("payment", from + 30, "#{JOURNAL_PREFIX}legal fees paid from the wrong account",
                            [[accrued, -0.5], [system_account("bank"), -0.5]])
    rejected.update_columns(rejection_reason: "Paid from the operating account, not the collection account")
  end

  ### 6. Statements ###############################################################################

  def statements
    bank = system_account("bank")
    own_statement = ledger_setting.bank_statement_entry_type == DEMO_TYPE
    quarters.each do |from, to|
      accounting_run(from, to)
      # Cash check: the bank statement agrees with the ledger's bank (only when the made-up entry is the source)
      if own_statement
        figure = FinancialStatementCalculator.call(fund:, start_date: from, end_date: to).figures.dig(bank.id, "balance").to_d
        AccountEntry.create!(entity_id: fund.entity_id, fund:, entry_type: DEMO_TYPE, name: BANK_STATEMENT, reporting_date: to,
                             amount_cents: figure, cumulative: true, notes: "fund_ledger:fund_books (made up)")
      end
      generate(from, to)
    end
  end

  # Generate needs a successful accounting run covering the period: the fund's own if it has one, else one added
  def accounting_run(from, to)
    covering = FinancialStatementGenerate.accounting_runs(AllocationRun.where(fund_id: fund.id))
                                         .exists?(start_date: ..from, end_date: to..)
    return if covering

    WithValidationRules.skip do
      AllocationRun.create!(entity_id: fund.entity_id, fund_id: fund.id, user: users.last, start_date: from, end_date: to,
                            run_allocations: true, status: "Success", tag_list: RUN_TAG)
    end
    say "Accounting run added for #{from} – #{to} (tagged #{RUN_TAG})"
  end

  # The statements run performed inline (no Sidekiq wait); a refusal is reported and the next quarter still runs
  def generate(from, to)
    statement = inline_jobs { FinancialStatementGenerate.call(fund:, start_date: from, end_date: to, user: users.last) }.reload
    checks = statement.checks_list
    say "Statements #{from} – #{to}: #{statement.state}, #{checks.count { |c| c['status'] == 'passed' }}/#{checks.size} checks passed, " \
        "#{statement.warning_checks.size} warnings, #{statement.unmapped_count} unmapped#{" — #{statement.run_error}" if statement.run_error.present?}"
  rescue FinancialStatementGenerate::Refused => e
    say "Statements #{from} – #{to} NOT generated: #{e.message}"
  end

  def inline_jobs
    previous = ActiveJob::Base.queue_adapter
    ActiveJob::Base.queue_adapter = :inline
    yield
  ensure
    ActiveJob::Base.queue_adapter = previous
  end

  ### Muting ######################################################################################

  # No bell, email or live toast for the fund's users while the block runs: the ledger notices (switch on, journals),
  # every Noticed notifier, the allocation engine's UserAlert toasts and mail. Restored afterwards.
  def muted
    notices = FundLedgerNotices.singleton_methods(false).index_with { |m| FundLedgerNotices.method(m) }
    notices.each_key { |m| FundLedgerNotices.define_singleton_method(m) { |*, **| nil } }
    # Noticed::Event#deliver is inherited: overriding it on BaseNotifier and removing the override restores it
    own_deliver = BaseNotifier.method_defined?(:deliver, false) && BaseNotifier.instance_method(:deliver)
    BaseNotifier.define_method(:deliver) { |*, **| nil }
    broadcast = UserAlert.instance_method(:broadcast)
    UserAlert.define_method(:broadcast) { nil }
    mail = ActionMailer::Base.perform_deliveries
    ActionMailer::Base.perform_deliveries = false
    yield
  ensure
    notices&.each { |m, original| FundLedgerNotices.define_singleton_method(m, original) }
    if own_deliver
      BaseNotifier.define_method(:deliver, own_deliver)
    elsif own_deliver == false
      BaseNotifier.remove_method(:deliver)
    end
    UserAlert.define_method(:broadcast, broadcast) if broadcast
    ActionMailer::Base.perform_deliveries = mail unless mail.nil?
  end
end
