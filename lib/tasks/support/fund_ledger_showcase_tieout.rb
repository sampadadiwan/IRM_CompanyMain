# Tick and tie: every ledger transaction of a fund against what its source screens actually DISPLAY.
#
#   bin/rails fund_ledger:showcase_tieout FUND_ID=395 USER_ID=413
#
# For each transaction the Day book shows since the ledger start date (opening balance, calls, collections,
# distributions, trades, the valuation change, uploaded entries, journals) it opens the page(s) a user would open to
# check it — the capital call and its remittances, the distribution payments, the portfolio investment, the account
# entry and the Mapping rules, the journal — as the fund's user, reads the figures off the rendered HTML (never the
# model attributes), and ticks each ledger line against the on-screen figure that justifies it.
#
# Read only: GET requests only, nothing is written. Refuses production. Prints one table per transaction and a total;
# #run returns the number of lines that don't tie (the rake task exits non-zero on any).
#
# Built for the showcase fund (lib/tasks/support/fund_ledger_showcase_fund.rb) — see
# docs/operations/fund_ledger_showcase_tieout.md for what it found and why.
class FundLedgerShowcaseTieout
  include Warden::Test::Helpers

  Row = Struct.new(:line, :url, :label, :screen, :ledger, :ok, keyword_init: true)
  # Rupees with or without the ₹ sign, Indian or Western grouping, a minus sign or brackets
  # The fee row types that come off a payment's income (Net Income = Income − these)
  INCOME_DEDUCTIONS = %w[Tax Expense].freeze
  MONEY = /\A\(?-?₹?-?[\d,]+(\.\d+)?\)?\z/

  attr_reader :results

  def initialize(fund:, user:, to: nil, out: $stdout)
    raise "fund_ledger:showcase_tieout never runs in production" if Rails.env.production?

    @fund = fund
    @user = user
    @out = out
    @setting = fund.fund_ledger_setting
    @to = to || FinancialStatement.where(fund_id: fund.id).maximum(:end_date) || Time.zone.today
    @names = FinancialStatementAccount.where(fund_id: fund.id).pluck(:id, :name).to_h
    @types = FinancialStatementAccount.where(fund_id: fund.id).pluck(:id, :account_type).to_h
    @pages = {}
    @results = []
  end

  # Ticks every transaction; returns the number of lines that don't tie
  def run
    Warden.test_mode!
    @session = ActionDispatch::Integration::Session.new(Rails.application)
    # The host the app answers to (config.hosts) and HTTPS where it forces SSL (staging: dev.altconnects.com)
    @session.host! ENV.fetch("TIEOUT_HOST", "localhost")
    @session.https! if Rails.application.config.force_ssl
    transactions.each do |txn|
      rows = tie(txn)
      @results << [txn, rows]
      print_txn(txn, rows)
    end
    # The roll-ups people read first — the fund page and each commitment page — against the records and the ledger
    totals = totals_checks
    @results << [Struct.new(:date, :label, :kind).new(@to, "Fund and commitment totals", "totals"), totals]
    print_txn(@results.last.first, totals)
    lines = @results.sum { |_t, rows| rows.size }
    failed = @results.sum { |_t, rows| rows.count { |r| !r.ok } }
    @out.puts "\n#{@results.size} transactions · #{lines} lines · #{lines - failed} ✓ · #{failed} ✗"
    failed
  ensure
    Warden.test_reset!
  end

  private

  # ---- the ledger side: the Day book's transactions (records, entries, journals and the valuation change) ----

  def transactions
    context = FundLedgerContext.new(@fund, @setting)
    FundLedgerDayBook.new(context, from: @setting.go_live_date - 1, to: @to).rows.map(&:txn)
  end

  def tie(txn)
    case txn.kind
    when "capital_call" then tie_call(txn)
    when "collection" then tie_collection(txn)
    when "distribution" then tie_distribution(txn)
    when "trade" then tie_trade(txn)
    when "valuation" then tie_valuation(txn)
    when "entries" then tie_entry(txn)
    when "journal" then tie_journal(txn)
    else [Row.new(line: txn.label, url: "—", label: "no source screen known", screen: nil, ledger: nil, ok: false)]
    end
  end

  # ---- capital call: the call page (Call Amount, Other Fees) and each remittance's Other Fees rows ----

  def tie_call(txn)
    call = CapitalCall.find(txn.source.last)
    url = "/capital_calls/#{call.id}"
    called = money_after(url, "Call Amount")
    other = money_after(url, "Other Fees", optional: true) || 0
    fee_rows = call.capital_remittances.order(:id).flat_map { |r| fee_rows("/capital_remittances/#{r.id}", "Other Fees", "Collected Amount") }
    rows = []
    txn.lines.each do |line|
      name = @names[line.account_id]
      amount = line.amount_cents.to_d.abs / 100
      rows << if line.note.to_s.start_with?("split:")
                # The adjustment moves the named fee: its rows on the remittance pages
                fee = line.note[/"([^"]+)"/, 1]
                total = fee_rows.select { |row| row[:name] == fee }.sum { |row| row[:amount] }
                rem_urls = call.capital_remittances.order(:id).map { |r| "/capital_remittances/#{r.id}" }.join(", ")
                row(name, rem_urls, "Other Fees · #{fee} (all remittances)", total, amount)
              elsif line.note == "other fees"
                moved = txn.lines.select { |l| l.note.to_s.start_with?("split:") }.sum { |l| l.amount_cents.to_d.abs / 100 }
                row(name, url, "Other Fees − what the adjustment moves", other - moved, amount)
              elsif line.account_id == system_account("drawdown_receivable")
                row(name, url, "Call Amount + Other Fees", called + other, amount)
              else
                row(name, url, "Call Amount", called, amount)
              end
    end
    # The call's own total agrees with what its remittance pages list
    rows << row("(check) Other Fees on the call = the remittances' fee rows", url, "Other Fees", other, fee_rows.sum { |r| r[:amount] })
    # The call page's Other Fees by name against the same fee's rows on the remittance pages
    by_name = breakdown_box(url, "#capital_call_other_fees_breakdown")
    fee_rows.group_by { |r| r[:name] }.each do |fee, fees|
      rows << row("(check) call's Other Fees · #{fee} = remittances' rows", url, "Other Fees · #{fee}", by_name[fee], fees.sum { |r| r[:amount] })
    end
    # Each remittance page adds up: Collected = its payments; Due = Call + Other Fees − Collected
    collected_total = 0
    call.capital_remittances.order(:id).each do |r|
      rurl = "/capital_remittances/#{r.id}"
      collected = money_after(rurl, "Collected Amount")
      collected_total += collected
      paid = table_rows(rurl, ["Amount", "Payment Date"]).sum { |cells| money(cells["Amount"]) }
      rows << row("(check) #{r.investor_name}: Collected = its payments", rurl, "Collected Amount", collected, paid)
      rows << row("(check) #{r.investor_name}: Due = Call + Other − Collected", rurl, "Due Amount", money_after(rurl, "Due Amount"),
                  money_after(rurl, "Call Amount") + (money_after(rurl, "Other Fees", optional: true) || 0) - collected)
    end
    rows << row("(check) Collected on the call = the remittances'", url, "Collected Amount", money_after(url, "Collected Amount"), collected_total)
  end

  # ---- collection: the payments listed on the call's remittance pages, on that date ----

  def tie_collection(txn)
    call = CapitalCall.find(txn.source.last)
    payments = call.capital_remittances.order(:id).flat_map do |r|
      table_rows("/capital_remittances/#{r.id}", ['Amount', 'Payment Date']).map { |cells| { amount: money(cells["Amount"]), date: cells["Payment Date"], url: "/capital_remittances/#{r.id}" } }
    end
    on_date = payments.select { |p| p[:date] == I18n.l(txn.date) }
    paid = on_date.sum { |p| p[:amount] }
    urls = on_date.pluck(:url).uniq.join(", ")
    txn.lines.map { |line| row(@names[line.account_id], urls.presence || "—", "Remittance Payments · Amount on #{I18n.l(txn.date)}", paid, line.amount_cents.to_d.abs / 100) }
  end

  # ---- distribution: each payment page (Gross / Net Payable, the fee rows by type, the Distribution Type field) ----

  def tie_distribution(txn)
    dist = CapitalDistribution.find(txn.source.last)
    payments = dist.capital_distribution_payments.where(completed: true, payment_date: txn.date).order(:id).map do |p|
      url = "/capital_distribution_payments/#{p.id}"
      { url:, investor: p.investor_name, gross: money_after(url, "Gross Payable"), net: money_after(url, "Net Payable"),
        # The page shows Net Income only when fee rows change it; otherwise it is the Income shown
        income: money_after(url, "Income"), net_income: money_after(url, "Net Income", optional: true) || money_after(url, "Income"),
        fees: fee_rows(url, "Other Account Entries", "Net Income", width: 4) + fee_rows(url, "Reinvestment Account Entries", "Net Reinvestment", width: 4),
        type: text_after(url, "Distribution Type", optional: true) }
    end
    sum = ->(key) { payments.sum { |p| p[key] } }
    by_type = ->(type) { payments.sum { |p| p[:fees].select { |f| f[:type] == type }.sum { |f| f[:amount] } } }
    urls = payments.pluck(:url).join(", ")
    rows = txn.lines.map do |line|
      name = @names[line.account_id]
      amount = line.amount_cents.to_d.abs / 100
      case line.note.to_s
      when "gross" then row(name, urls, "Gross Payable (sum)", sum.call(:gross), amount)
      when "paid (net)" then row(name, urls, "Net Payable (sum)", sum.call(:net), amount)
      when "tax withheld" then row(name, urls, "Other Account Entries · Tax (sum)", by_type.call("Tax"), amount)
      when "reinvested" then row(name, urls, "Reinvestment Account Entries (sum)", by_type.call("Reinvestment"), amount)
      when "deducted from distribution" then row(name, urls, "Other Account Entries · Expense (sum)", by_type.call("Expense"), amount)
      when /\Asplit: Expense fee "(.+)"\z/
        fee = Regexp.last_match(1)
        row(name, urls, "Other Account Entries · #{fee} (sum)", payments.sum { |p| p[:fees].select { |f| f[:name] == fee }.sum { |f| f[:amount] } }, amount)
      when /\Asplit: "(.+)" = "(.+)"\z/
        value = Regexp.last_match(2)
        matching = payments.select { |p| p[:type] == value }
        row(name, matching.map { |p| p[:url] }.join(", ").presence || urls, "Gross Payable where Distribution Type = #{value}", matching.sum { |p| p[:gross] }, amount)
      else row(name, urls, "(no rule for line note #{line.note.inspect})", nil, amount)
      end
    end
    # Each payment page adds up: Net Payable = Gross − every fee row kept back; Net Income = Income − Tax − Expense rows
    payments.each do |p|
      kept = p[:fees].sum { |f| f[:amount] }
      rows << row("(check) #{p[:investor]}: Net = Gross − fee rows", p[:url], "Net Payable", p[:net], p[:gross] - kept)
      taxes = p[:fees].select { |f| INCOME_DEDUCTIONS.include?(f[:type]) }.sum { |f| f[:amount] }
      rows << row("(check) #{p[:investor]}: Net Income = Income − Tax − Expense", p[:url], "Net Income", p[:net_income], p[:income] - taxes)
    end
    # The distribution page agrees with its payments
    durl = "/capital_distributions/#{dist.id}"
    rows << row("(check) Gross Distribution = payments' Gross Payable", durl, "Gross Distribution", money_after(durl, "Gross Distribution", last: true), sum.call(:gross))
    rows << row("(check) Net Distribution = payments' Net Payable", durl, "Net Distribution", money_after(durl, "Net Distribution", last: true), sum.call(:net))
    # "Kept back from the gross" on the distribution page: each fee, by name, against its rows on the payment pages
    kept = breakdown_box(durl, "#capital_distribution_deductions")
    payments.flat_map { |p| p[:fees] }.group_by { |f| f[:name] }.each do |fee, fees|
      rows << row("(check) Kept back · #{fee} = payments' rows", durl, "Kept back from the gross · #{fee}", kept[fee], fees.sum { |f| f[:amount] })
    end
    rows
  end

  # A page's breakdown box — the distribution's "Kept back from the gross", the call's Other Fees by name: { fee name => amount }
  def breakdown_box(url, selector)
    box = doc(url).at_css(selector)
    return {} unless box

    box.css(".d-flex").to_h do |row|
      spans = row.css("> span")
      # a kept-back amount is shown in brackets: as a positive amount
      [spans[0].children.first.text.strip, money(spans[1].text)&.abs]
    end
  end

  # ---- trade: the portfolio investment page (Amount; a sale's Cost of Sold, Gain and Exit cost) ----

  def tie_trade(txn)
    pi = PortfolioInvestment.find(txn.source.last)
    url = "/portfolio_investments/#{pi.id}"
    amount_on_screen = money_after(url, "Amount")
    sale = pi.quantity.negative?
    cost = sale ? money_after(url, "Cost of Sold").abs : nil
    gain = sale ? money_after(url, "Gain") : nil
    exit_cost = sale ? (money_after(url, "Exit cost", optional: true) || 0) : 0
    txn.lines.map do |line|
      name = @names[line.account_id]
      amount = line.amount_cents.to_d.abs / 100
      if !sale then row(name, url, "Amount", amount_on_screen, amount)
      elsif line.note.to_s.include?("exit_cost") then row(name, url, "Exit cost", exit_cost, amount)
      elsif line.account_id == system_account("bank") then row(name, url, "Amount − Exit cost", amount_on_screen - exit_cost, amount)
      elsif line.account_id == system_account("investments_cost") then row(name, url, "Cost of Sold", cost, amount)
      else row(name, url, "Gain", gain, amount)
      end
    end
  end

  # ---- valuation change: the holdings' Unrealized Gain on their purchase pages, against the opening journal ----

  def tie_valuation(txn)
    buys = PortfolioInvestment.where(fund_id: @fund.id, conversion_date: nil).where("quantity > 0").order(:id)
    unrealised = buys.sum { |pi| money_after("/portfolio_investments/#{pi.id}", "Unrealized Gain", optional: true) || 0 }
    opening_url = "/fund_ledger_journals/#{FundLedgerJournal.find_by(fund_id: @fund.id, kind: 'opening')&.id}"
    opening = journal_lines(opening_url).find { |l| l[:account] == @names[system_account("fv_adjustment")] }&.dig(:amount) || 0
    urls = buys.map { |pi| "/portfolio_investments/#{pi.id}" }.join(", ")
    txn.lines.map do |line|
      row(@names[line.account_id], "#{urls}; #{opening_url}", "Σ Unrealized Gain − opening Fair value adjustment", unrealised - opening, line.amount_cents.to_d.abs / 100)
    end + holding_checks(txn)
  end

  # Per holding: the explain panel's paper gain at the opening and end dates against the same figure worked out from the
  # source screens — quantity from the purchase / sale pages dated by then, the price from the valuation page in effect,
  # the cost per share from the holding page (Avg Cost Per Share); not valued yet = carried at cost, no gain. At the end
  # date the holding page's own Unrealized Gain is checked too when nothing was bought, sold or valued after it.
  def holding_checks(txn)
    _kind, since, to = txn.key.split(":")
    since = Date.parse(since)
    to = Date.parse(to)
    panel_url = "/fund_ledger_transactions/explain?fund_id=#{@fund.id}&txn=#{CGI.escape(txn.key)}"
    panel = panel_holdings(panel_url)
    AggregatePortfolioInvestment.where(fund_id: @fund.id).includes(:portfolio_company).flat_map do |holding|
      name = holding.portfolio_company.investor_name
      shown = panel[name]
      holding_url = "/aggregate_portfolio_investments/#{holding.id}"
      rows = [[since, 2], [to, 4]].map do |date, cell|
        gain, urls = screen_gain(holding, date)
        row("(check) #{name}: paper gain at #{date}", "#{panel_url}; #{holding_url}; #{urls.join(', ')}", "quantity × (Per Share Value − Avg Cost Per Share)",
            gain, shown && money(shown[cell]))
      end
      later = holding.portfolio_investments.exists?(investment_date: (to + 1)..) ||
              Valuation.exists?(investment_instrument_id: holding.investment_instrument_id, valuation_date: (to + 1)..)
      unless later
        rows << row("(check) #{name}: holding page Unrealized Gain = panel at #{to}", "#{holding_url}; #{panel_url}", "Unrealized Gain",
                    money_after(holding_url, "Unrealized Gain"), shown && money(shown[4]))
      end
      rows
    end
  end

  # The panel's holdings table: { company => [cells] }, the company being the first link in the first cell.
  # A release without the panel answers 404: its checks then show ✗ (nothing on the screen) instead of stopping the run
  def panel_holdings(url)
    html = panel_doc(url)
    return {} unless html

    table = html.css("table").find { |t| t.css("thead th").first&.text&.squish == "Holding" }
    return {} unless table

    table.css("tbody tr").each_with_object({}) do |tr, out|
      cells = tr.css("td")
      company = cells.first&.at_css("a")&.text&.squish
      out[company] = cells.map { |td| td.text.squish } if company
    end
  end

  # The panel page, or nil (with a note) when this release doesn't have it
  def panel_doc(url)
    doc(url)
  rescue RuntimeError => e
    @out.puts "  ! #{e.message}"
    nil
  end

  # A holding's paper gain at a date from the screens: [gain, the urls read]
  def screen_gain(holding, date)
    format = I18n.t("date.formats.default")
    trades = holding.portfolio_investments.order(:id).map { |pi| "/portfolio_investments/#{pi.id}" }
    quantity = trades.sum do |url|
      dated = Date.strptime(text_after(url, "Investment Date"), format)
      dated <= date ? lines(url)[lines(url).index("Quantity") + 1].to_d : 0
    end
    valuation = Valuation.where(investment_instrument_id: holding.investment_instrument_id, valuation_date: ..date).order(:valuation_date, :id).last
    holding_url = "/aggregate_portfolio_investments/#{holding.id}"
    return [0.to_d, trades + [holding_url]] if quantity.zero? || valuation.nil?

    valuation_url = "/valuations/#{valuation.id}"
    price = text_after(valuation_url, "Per Share Value").to_d
    [quantity * (price - money_after(holding_url, "Avg Cost Per Share")), trades + [holding_url, valuation_url]]
  end

  # ---- uploaded entry: the account entry page (Amount) and the Mapping rules row that places it ----

  def tie_entry(txn)
    _kind, type, name = txn.source
    entries = AccountEntry.where(fund_id: @fund.id, capital_commitment_id: nil, deleted_at: nil, entry_type: type, name:, reporting_date: txn.date).order(:id)
    urls = entries.map { |e| "/account_entries/#{e.id}" }
    on_screen = urls.sum { |u| money_after(u, "Amount") }
    rules_url = "/financial_statement_mappings?fund_id=#{@fund.id}&view=rules"
    rule = table_rows(rules_url, ["Entry type", "Name", "Goes to"]).find { |c| c["Entry type"] == type && [name, "(any name)"].include?(c["Name"]) }
    rows = txn.lines.map do |line|
      account = @names[line.account_id]
      if line.note == "offset account"
        row(account, "#{urls.join(', ')}; #{rules_url}", "Amount (other side: #{rule&.dig('Other side') || 'the account\'s offset account'})", on_screen.abs, line.amount_cents.to_d.abs / 100)
      else
        row(account, urls.join(", "), "Amount", on_screen.abs, line.amount_cents.to_d.abs / 100)
      end
    end
    rows << Row.new(line: "(check) mapping rule #{type} · #{name}", url: rules_url, label: "Goes to", screen: rule&.dig("Goes to"),
                    ledger: @names[txn.lines.first.account_id], ok: rule&.dig("Goes to") == @names[txn.lines.first.account_id])
  end

  # ---- journal: the journal page's lines (account, Debit / Credit) ----

  def tie_journal(txn)
    url = "/fund_ledger_journals/#{txn.source.last}"
    on_screen = journal_lines(url)
    txn.lines.map do |line|
      account = @names[line.account_id]
      side = FundLedgerLegs.debit?(@types[line.account_id], line.amount_cents.to_d) ? "Debit" : "Credit"
      found = on_screen.find { |l| l[:account] == account && l[:side] == side && l[:amount] == line.amount_cents.to_d.abs / 100 }
      found ||= on_screen.find { |l| l[:account] == account && l[:side] == side }
      row(account, url, side, found&.dig(:amount), line.amount_cents.to_d.abs / 100)
    end + (FundLedgerJournal.find(txn.source.last).kind == "opening" ? opening_checks(txn) : [])
  end

  # The opening balance against the records CapHive holds from before the ledger start date: the bank statement
  # balance uploaded for that date, the calls collected, the holdings bought and their valuation on that date.
  # Lines with no such record (accrued expenses, accumulated P&L) come only from the audited balance sheet the journal
  # was typed from — the journal page itself is their screen
  def opening_checks(txn)
    eve = txn.date
    amount_on = lambda do |kind|
      line = txn.lines.find { |l| l.account_id == system_account(kind) }
      line ? line.amount_cents.to_d.abs / 100 : 0
    end
    rows = []
    # Bank: the uploaded statement balance for the go-live eve
    bank = AccountEntry.where(fund_id: @fund.id, capital_commitment_id: nil, deleted_at: nil, entry_type: "Cash In Hand", reporting_date: eve).first
    if bank
      burl = "/account_entries/#{bank.id}"
      rows << row("(check) opening bank = bank statement balance #{I18n.l(eve)}", burl, "Amount", money_after(burl, "Amount"), amount_on.call("bank"))
    end
    # Unit capital: what the calls before go-live collected (their call pages)
    calls = CapitalCall.where(fund_id: @fund.id).where(due_date: ..eve).order(:id)
    rows << row("(check) opening unit capital = calls collected before go-live", calls.map { |c| "/capital_calls/#{c.id}" }.join(", "),
                "Collected Amount (sum)", calls.sum { |c| money_after("/capital_calls/#{c.id}", "Collected Amount") }, amount_on.call("contributions"))
    # Investments at cost, and their fair value over cost on the eve (the valuation page × shares bought − cost)
    buys = PortfolioInvestment.where(fund_id: @fund.id, conversion_date: nil, investment_date: ..eve).where("quantity > 0").order(:id)
    cost = buys.sum { |pi| money_after("/portfolio_investments/#{pi.id}", "Amount") }
    rows << row("(check) opening investments = purchases before go-live", buys.map { |pi| "/portfolio_investments/#{pi.id}" }.join(", "), "Amount (sum)", cost, amount_on.call("investments_cost"))
    vurls = []
    fair = buys.sum do |pi|
      valuation = Valuation.where(investment_instrument_id: pi.investment_instrument_id, valuation_date: ..eve).order(:valuation_date).last
      vurls << "/valuations/#{valuation.id}"
      money_after(vurls.last, "Per Share Value") * money_after("/portfolio_investments/#{pi.id}", "Quantity")
    end
    rows << row("(check) opening fair value adjustment = valuation × shares − cost", vurls.join(", "), "Per Share Value × Quantity − Amount", fair - cost,
                amount_on.call("fv_adjustment"))
  end

  # ---- totals: each commitment page against its remittances and payments; the fund page against the commitments;
  #      the ledger's capital and distribution balances against those pages ----

  def totals_checks
    rows = []
    sums = Hash.new(0)
    commitment_urls = CapitalCommitment.where(fund_id: @fund.id).order(:id).map { |c| "/capital_commitments/#{c.id}" }.join(", ")
    CapitalCommitment.where(fund_id: @fund.id).order(:id).each do |c|
      url = "/capital_commitments/#{c.id}"
      rem_urls = CapitalRemittance.where(capital_commitment_id: c.id).order(:id).map { |r| "/capital_remittances/#{r.id}" }
      pay_urls = CapitalDistributionPayment.where(capital_commitment_id: c.id).order(:id).map { |p| "/capital_distribution_payments/#{p.id}" }
      figures = { committed: money_after(url, "Committed Amount"), called: money_after(url, "Called Amount"),
                  collected: money_after(url, "Collected Amount"), distributed: money_after(url, "Distributed Amount") }
      figures.each { |k, v| sums[k] += v }
      rows << row("(check) #{c.investor_name}: Called = its remittances' Call Amount", url, "Called Amount", figures[:called],
                  rem_urls.sum { |u| money_after(u, "Call Amount") })
      rows << row("(check) #{c.investor_name}: Collected = its remittances'", url, "Collected Amount", figures[:collected],
                  rem_urls.sum { |u| money_after(u, "Collected Amount") })
      rows << row("(check) #{c.investor_name}: Distributed = its payments' Gross", url, "Distributed Amount", figures[:distributed],
                  pay_urls.sum { |u| money_after(u, "Gross Payable") })
    end
    # The fund page's cards are in crores, two decimals: compare at that precision
    furl = "/funds/#{@fund.id}"
    { "Committed" => :committed, "Called" => :called, "Collected" => :collected, "Distributed" => :distributed }.each do |card, key|
      on_card = crores_before(furl, card)
      rows << row("(check) fund #{card} card = commitments' (₹ Cr)", furl, card, on_card, (sums[key] / 10_000_000).round(2))
    end
    # The ledger: unit capital = what the commitments were called + reinvested; distributions = what they were paid out
    balance = ->(kind) { ledger_balance(system_account(kind)) }
    reinvested = @results.flat_map { |t, _r| t.respond_to?(:lines) ? t.lines : [] }
                         .select { |l| l.note == FundLedgerLegs::DISTRIBUTION_PARTS[:reinvested] }.sum { |l| l.amount_cents.to_d / 100 }
    rows << row("(check) ledger Unit capital = commitments' Called + reinvested", commitment_urls, "Σ Called Amount + Σ reinvested",
                sums[:called] + reinvested, balance.call("contributions"))
    distributed = -balance.call("distributions") - ledger_balance(account_named("Return of capital"))
    rows << row("(check) ledger distributions (incl. Return of capital) = commitments' Distributed", commitment_urls,
                "Σ Distributed Amount", sums[:distributed], distributed)
  end

  # An account's balance over every transaction ticked, in its natural sign (rupees)
  def ledger_balance(account_id)
    return 0 if account_id.nil?

    @results.sum { |t, _r| t.respond_to?(:lines) ? t.lines.select { |l| l.account_id == account_id }.sum { |l| l.amount_cents.to_d } : 0 } / 100
  end

  def account_named(name) = @names.key(name)

  # A stats card's figure, which sits on the line before its label: "₹5.00 Cr" → 5.0
  def crores_before(url, label)
    all = lines(url)
    index = all.index(label)
    index && all[index - 1].gsub(/[^\d.]/, "").to_d
  end

  # ---- reading the screens ----

  def row(line, url, label, screen, ledger)
    ok = !screen.nil? && !ledger.nil? && (screen.to_d - ledger.to_d).abs < 0.005
    Row.new(line:, url:, label:, screen:, ledger:, ok:)
  end

  def system_account(kind) = FundLedgerSystemAccount.find_by(fund_id: @fund.id, kind:)&.financial_statement_account_id

  # The page's visible text as trimmed, non-empty lines (cached per URL)
  def lines(url)
    doc(url)
    @pages[url][:lines]
  end

  def doc(url)
    @pages[url] ||= begin
      login_as @user, scope: :user
      @session.get url
      raise "#{url} answered #{@session.response.status}" unless @session.response.status == 200

      html = Nokogiri::HTML(@session.response.body)
      html.css("script, style, template").each(&:remove)
      text = html.css("body").text.split("\n").map(&:strip).reject(&:empty?)
      { html:, lines: text }
    end
    @pages[url][:html]
  end

  def money(text)
    return nil if text.blank?

    clean = text.to_s.strip
    negative = clean.include?("-") || clean.start_with?("(")
    value = clean.gsub(/[^\d.]/, "").to_d
    negative ? -value : value
  end

  # The first money figure after a line that reads exactly `label`
  # last: the last such line (a page whose stats cards above repeat the label, the figure before it)
  def money_after(url, label, optional: false, last: false)
    all = lines(url)
    index = last ? all.rindex(label) : all.index(label)
    raise "#{url}: no #{label.inspect}" if index.nil? && !optional
    return nil if index.nil?

    value = all[(index + 1)..(index + 3)].find { |l| l.match?(MONEY) || l.match?(/\A-?[\d,]+(\.\d+)?\z/) }
    raise "#{url}: no figure after #{label.inspect}" if value.nil? && !optional

    money(value)
  end

  def text_after(url, label, optional: false)
    all = lines(url)
    index = all.index(label)
    raise "#{url}: no #{label.inspect}" if index.nil? && !optional

    index && all[index + 1]
  end

  # Fee rows listed between two labels: "Name (date)", amount  (remittance) or name, date, amount, type  (payment)
  def fee_rows(url, from, to, width: 2)
    all = lines(url)
    start = all.index(from)
    return [] unless start

    finish = ((start + 1)...all.size).find { |i| all[i] == to } || all.size
    chunk = all[(start + 1)...finish]
    # The total sits right after the heading on the remittance page
    chunk = chunk.drop(1) if width == 2 && chunk.first&.match?(MONEY)
    chunk.each_slice(width).filter_map do |slice|
      next if slice.size < width

      if width == 2
        { name: slice[0].sub(/\s*\(\d{4}-\d{2}-\d{2}\)\z/, ""), amount: money(slice[1]) }
      else
        { name: slice[0], date: slice[1], amount: money(slice[2]), type: slice[3] }
      end
    end
  end

  # The body rows of the first table whose headers include `headers`, as { header => cell text }
  def table_rows(url, headers)
    table = doc(url).css("table").find { |t| headers.all? { |h| t.css("thead th").map { |th| th.text.squish }.include?(h) } }
    return [] unless table

    names = table.css("thead th").map { |th| th.text.squish }
    table.css("tbody tr").map do |tr|
      cells = tr.css("td").map { |td| td.css("a").first&.text&.squish.presence || td.text.squish }
      names.zip(cells).to_h
    end
  end

  # A journal page's lines: [{ account:, side:, amount: }] from the table with Debit and Credit columns
  def journal_lines(url)
    table = doc(url).css("table").find { |t| t.css("thead th").map { |th| th.text.squish }.then { |h| h.include?("Debit") && h.include?("Credit") } }
    return [] unless table

    headers = table.css("thead th").map { |th| th.text.squish }
    debit_at = headers.index("Debit")
    credit_at = headers.index("Credit")
    table.css("tbody tr").filter_map do |tr|
      cells = tr.css("td")
      next if cells.size <= [debit_at, credit_at].max

      account = cells[0].css("a").first&.text&.squish.presence || cells[0].text.strip.split("\n").first.to_s.strip
      debit = money(cells[debit_at].text.squish)
      credit = money(cells[credit_at].text.squish)
      if debit&.nonzero? then { account:, side: "Debit", amount: debit.abs }
      elsif credit&.nonzero? then { account:, side: "Credit", amount: credit.abs }
      end
    end
  end

  def print_txn(txn, rows)
    @out.puts "\n#{I18n.l(txn.date)} · #{txn.label} (#{txn.kind})"
    rows.each do |r|
      @out.puts format("  %s %-44s %-38s %-58s screen %14s  ledger %14s", r.ok ? "✓" : "✗", r.line.to_s[0, 44], r.label.to_s[0, 38], r.url.to_s[0, 58],
                       fmt(r.screen), fmt(r.ledger))
    end
  end

  public

  # The results as Markdown tables, one per transaction, each screen a link on base_url (the tie-out doc's tables)
  def to_markdown(base_url)
    link = lambda do |urls|
      urls.to_s.split(/[,;] /).map { |u| u.include?("…") || u == "—" ? u : "[#{u.delete_prefix('/').sub(/\?.*\z/, '')}](#{base_url}#{u})" }.join(", ")
    end
    @results.map do |txn, rows|
      table = rows.map do |r|
        "| #{r.ok ? '✓' : '✗'} | #{r.line} | #{r.label} | #{link.call(r.url)} | #{fmt(r.screen)} | #{fmt(r.ledger)} |"
      end
      ["**#{I18n.l(txn.date)} · #{txn.label}**", "", "| | Ledger line (or check) | Figure on the screen | Screen | Screen shows | Ledger |",
       "|---|---|---|---|--:|--:|", *table, ""].join("\n")
    end.join("\n")
  end

  private

  def fmt(value) = value.is_a?(Numeric) ? ActiveSupport::NumberHelper.number_to_delimited(format("%.2f", value)) : (value || "—").to_s[0, 30]
end
