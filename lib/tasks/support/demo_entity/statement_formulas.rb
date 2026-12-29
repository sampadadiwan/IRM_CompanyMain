class DemoEntity
  # The figures the PCAP and ILPA statements print (TemplateDesk's files), as "Reporting" formulas that run after
  # FundBook::FORMULAS. A template field `reporting_quarterly_management_fees` reads the entry "Quarterly Management Fees";
  # `reporting_fund_quarterly_...` reads the fund total, which the engine makes from the folios by itself.
  #
  # Entry type "Reporting" on purpose: the quarter close adds up every "Expense" and "Income" entry, so a summary with one of
  # those types would be counted a second time.
  #
  # The rule every folio obeys, in each period (checked by #checks):
  #   opening + called - paid out - expenses + other income + gains = closing
  # "Closing" is the quarter close's own Closing Capital. It counts calls not yet paid, so contributions are amounts CALLED.
  module StatementFormulas
    TYPE = "Reporting".freeze
    # Row on the statement => the fund's entries in it. Rows named like their entry are in SAME_NAME.
    FEES = ["Management Fee", "GST on Management Fee"].freeze
    SET_UP = ["Fund Set-up Costs"].freeze
    RENAMED = { "Broken Deal Expenses" => ["Broken Deal Costs"], "Custody Fees" => ["Custody and Fund Accounting"], "Other Expenses" => ["Trustee Fees"] }.freeze
    # Costs this firm never has are listed too: the statement shows them as zero, not as blanks
    SAME_NAME = ["Audit Fees", "Legal and Professional Fees", "Bank Charges", "Director Fees", "Exchange Gain Loss Net", "Insurance Expenses",
                 "Miscellaneous Expenses", "Office and Administration Expenses", "Organisational Expenses", "Postage and Courier Charges",
                 "Printing and Stationery Expense", "Registration and License Fees", "Tax Related Expenses", "Travelling Expenses"].freeze
    # "Miscelleneous" is how the template's field is spelt
    INCOME = { "Income from Temporary Investments" => ["Interest on Fixed Deposits"], "Miscelleneous Income" => ["Equalisation Interest (Second Close)", "Interest and Fees on Loans"] }.freeze

    # Column => [the helper that adds entries up, first day (nil: from the start), opening balance]
    PERIODS = {
      "Quarterly" => ["quarterly", "@end_date.beginning_of_quarter", "@capital_account_opening_balance"],
      "YTD" => ["year_to_date", "@start_of_financial_year", "@ytd_capital_account_opening_balance"],
      "Since Inception" => ["since_inception", nil, "0"]
    }.freeze

    module_function

    # [name, rule type, entry type, roll up?, formula], as FundBook::FORMULAS
    def all = [*balances, *PERIODS.flat_map { |period, how| movements(period, *how) }, *ending]

    # Balances and running totals on the last day
    def balances
      closing = ->(day) { "capital_commitment.on_date('Closing Capital', 'Capital Account', #{day})" }
      [entry("Capital Account Opening Balance", closing.call("@end_date.beginning_of_quarter - 1")),
       entry("YTD Capital Account Opening Balance", closing.call("@start_of_financial_year - 1")),
       entry("Capital Account Closing Balance", closing.call("@end_date")),
       entry("Commitment non cash", "capital_commitment.capital_distribution_payments.where(completed: true, payment_date: ..@end_date).sum(:reinvestment_with_fees_cents)"),
       entry("Contribution as on date cash and non cash", "#{called(nil)} + @commitment_non_cash"),
       entry("Distribution as on date", paid_out(nil)),
       entry("Distribution as on date cash and non cash", "@distribution_as_on_date + @commitment_non_cash"),
       entry("Called not yet received", "#{called(nil)} - capital_commitment.capital_remittance_payments.where(payment_date: ..@end_date).sum(:amount_cents)")]
    end

    # One column of the statement. The order matters: @quarterly_... is the result of an earlier formula.
    def movements(period, helper, from, opening)
      at = "@#{period.parameterize.underscore}_"
      sum = ->(names, type) { "capital_commitment.#{helper}(#{names.inspect}, '#{type}', @start_date, @end_date)" }
      costs = [*SAME_NAME, *RENAMED.values.flatten]
      [entry("#{period} Change in Contribution", called(from)),
       entry("#{period} Change in Distribution", paid_out(from)),
       entry("#{period} Total Cash Flow", "#{at}change_in_contribution - #{at}change_in_distribution"),
       entry("#{period} Management Fees", sum.call(FEES, "Expense")),
       entry("#{period} Setup Fees", sum.call(SET_UP, "Expense")),
       entry("#{period} Operating Expenses", sum.call(costs, "Expense")),
       ["#{period} costs by name", "GenerateAccountEntryMultiple", TYPE, false, sum.call(SAME_NAME, "Expense")],
       *RENAMED.map { |row, names| entry("#{period} #{row}", sum.call(names, "Expense")) },
       *INCOME.map { |row, names| entry("#{period} #{row}", sum.call(names, "Income")) },
       entry("#{period} Total Expenses", "#{at}management_fees + #{at}setup_fees + #{at}operating_expenses"),
       entry("#{period} Other Income", sum.call(INCOME.values.flatten, "Income")),
       entry("#{period} Net Operating Income Expense", "#{at}total_expenses - #{at}other_income"),
       entry("#{period} Investable Capital", "#{at}change_in_contribution - #{at}total_expenses"),
       # What is left to reach the closing balance. It includes the small re-sharing between folios when a commitment changes.
       entry("#{period} Net Gain", "@capital_account_closing_balance - #{opening} - #{at}total_cash_flow + #{at}net_operating_income_expense"),
       entry("#{period} Realized Gain", "@fund.portfolio_investments.where(investment_date: #{from}..@end_date).sells.sum(:gain_cents) * capital_commitment.percentage / 100"),
       entry("#{period} Unrealized Gain", "#{at}net_gain - #{at}realized_gain")]
    end

    # Value per unit, and what the investor would get after carry. The demo funds have no catch-up.
    def ending
      [entry("NAV", "@units > 0 ? @capital_account_closing_balance / @units : 0"),
       entry("Net distributable amount per investor", "@capital_account_closing_balance"),
       entry("Catch up", "0"),
       entry("Carry", "capital_commitment.on_date('Estimated Carry', 'NAV', @end_date)"),
       entry("Net distributable proceeds", "@net_distributable_amount_per_investor - @catch_up - @carry")]
    end

    def entry(name, formula) = [name, "GenerateAccountEntry", TYPE, false, formula]
    def called(from) = "capital_commitment.capital_remittances.where(remittance_date: #{from}..@end_date).sum(:call_amount_cents)"
    def paid_out(from) = "capital_commitment.capital_distribution_payments.where(completed: true, payment_date: #{from}..@end_date).sum(:net_payable_cents)"

    # [what, ok?] for one fund: read back from the entries, over every quarter closed
    def checks(fund, last_close)
      figures = figures(fund)
      folios, totals = figures.partition { |(folio, _), _| folio }.map(&:to_h)
      off = folios.reject { |_, row| PERIODS.keys.all? { |period| ties?(row, period) } }.keys
      wrong_totals = totals.reject { |(_, date), total| total.all? { |name, cents| name == "NAV" || near?(cents, folios.sum { |(_, day), row| day == date ? row[name].to_d : 0 }, 1_000) } }.keys
      missing = folios.values.flat_map { |row| fields - row.keys }.uniq
      gain = gain_from_records(fund, last_close)
      [["statements: opening plus movements gives closing, #{folios.size} folio quarters#{" (fails: #{off.first(5)})" if off.any?}", folios.any? && off.empty?],
       ["statements: fund totals are the folios added up#{" (fails: #{wrong_totals.map(&:last)})" if wrong_totals.any?}", totals.any? && wrong_totals.empty?],
       ["statements: no figure is missing#{" (missing: #{missing.first(5).join(', ')})" if missing.any?}", missing.empty?],
       ["statements: gains since inception equal the portfolio's own", near?(totals.dig([nil, last_close], "Since Inception Net Gain"), gain, 10_000)]]
    end

    # {[folio or nil for the fund, date] => {entry name => cents}}. Only the columns needed: the table is large.
    def figures(fund)
      AccountEntry.where(fund_id: fund.id, entry_type: TYPE).pluck(:capital_commitment_id, :reporting_date, :name, :amount_cents)
                  .each_with_object({}) { |(folio, date, name, cents), all| (all[[folio, date]] ||= {})[name] = cents }
    end

    # Every entry name the formulas make
    def fields
      @fields ||= all.reject { |_, rule_type| rule_type == "GenerateAccountEntryMultiple" }.map(&:first) + PERIODS.keys.product(SAME_NAME).map { |pair| pair.join(" ") }
    end

    # The lines as the statement prints them, not as the formulas made them
    def ties?(row, period)
      opening = { "Quarterly" => row["Capital Account Opening Balance"], "YTD" => row["YTD Capital Account Opening Balance"] }.fetch(period, 0)
      line = ->(name) { row["#{period} #{name}"].to_d }
      costs = [*SAME_NAME, *RENAMED.keys, "Management Fees", "Setup Fees"].sum { |name| line.call(name) }
      income = INCOME.keys.sum { |name| line.call(name) }
      ending = opening.to_d + line.call("Change in Contribution") - line.call("Change in Distribution") - costs + income +
               line.call("Realized Gain") + line.call("Unrealized Gain")
      near?(ending, row["Capital Account Closing Balance"], 1_000)
    end

    # The other route: value over cost of what is held, plus the gain on what was sold
    def gain_from_records(fund, date)
      fund.aggregate_portfolio_investments.sum { |holding| holding.as_of(date).unrealized_gain_cents.to_d } +
        fund.portfolio_investments.where(investment_date: ..date).sells.sum(:gain_cents)
    end

    def near?(one, other, cents) = (one.to_d - other.to_d).abs < cents
  end
end
