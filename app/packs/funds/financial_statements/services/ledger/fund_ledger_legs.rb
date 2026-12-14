# ⑤ → ⑧ Drill-down and Transactions page: the transactions behind a ledger fund's statement figures, each with every
# line it puts on the fund's accounts (design card ⑤ "Drill-down"). The same recipes as FundLedgerLegDeriver, grouped
# one level finer (per call, per payment date, per distribution, per trade, per entry name and date, per journal).
# Read only, grouped SQL.
#
# One transaction = one Txn with all its Lines in the accounts' natural signs, so its debits equal its credits by
# construction. An account's legs are simply its lines in those transactions — the drill-down popup, the Excel Ledger
# sheet and the Transactions page (FundLedgerDayBook) all read the same Txns, so they can never disagree.
#
# The legs always add up to the figure shown: whatever the itemised recipes don't explain (holding values — the
# valuation side of D13 — and running-total entries) is one more line saying so (H18, E40, E41).
#
#   FundLedgerLegs.new(context, account:, from:, to:, figure_cents:).page(1)
#     → { legs: [{ date:, label:, source:, amount_cents:, key: }], total_cents:, count:, pages: }
#   FundLedgerLegs.new(context, account: nil, from:, to:).transactions   — every transaction (Transactions page)
#   shared: a Hash several instances pass around (the Excel Ledger sheet, one per account) so each source query runs
#   once, unfiltered, for all accounts instead of once per account. Without it (the drill-down popup, one account) the
#   recipe, entry and journal queries are narrowed to what feeds this account, and skipped when nothing does (E59).
#   account: nil (the Transactions page) reads everything, unfiltered, as when sharing.
# Worked examples H18, E40, E41, E59, H23–H25 — openspec/changes/fund-ledger-derived/business-rules.md#2-legs-and-figures--phase-2
class FundLedgerLegs
  PER_PAGE = 200
  # How each distribution part is named in a leg's label and on a Transactions page line
  DISTRIBUTION_PARTS = { gross: "gross", net: "paid (net)", tax: "tax withheld", reinvested: "reinvested",
                         deductions: "deducted from distribution" }.freeze
  # A distribution's parts: part → [system account, sign] (Distributions −gross, Bank −net, TDS payable +tax, …)
  DISTRIBUTION_LINES = { gross: ["distributions", -1], net: ["bank", -1], tax: ["tds_payable", 1], reinvested: ["contributions", 1],
                         deductions: ["fee_payable", 1] }.freeze
  # How each split part's line is named on a transaction (the line a carve shrinks); trades' bank line has no note
  SPLIT_LINE_NOTES = { "call_other_fees" => "other fees", "distribution_gross" => DISTRIBUTION_PARTS[:gross],
                       "distribution_tax" => DISTRIBUTION_PARTS[:tax], "distribution_deductions" => DISTRIBUTION_PARTS[:deductions] }.freeze

  # The system accounts each recipe writes to: an account's popup runs a recipe's query only when it is one of them
  RECIPE_KINDS = {
    calls: %w[drawdown_receivable contributions fee_payable other_fees],
    collections: %w[bank drawdown_receivable],
    distributions: %w[distributions bank tds_payable contributions fee_payable],
    trades: %w[bank investments_cost realised_gain]
  }.freeze
  # The transaction kind each recipe makes (FundLedgerDayBook's Source filter / a transaction key's prefix)
  RECIPE_TXN_KINDS = { calls: "capital_call", collections: "collection", distributions: "distribution", trades: "trade" }.freeze
  # Asset and expense accounts go up with a debit; liability, capital, income and gain accounts with a credit
  DEBIT_TYPES = %w[asset expense].freeze

  # One account's line of a transaction, as the drill-down lists it. key: the transaction it belongs to (Txn#key)
  Leg = Struct.new(:date, :label, :source, :amount_cents, :key, keyword_init: true)
  # One transaction. key: its identity ("collection:1384:2026-04-15") — the Transactions page's txn filter and the
  # popup's "Both sides" button use it. kind: capital_call | collection | distribution | trade | entries | journal |
  # valuation (the Transactions page's Source filter). lines: [Line]
  Txn = Struct.new(:key, :date, :label, :source, :kind, :lines, keyword_init: true)
  # One line of a transaction: an account (nil when the system account isn't set) and an amount in its natural sign.
  # note: the part, shown next to the account ("paid (net)", "settles against"); leg_label: how this account's own
  # drill-down names the line (defaults to the transaction's label)
  Line = Struct.new(:account_id, :amount_cents, :note, :leg_label, keyword_init: true)

  # Debit or credit, from the account's type and the line's natural sign (H23)
  def self.debit?(account_type, cents)
    DEBIT_TYPES.include?(account_type) ? cents.positive? : cents.negative?
  end

  # from: the first date whose legs count (go-live eve for a balance, the period / year start for a movement)
  # only: transaction kinds to build (e.g. ["entries"] for one uploaded entry's "Both sides"); nil builds every kind.
  # A source that isn't asked for runs no query at all
  def initialize(context, account:, from:, to:, figure_cents: 0, shared: nil, only: nil)
    # Sharing only when the caller passes a Hash for several accounts, or for every account (account: nil); one
    # account alone keeps its narrow queries
    @sharing = !shared.nil? || account.nil?
    @shared = shared || {}
    @context = context
    @fund = context.fund
    @account = account
    @from = from
    @to = to
    @figure = figure_cents.to_d
    @only = only
    # The system accounts this account is (e.g. ["bank"]): they decide which recipes explain its figure
    @kinds = account ? context.system_accounts.select { |_kind, id| id == account.id }.keys : []
    # H30: an account a split moves money to is explained by the recipe of the line it splits
    return unless account

    @kinds |= FundLedgerSplit.where(fund_id: @fund.id, financial_statement_account_id: account.id).distinct.pluck(:part)
                             .map { |part| FundLedgerSplit.part_info(part)[:kind] }
  end

  def legs
    @legs ||= begin
      # This account's lines in every transaction that touches it
      legs = transactions.flat_map { |txn| account_legs(txn) }
      explained = legs.sum(&:amount_cents)
      # Valuations and running totals: one line so the total is the figure on the statement
      rest = @figure - explained
      legs << Leg.new(date: @to, label: other_label, source: nil, amount_cents: rest) if rest.abs >= 1
      legs.sort_by { |l| [l.date, l.label] }
    end
  end

  def page(number)
    number = [number.to_i, 1].max
    list = legs
    { legs: list.slice((number - 1) * PER_PAGE, PER_PAGE) || [], total_cents: list.sum(&:amount_cents), count: list.size,
      pages: [(list.size.to_f / PER_PAGE).ceil, 1].max, page: number }
  end

  # Every transaction in the range: uploaded entries, the recipes, approved journals (H23). For one account, only the
  # sources that can feed it are read (E59)
  def transactions
    @transactions ||= (wants?("entries") ? entry_transactions : []) + recipe_transactions + (wants?("journal") ? journal_transactions : [])
  end

  # H25: the other side of each of this account's legs — the accounts on the opposite side (debit vs credit) of the
  # same transaction, by transaction key. Read from the transactions already built: no extra query
  def other_sides
    mine_type = @account.account_type
    transactions.each_with_object({}) do |txn, sides|
      mine = txn.lines.select { |line| line.account_id == @account.id }
      next if mine.empty?

      # This account's side of the transaction, then every line on the other side
      debit = self.class.debit?(mine_type, mine.sum(&:amount_cents))
      sides[txn.key] = txn.lines.filter_map do |line|
        other = accounts[line.account_id]
        next if other.nil? || other.id == @account.id || line.amount_cents.zero?

        other.name if self.class.debit?(other.account_type, line.amount_cents) != debit
      end.uniq
    end
  end

  # The fund's accounts by id (one query, shared)
  def accounts
    memo(:accounts) { FinancialStatementAccount.where(fund_id: @fund.id).index_by(&:id) }
  end

  private

  # Is this kind of transaction asked for (only: nil asks for all)?
  def wants?(kind) = @only.nil? || @only.include?(kind)

  def other_label
    if @kinds.intersect?(%w[fv_adjustment unrealised_gain])
      "Change in the holdings' fair value minus cost (valuations)"
    else
      "Running-total entries and other changes"
    end
  end

  # This account's lines of one transaction, as drill-down legs
  def account_legs(txn)
    txn.lines.filter_map do |line|
      next unless line.account_id == @account.id

      Leg.new(date: txn.date, label: line.leg_label || txn.label, source: txn.source, amount_cents: line.amount_cents, key: txn.key)
    end
  end

  # One query per source and date range, shared between instances (see shared:)
  def memo(key)
    @shared.fetch([key, @from, @to]) { @shared[[key, @from, @to]] = yield }
  end

  def start = [@from, @context.go_live_date].max

  # A system account's account id ("bank" → the fund's Bank), nil when not set
  def system(kind) = @context.system_account_id(kind)

  def entries
    # Review #3: entries on or before the go-live eve never count (the opening journal stands in), as in the calculator
    AccountEntry.where(fund_id: @fund.id, capital_commitment_id: nil, deleted_at: nil, cumulative: [false, nil],
                       reporting_date: start..@to)
                .where.not(entry_type: FinancialStatementCalculator::FS_ENTRY_TYPE)
  end

  # Every rule of the fund (exact name beats any name, as in the calculator)
  def rules
    memo(:rules) do
      rules = FinancialStatementMappingRule.where(fund_id: @fund.id).to_a
      [rules.reject { |r| r.name.blank? }.index_by { |r| [r.entry_type, r.name] }, rules.select { |r| r.name.blank? }.index_by(&:entry_type)]
    end
  end

  # Mapped entries, one transaction per entry type, name and date: the mapped account, and — when that account settles
  # against another (Professional fees → Bank) — the mirror line on it (same rule as FundLedgerMirror: asset target +=
  # capital effect, liability target −= capital effect)
  def entry_transactions
    exact, any_name = rules
    groups = if @sharing
               # Excel sheet / Transactions page: the fund-level entries of every type, grouped once
               memo(:entry_groups) { entries.group(:entry_type, :name, :reporting_date).sum(:amount_cents) }
             else
               # E59 — drill-down popup, one account: only the entry types whose rules feed it (directly or through a
               # settles-against mirror); none feed it (a recipe-only account like Drawdown receivable) → no
               # account_entries query at all
               feeding = [@account.id] + @context.settles.select { |_source, target| target == @account.id }.keys
               types = (exact.values + any_name.values)
                       .select { |r| !r.excluded && feeding.include?(r.financial_statement_account_id) }.map(&:entry_type).uniq
               return [] if types.empty?

               entries.where(entry_type: types).group(:entry_type, :name, :reporting_date).sum(:amount_cents)
             end
    groups.filter_map do |(type, name, date), cents|
      rule = exact[[type, name]] || any_name[type]
      next if rule.nil? || rule.excluded

      account = accounts[rule.financial_statement_account_id]
      next if account.nil?

      label = "Entry: #{type} · #{name}"
      amount = cents.to_d * (account.flip_sign ? -1 : 1)
      lines = [Line.new(account_id: account.id, amount_cents: amount)]
      target = accounts[@context.settles_against(account.id)]
      if target
        # Income adds to capital, an expense reduces it; the target moves with (asset) or against (liability) it
        effect = account.account_type == "income" ? 1 : -1
        mirror = (target.account_type == "asset" ? 1 : -1) * effect
        lines << Line.new(account_id: target.id, amount_cents: mirror * amount, note: "offset account",
                          leg_label: "#{label} (#{account.name}, settles here)")
      end
      Txn.new(key: "entry:#{type}:#{name}:#{date.iso8601}", date:, label:, source: [:entries, type, name], kind: "entries", lines:)
    end
  end

  # The recipes that can write to this account (all of them for every account / the Excel sheet)
  def recipe_transactions
    txns = RECIPE_KINDS.filter_map do |recipe, kinds|
      next unless wants?(RECIPE_TXN_KINDS[recipe])

      send(:"#{recipe}_transactions") if @sharing || @kinds.intersect?(kinds)
    end.flatten
    apply_splits(txns)
  end

  # H30–H33: the fund's splits — the split line shrinks, the split's account gets a line of its own (same
  # FundLedgerSplitter list as the statements' balances). A line a split empties is dropped
  def apply_splits(txns)
    carves = memo(:split_carves) { FundLedgerSplitter.new(@context, from: start, to: @to).carves }
    return txns if carves.empty?

    by_key = txns.index_by(&:key)
    carves.each do |carve|
      txn = by_key[carve.key]
      next unless txn

      parent_id = system(carve.parent_kind)
      note = SPLIT_LINE_NOTES[carve.split.part]
      parent = txn.lines.find { |line| line.account_id == parent_id && line.note == note }
      parent.amount_cents += carve.parent_delta if parent
      txn.lines << Line.new(account_id: carve.account_id, amount_cents: carve.amount_cents, note: "split: #{carve.split.rule_label}",
                            leg_label: "#{txn.label} (#{carve.split.rule_label})")
    end
    txns.each { |txn| txn.lines.reject! { |line| line.amount_cents.zero? } }
  end

  # H16 / E36 / E37: a call is owed from its due date — Drawdown receivable +called, Contributions +called (or
  # +(called − fee) and Fee payable +fee when the fee goes to the manager)
  def calls_transactions
    rows = memo(:calls) do
      CapitalRemittance.joins(:capital_call)
                       .where(fund_id: @fund.id, capital_calls: { deleted_at: nil, due_date: start..@to })
                       .group("capital_calls.id", "capital_calls.name", "capital_calls.due_date")
                       .pluck(Arel.sql("capital_calls.id"), Arel.sql("capital_calls.name"), Arel.sql("capital_calls.due_date"),
                              Arel.sql("SUM(capital_remittances.call_amount_cents)"), Arel.sql("SUM(capital_remittances.capital_fee_cents)"),
                              Arel.sql("SUM(capital_remittances.other_fee_cents)"))
    end
    manager = @context.fee_treatment == "manager"
    rows.map do |id, name, due, called, fee, other|
      called = called.to_d
      fee = fee.to_d
      other = other.to_d
      # E79: Other Fees are owed on top of the call — the receivable takes both, Other fees collected the fees
      lines = [Line.new(account_id: system("drawdown_receivable"), amount_cents: called + other),
               Line.new(account_id: system("contributions"), amount_cents: manager ? called - fee : called)]
      lines << Line.new(account_id: system("fee_payable"), amount_cents: fee, note: "fee") if manager
      lines << Line.new(account_id: system("other_fees"), amount_cents: other, note: "other fees") unless other.zero?
      Txn.new(key: "capital_call:#{id}", date: due, label: "Capital call — #{name}", source: [:capital_call, id], kind: "capital_call", lines:)
    end
  end

  # H16 / E35: cash arrives on the payment date — Bank +paid, Drawdown receivable −paid
  def collections_transactions
    rows = memo(:collections) do
      CapitalRemittancePayment.joins(capital_remittance: :capital_call)
                              .where(fund_id: @fund.id, payment_date: start..@to,
                                     capital_remittances: { deleted_at: nil }, capital_calls: { deleted_at: nil })
                              .group("capital_calls.id", "capital_calls.name", "capital_remittance_payments.payment_date")
                              .pluck(Arel.sql("capital_calls.id"), Arel.sql("capital_calls.name"), Arel.sql("capital_remittance_payments.payment_date"),
                                     Arel.sql("SUM(capital_remittance_payments.amount_cents)"))
    end
    rows.map do |id, name, date, cents|
      lines = [Line.new(account_id: system("bank"), amount_cents: cents.to_d),
               Line.new(account_id: system("drawdown_receivable"), amount_cents: -cents.to_d)]
      Txn.new(key: "collection:#{id}:#{date.iso8601}", date:, label: "Collections — #{name}", source: [:capital_call, id], kind: "collection", lines:)
    end
  end

  # E38 / E39: completed payments, per distribution and payment date — Distributions −gross, Bank −net, TDS payable
  # +tax, Contributions +reinvested, Fee payable +(gross − net − tax − reinvested); a part that is zero has no line
  def distributions_transactions
    rows = memo(:distributions) do
      CapitalDistributionPayment.joins(:capital_distribution)
                                .where(fund_id: @fund.id, completed: true, payment_date: start..@to, capital_distributions: { deleted_at: nil })
                                .group("capital_distributions.id", "capital_distributions.title", "capital_distribution_payments.payment_date")
                                .pluck(Arel.sql("capital_distributions.id"), Arel.sql("capital_distributions.title"),
                                       Arel.sql("capital_distribution_payments.payment_date"),
                                       *%w[gross_payable_cents net_payable_cents tax_with_fees_cents reinvestment_with_fees_cents]
                                         .map { |c| Arel.sql("SUM(capital_distribution_payments.#{c})") })
    end
    rows.map do |id, title, date, gross, net, tax, reinvested|
      parts = { gross: gross.to_d, net: net.to_d, tax: tax.to_d, reinvested: reinvested.to_d }
      parts[:deductions] = parts[:gross] - parts[:net] - parts[:tax] - parts[:reinvested]
      label = "Distribution — #{title}"
      lines = DISTRIBUTION_LINES.filter_map do |part, (kind, sign)|
        next if parts[part].zero?

        Line.new(account_id: system(kind), amount_cents: sign * parts[part], note: DISTRIBUTION_PARTS.fetch(part),
                 leg_label: "#{label} (#{DISTRIBUTION_PARTS.fetch(part)})")
      end
      Txn.new(key: "distribution:#{id}:#{date.iso8601}", date:, label:, source: [:capital_distribution, id], kind: "distribution", lines:)
    end
  end

  # E45 / E46: buys and sales on the investment date — buy: Investments at cost +amount, Bank −amount; sale: Bank
  # +proceeds, Investments at cost −cost sold, Realised gain +(proceeds − cost) (D12: computed, never read)
  def trades_transactions
    trades = memo(:trades) do
      # E80: a stock conversion's new row is not a trade (the converted cost was paid with the original purchase)
      PortfolioInvestment.where(fund_id: @fund.id, investment_date: start..@to, conversion_date: nil).where.not(quantity: 0)
                         .includes(:portfolio_company).to_a
    end
    trades.map do |pi|
      buy = pi.quantity.positive?
      amount = pi.amount_cents.to_d
      # cost_of_sold_cents is stored negative (LLD spike)
      cost = pi.cost_of_sold_cents.to_d.abs
      lines = if buy
                [Line.new(account_id: system("investments_cost"), amount_cents: amount),
                 Line.new(account_id: system("bank"), amount_cents: -amount)]
              else
                [Line.new(account_id: system("bank"), amount_cents: amount),
                 Line.new(account_id: system("investments_cost"), amount_cents: -cost),
                 Line.new(account_id: system("realised_gain"), amount_cents: amount - cost)]
              end
      Txn.new(key: "trade:#{pi.id}", date: pi.investment_date, label: "#{buy ? 'Purchase' : 'Sale'} — #{pi.portfolio_company&.investor_name}",
              source: [:portfolio_investment, pi.id], kind: "trade", lines:)
    end
  end

  # H9: approved journals from the go-live eve (the opening balance) — every line as typed, one transaction per journal
  def journal_transactions
    approved = FundLedgerJournalLine.joins(:journal)
                                    .where(fund_ledger_journals: { fund_id: @fund.id, status: "approved",
                                                                   journal_date: [@from, @context.base_date].max..@to })
    columns = [Arel.sql("fund_ledger_journals.id"), Arel.sql("fund_ledger_journals.journal_date"), Arel.sql("fund_ledger_journals.description"),
               :financial_statement_account_id, Arel.sql("fund_ledger_journal_lines.amount_cents")]
    rows = if @sharing
             # Excel sheet / Transactions page: every approved line of the period, for all accounts at once
             memo(:journal_lines) { approved.unscope(:order).order(Arel.sql("fund_ledger_journal_lines.id")).pluck(*columns) }
           else
             # E59 — drill-down popup: only the journals with a line on this account (all their lines, for the other side)
             mine = FundLedgerJournalLine.where(financial_statement_account_id: @account.id).select(:fund_ledger_journal_id)
             approved.where(fund_ledger_journal_id: mine).unscope(:order).order(Arel.sql("fund_ledger_journal_lines.id")).pluck(*columns)
           end
    rows.group_by(&:first).map do |id, journal_rows|
      _id, date, description = journal_rows.first
      lines = journal_rows.map { |*, account_id, cents| Line.new(account_id:, amount_cents: cents.to_d) }
      Txn.new(key: "journal:#{id}", date:, label: "#{FundLedgerTerms.t(:journal_abbr)} ##{id} — #{description}", source: [:journal, id], kind: "journal", lines:)
    end
  end
end
