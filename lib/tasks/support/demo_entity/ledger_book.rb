class DemoEntity
  # The accounts of one fund: the fund ledger and the quarterly financial statements made from it, kept the way an accounts team
  # keeps them. Used by DemoEntity after each quarter close of a FundBook.
  #
  # The point of it: two separate routes to the same figures.
  #   quarter close (FundBook::FORMULAS)  — each investor's share of holdings, cash and unpaid bills → "Closing Capital"
  #   ledger (FundLedgerLegDeriver)       — calls, receipts, purchases, sales, prices, payouts and journals as double entry
  # The statements' own checks compare them (balance, NAV, partners' capital, bank), so a mistake in either shows as a failed check.
  #
  # One quarter, e.g. Apr–Jun 2025:
  #   the last quarter's fee and invoices are paid (two approved journals) → the bank's closing balance is entered → statements are
  #   generated → locked. The newest quarter is left as a draft, because that is where a real team is today.
  class LedgerBook
    NOTE = FundBook::NOTE
    BANK_STATEMENT = ["Bank Statement", "Bank Statement Balance"].freeze
    CAPITAL = ["Capital Account", "Closing Capital"].freeze

    # Which account each entry the fund books goes to. Entry names are FundBook#book's; account names the Indian AIF chart's
    # (Market#account_name gives the US chart's).
    ACCOUNTS = {
      "Legal and Professional Fees" => "Professional fees", "Audit Fees" => "Professional fees", "Trustee Fees" => "Trustee and administration fees",
      "Custody and Fund Accounting" => "Bank and custody charges", "Fund Set-up Costs" => "Other expenses", "Broken Deal Costs" => "Other expenses",
      "Interest on Fixed Deposits" => "Interest income", "Equalisation Interest (Second Close)" => "Interest income"
    }.freeze
    INCOME = ["Interest on Fixed Deposits", "Equalisation Interest (Second Close)"].freeze

    # What is planted on the newest quarter: a bank charge nobody booked (in rupees, see Market#cents), and an invoice nobody mapped
    BANK_CHARGE = 12_500
    UNMAPPED = ["Non Deal Expense", "Director Sitting Fees"].freeze

    attr_reader :statements, :fund

    # entries: the names this fund books (a chart line nothing ever feeds only raises a warning on every statement)
    def initialize(book:, maker:, approver:, say:, entries: ACCOUNTS.keys)
      @book = book
      @fund = book.fund
      @market = book.market
      @entity = @fund.entity
      @maker = maker
      @approver = approver
      @say = say
      @entries = entries
      @statements = []
    end

    # First day of the financial year that holds a date: April in India, January elsewhere
    def self.year_start(date, first_month)
      start = Date.new(date.year, first_month, 1)
      start > date ? start.prev_year : start
    end

    # Chart of accounts, mapping, opening balance, then the app's own switch-on checks
    def start(go_live)
      @go_live = go_live
      set_up_accounts
      FundLedgerSetting.create!(fund: @fund, entity: @entity, go_live_date: go_live, bank_statement_entry_type: BANK_STATEMENT[0], bank_statement_entry_name: BANK_STATEMENT[1])
      opening_balance(go_live - 1)
      result = FundLedgerSwitch.call(fund: @fund, user: @maker, on: true)
      raise "#{@fund.name}: ledger not switched on: #{Array(result[:blockers]).to_sentence}" unless result.success?

      @say.call("  #{@fund.name} · ledger on from #{go_live}")
      self
    end

    # The quarter's statements. latest: the quarter the team is still working on, left as a draft. issues: plant its loose ends.
    def close_quarter(quarter_end, latest: false, issues: false)
      from = quarter_end.beginning_of_quarter
      pay_last_quarter(from)
      plant_issues(from, quarter_end) if issues
      @planted = issues
      bank = @book.value("Cash In Hand", quarter_end) - (issues ? bank_charge : 0)
      AccountEntry.create!(entity: @entity, fund: @fund, entry_type: BANK_STATEMENT[0], name: BANK_STATEMENT[1], reporting_date: quarter_end,
                           amount_cents: bank, cumulative: true, notes: NOTE)
      # One job run after another in this process (see DemoEntity#quietly), so the set is finished when this returns
      statement = FinancialStatementGenerate.call(fund: @fund, start_date: from, end_date: quarter_end, user: @maker).reload
      raise "#{@fund.name} statements to #{quarter_end}: #{statement.state} #{statement.run_error}" unless statement.state == "ready"

      @statements << statement
      lock(statement) unless latest
      @say.call("  #{@fund.name} · statements to #{quarter_end}: #{statement.locked? ? 'locked' : 'draft'}, #{summary(statement)}")
    end

    # This financial year's running costs without the management fee, as the newest statements show them, in whole units of the currency
    def costs_this_year
      statement = @statements.last
      accounts = FinancialStatementAccount.where(fund: @fund, account_type: "expense").where.not(id: account("Management fee (incl. GST)").id)
      accounts.sum { |account| statement.figures.dig(account.id, "ytd").to_d } / 100
    end

    # [what, ok?] — every set, read back from the database
    def checks
      sets = FinancialStatement.where(fund: @fund).order(:end_date).to_a
      must_pass = %w[balance nav capital roll_forward]
      wrong = sets.flat_map { |set| must_pass.reject { |key| status(set, key) == "passed" }.map { |key| "#{key} to #{set.end_date}" } }
      locked = sets.select(&:locked?)
      # The first set has no locked set before it to continue from
      broken = sets.drop(1).reject { |set| status(set, "continuity") == "passed" }
      gap = cash_gap(sets.last)
      [["the ledger is on", FundLedgerSetting.find_by(fund: @fund)&.active? == true],
       ["#{sets.size} quarters of statements, all but the newest locked", sets.size == @statements.size && locked.size == sets.size - 1 && !sets.last.locked?],
       ["ledger agrees with the quarter close: balance, NAV, partners' capital#{" (fails: #{wrong.join(', ')})" if wrong.any?}", sets.any? && wrong.empty?],
       ["each quarter opens where the last one closed#{" (fails: #{broken.map(&:end_date).join(', ')})" if broken.any?}", broken.empty?],
       ["bank agrees with the ledger in every locked quarter", locked.all? { |set| status(set, "cash") == "passed" }],
       ["newest quarter's bank difference is #{@planted ? 'only the unbooked charge' : 'nil'}", gap == (@planted ? bank_charge : 0)]]
    end

    private

    def bank_charge = @market.cents(BANK_CHARGE)
    def status(set, key) = set.checks_list.find { |c| c["key"] == key }&.dig("status")
    def cash_gap(set) = set.checks_list.find { |c| c["key"] == "cash" }&.dig("diff").to_d.round
    def summary(set) = set.checks_list.reject { |c| c["status"] == "skipped" }.group_by { |c| c["status"] }.map { |s, list| "#{list.size} #{s}" }.join(", ")

    # ---------- Setup ----------

    # By its name in the Indian chart
    def account(name) = FinancialStatementAccount.find_by!(fund: @fund, name: @market.account_name(name))
    def system(kind) = FundLedgerSystemAccount.find_by!(fund: @fund, kind:).account

    def set_up_accounts
      FundLedgerChartBuilder.apply_template(fund: @fund, key: @market.chart)
      @fund.reload.financial_statement_setting.update!(fiscal_year_start_month: @market.year_start_month, nav_entry_type: CAPITAL[0], nav_entry_name: CAPITAL[1],
                                                       capital_entry_type: CAPITAL[0], capital_entry_name: CAPITAL[1])
      @entries.each do |name|
        rule(INCOME.include?(name) ? FundBook::RAW_INCOME : FundBook::RAW_EXPENSE, name,
             account(name == "Fund Set-up Costs" ? @market.set_up_costs_account : ACCOUNTS.fetch(name)))
      end
      rule("Running Total", @market.fees_to_date, account("Management fee (incl. GST)"))
      # The close's working figures: compared with the statements, never added to them
      [["Expense", nil], ["NAV", nil], [StatementFormulas::TYPE, nil], CAPITAL, BANK_STATEMENT].each { |type, name| rule(type, name, nil) }
      # This fund pays an invoice in the quarter after it arrives, so it is owed first; the chart's default is paid at once
      FundLedgerAccountSetting.joins(:account).where(fund: @fund, financial_statement_accounts: { account_type: "expense" })
                              .where.not(financial_statement_accounts: { id: account("Management fee (incl. GST)").id })
                              .find_each { |setting| setting.update!(settles_against: account("Accrued expenses")) }
      remove_unused_accounts
    end

    def rule(entry_type, name, target)
      FinancialStatementMappingRule.create!(fund: @fund, entity: @entity, entry_type:, name:, account: target, excluded: target.nil?)
    end

    # As Mapping › Delete account does: off the statements first, then gone
    def remove_unused_accounts
      used = FundLedgerSystemAccount.where(fund: @fund).pluck(:financial_statement_account_id) +
             FinancialStatementMappingRule.where(fund: @fund).pluck(:financial_statement_account_id) +
             [account("Accrued expenses").id, account("Accumulated P&L").id]
      FinancialStatementAccount.where(fund: @fund).where.not(id: used.compact).find_each do |unused|
        unused.layout_rows.destroy_all
        unused.destroy!
      end
    end

    # The balance sheet on the day before the ledger starts. Nothing is forced to fit: the profit is worked out from income, costs
    # and gains, so the journal only saves if the fund's own records balance. A fund with no history gets lines of zero.
    def opening_balance(eve)
      f = @fund
      called = CapitalRemittance.joins(:capital_call).where(fund: f, capital_calls: { due_date: ..eve }).sum(:call_amount_cents)
      received = f.capital_remittance_payments.where(payment_date: ..eve).sum(:amount_cents)
      paid_out = f.capital_distribution_payments.where(completed: true, payment_date: ..eve).sum(:gross_payable_cents)
      trades = f.portfolio_investments.where(investment_date: ..eve, conversion_date: nil)
      bought = trades.where("quantity > 0").sum(:amount_cents)
      sold = trades.where("quantity < 0")
      proceeds = sold.sum(:amount_cents)
      cost_sold = sold.sum(:cost_of_sold_cents).abs
      bought_by_then = f.aggregate_portfolio_investments.where(id: trades.select(:aggregate_portfolio_investment_id))
      unrealised = bought_by_then.sum { |holding| holding.as_of(eve).unrealized_gain_cents.to_d }
      income = @book.raw(FundBook::RAW_INCOME, eve)
      # The quarter's own costs are still unpaid on its last day
      before = eve.beginning_of_quarter - 1.day
      fees_owed = @book.fees_to(eve) - @book.fees_to(before)
      bills_owed = @book.raw(FundBook::RAW_EXPENSE, eve) - @book.raw(FundBook::RAW_EXPENSE, before)
      bank = received - paid_out - bought + proceeds + income - @book.expenses_to(before)
      profit = income - @book.expenses_to(eve) + (proceeds - cost_sold) + unrealised
      approve(journal("opening", eve, "Audited balance sheet at #{eve.strftime('%d %b %Y')}",
                      [[system("bank"), bank], [system("drawdown_receivable"), called - received], [system("investments_cost"), bought - cost_sold],
                       [system("fv_adjustment"), unrealised], [system("fee_payable"), fees_owed], [account("Accrued expenses"), bills_owed],
                       [system("contributions"), called], [system("distributions"), -paid_out], [account("Accumulated P&L"), profit]]))
    end

    # ---------- Each quarter ----------

    # The fee and the invoices of the quarter before, paid in the first weeks of this one
    def pay_last_quarter(from)
      last = from - 1.day
      before = last.beginning_of_quarter - 1.day
      fees = @book.fees_to(last) - @book.fees_to(before)
      bills = @book.raw(FundBook::RAW_EXPENSE, last) - @book.raw(FundBook::RAW_EXPENSE, before)
      pay("Management fee#{' and GST' if @market.india?} paid to the manager", from + 9.days, system("fee_payable"), fees)
      pay("Last quarter's invoices paid", from + 14.days, account("Accrued expenses"), bills)
    end

    def pay(description, date, owed_account, cents)
      return unless cents.positive?

      approve(journal("payment", date, description, [[owed_account, -cents], [system("bank"), -cents]]))
    end

    def lock(statement)
      FinancialStatementLock.call(statement, user: @approver)
      # The accounting run too, as the Lock button on the allocation screen does: nobody re-runs a published quarter by accident
      statement.accounting_allocation_run.update_column(:locked, true)
    end

    # The newest quarter's loose ends: what keeps a real set of statements from being locked
    def plant_issues(from, quarter_end)
      AccountEntry.create!(entity: @entity, fund: @fund, entry_type: UNMAPPED[0], name: UNMAPPED[1], reporting_date: quarter_end, amount_cents: @market.cents(75_000), notes: NOTE)
      bank = system("bank")
      accrued = account("Accrued expenses")
      valuer, adjustment, courier = [180_000, 2_500_000, 4_500].map { |rupees| @market.cents(rupees) }
      submit(journal("payment", from + 40.days, "Valuer's fee paid", [[accrued, -valuer], [bank, -valuer]]))
      journal("journal", quarter_end, "Auditor's valuation adjustment, figures awaited",
              [[system("fv_adjustment"), -adjustment], [system("unrealised_gain"), -adjustment]])
      refused = submit(journal("payment", from + 30.days, "Courier charges", [[accrued, -courier], [bank, -courier]]))
      done!(FundLedgerJournalAction.reject(refused, user: @approver, reason: "Paid from the manager's account, not the fund's"))
    end

    # ---------- Journals, through the screens' own actions: one person prepares, the other approves ----------

    def journal(kind, date, description, lines)
      # Who prepared a record is remembered for the length of a request; each journal here stands for its own request
      ApprovalMakerCache.reset
      attributes = lines.each_with_index.to_h { |(target, cents), i| [i.to_s, { financial_statement_account_id: target.id, amount_cents: cents }] }
      record = FundLedgerJournal.new(fund: @fund, entity_id: @entity.id)
      done!(FundLedgerJournalAction.save(record, { kind:, journal_date: date, description:, lines_attributes: attributes }, user: @maker))
    end

    def submit(record) = done!(FundLedgerJournalAction.submit(record, user: @maker))
    def approve(record) = done!(FundLedgerJournalAction.approve(submit(record), user: @approver))

    def done!(result)
      raise "#{@fund.name}, journal \"#{result.journal.description}\": #{result.error}" unless result.ok?

      result.journal
    end
  end
end
