# ⑤ → ⑧ Drill-down: every leg behind one statement figure of a ledger fund, itemised by its source record (design card
# ⑤ "Drill-down"). The same recipes as FundLedgerLegDeriver, grouped one level finer (per call, per payment date, per
# distribution, per trade, per entry name and date, per journal line). Read only, grouped SQL, 200 legs a page.
#
# The legs always add up to the figure shown: whatever the itemised recipes don't explain (holding values — the
# valuation side of D13 — and running-total entries) is one more line saying so (H18, E40, E41).
#
#   FundLedgerLegs.new(context, account:, from:, to:, figure_cents:).page(1)
#   shared: a Hash several instances pass around (the Excel Ledger sheet, one per account) so each source query runs
#   once, unfiltered, for all accounts instead of once per account. Without it (the drill-down popup, one account) the
#   entry and journal queries are narrowed to this account, and skipped when nothing feeds it (E59).
#     → { legs: [{ date:, label:, source:, amount_cents: }], total_cents:, count:, pages: }
# Worked examples H18, E40, E41 — openspec/changes/fund-ledger-derived/business-rules.md#2-legs-and-figures--phase-2
class FundLedgerLegs
  PER_PAGE = 200
  # How each distribution part is named in a leg's label
  DISTRIBUTION_PARTS = { gross: "gross", net: "paid (net)", tax: "tax withheld", reinvested: "reinvested",
                         deductions: "deducted from distribution" }.freeze

  Leg = Struct.new(:date, :label, :source, :amount_cents, keyword_init: true)

  # from: the first date whose legs count (go-live eve for a balance, the period / year start for a movement)
  def initialize(context, account:, from:, to:, figure_cents:, shared: nil)
    # Sharing only when the caller passes a Hash for several accounts; one account alone keeps its narrow queries
    @sharing = !shared.nil?
    @shared = shared || {}
    @context = context
    @fund = context.fund
    @account = account
    @from = from
    @to = to
    @figure = figure_cents.to_d
    # The system accounts this account is (e.g. ["bank"]): they decide which recipes explain its figure
    @kinds = context.system_accounts.select { |_kind, id| id == account.id }.keys
  end

  def legs
    @legs ||= begin
      legs = entry_legs + recipe_legs + journal_legs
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

  private

  def other_label
    if @kinds.intersect?(%w[fv_adjustment unrealised_gain])
      "Change in the holdings' fair value minus cost (valuations)"
    else
      "Running-total entries and other changes"
    end
  end

  def range = (@from..@to)

  # One query per source and date range, shared between instances (see shared:)
  def memo(key)
    @shared.fetch([key, @from, @to]) { @shared[[key, @from, @to]] = yield }
  end

  def start = [@from, @context.go_live_date].max

  def entries
    # Review #3: entries on or before the go-live eve never count (the opening journal stands in), as in the calculator
    AccountEntry.where(fund_id: @fund.id, capital_commitment_id: nil, deleted_at: nil, cumulative: [false, nil],
                       reporting_date: start..@to)
                .where.not(entry_type: FinancialStatementCalculator::FS_ENTRY_TYPE)
  end

  # Mapped entries on this account itself, and the settles-against mirrors of the accounts that settle here
  def entry_legs
    accounts = memo(:accounts) { FinancialStatementAccount.where(fund_id: @fund.id).index_by(&:id) }
    sources = { @account.id => 1 }
    @context.settles.each do |source_id, target_id|
      next unless target_id == @account.id && accounts[source_id]

      # Same rule as FundLedgerMirror: asset target += capital effect, liability target −= capital effect
      effect = accounts[source_id].account_type == "income" ? 1 : -1
      sources[source_id] = (@account.account_type == "asset" ? 1 : -1) * effect
    end
    # Every rule of the fund (exact name beats any name, as in the calculator)
    exact, any_name = memo(:rules) do
      rules = FinancialStatementMappingRule.where(fund_id: @fund.id).to_a
      [rules.reject { |r| r.name.blank? }.index_by { |r| [r.entry_type, r.name] }, rules.select { |r| r.name.blank? }.index_by(&:entry_type)]
    end
    groups = if @sharing
               # Excel sheet: the fund-level entries of every type, grouped once and read by every account
               memo(:entry_groups) { entries.group(:entry_type, :name, :reporting_date).sum(:amount_cents) }
             else
               # E59 — drill-down popup, one account: only the entry types whose rules feed it (directly or through a
               # settles-against mirror); none feed it (a recipe-only account like Drawdown receivable) → no
               # account_entries query at all
               types = (exact.values + any_name.values)
                       .select { |r| !r.excluded && sources.key?(r.financial_statement_account_id) }.map(&:entry_type).uniq
               return [] if types.empty?

               entries.where(entry_type: types).group(:entry_type, :name, :reporting_date).sum(:amount_cents)
             end
    groups.filter_map do |(type, name, date), cents|
      rule = exact[[type, name]] || any_name[type]
      next if rule.nil? || rule.excluded || !sources.key?(rule.financial_statement_account_id)

      account = accounts[rule.financial_statement_account_id]
      sign = sources[account.id] * (account.flip_sign ? -1 : 1)
      via = account.id == @account.id ? "" : " (#{account.name}, settles here)"
      Leg.new(date:, label: "Entry: #{type} · #{name}#{via}", source: [:entries, type, name], amount_cents: sign * cents.to_d)
    end
  end

  def recipe_legs
    @kinds.flat_map do |kind|
      case kind
      when "bank" then collections(1) + distributions(:net, -1) + trades(:bank)
      when "drawdown_receivable" then calls(:called, 1) + collections(-1)
      when "contributions" then calls(:contribution, 1) + distributions(:reinvested, 1)
      when "distributions" then distributions(:gross, -1)
      when "tds_payable" then distributions(:tax, 1)
      when "fee_payable" then calls(:fee, 1) + distributions(:deductions, 1)
      when "investments_cost" then trades(:cost)
      when "realised_gain" then trades(:gain)
      else []
      end
    end
  end

  def calls(part, sign)
    return [] if part == :fee && @context.fee_treatment != "manager"

    rows = memo(:calls) do
      CapitalRemittance.joins(:capital_call)
                       .where(fund_id: @fund.id, capital_calls: { deleted_at: nil, due_date: start..@to })
                       .group("capital_calls.id", "capital_calls.name", "capital_calls.due_date")
                       .pluck(Arel.sql("capital_calls.id"), Arel.sql("capital_calls.name"), Arel.sql("capital_calls.due_date"),
                              Arel.sql("SUM(capital_remittances.call_amount_cents)"), Arel.sql("SUM(capital_remittances.capital_fee_cents)"))
    end
    rows.map do |id, name, due, called, fee|
      amount = case part
               when :called then called.to_d
               when :fee then fee.to_d
               else @context.fee_treatment == "manager" ? called.to_d - fee.to_d : called.to_d
               end
      Leg.new(date: due, label: "Capital call — #{name}", source: [:capital_call, id], amount_cents: sign * amount)
    end
  end

  def collections(sign)
    rows = memo(:collections) do
      CapitalRemittancePayment.joins(capital_remittance: :capital_call)
                              .where(fund_id: @fund.id, payment_date: start..@to,
                                     capital_remittances: { deleted_at: nil }, capital_calls: { deleted_at: nil })
                              .group("capital_calls.id", "capital_calls.name", "capital_remittance_payments.payment_date")
                              .pluck(Arel.sql("capital_calls.id"), Arel.sql("capital_calls.name"), Arel.sql("capital_remittance_payments.payment_date"),
                                     Arel.sql("SUM(capital_remittance_payments.amount_cents)"))
    end
    rows.map do |id, name, date, cents|
      Leg.new(date:, label: "Collections — #{name}", source: [:capital_call, id], amount_cents: sign * cents.to_d)
    end
  end

  def distributions(part, sign)
    rows = memo(:distributions) do
      CapitalDistributionPayment.joins(:capital_distribution)
                                .where(fund_id: @fund.id, completed: true, payment_date: start..@to, capital_distributions: { deleted_at: nil })
                                .group("capital_distributions.id", "capital_distributions.title", "capital_distribution_payments.payment_date")
                                .pluck(Arel.sql("capital_distributions.id"), Arel.sql("capital_distributions.title"),
                                       Arel.sql("capital_distribution_payments.payment_date"),
                                       *%w[gross_payable_cents net_payable_cents tax_with_fees_cents reinvestment_with_fees_cents]
                                         .map { |c| Arel.sql("SUM(capital_distribution_payments.#{c})") })
    end
    rows.filter_map do |id, title, date, gross, net, tax, reinvested|
      amount = { gross: gross, net: net, tax: tax, reinvested: reinvested,
                 deductions: gross.to_d - net.to_d - tax.to_d - reinvested.to_d }.fetch(part).to_d
      next if amount.zero?

      Leg.new(date:, label: "Distribution — #{title} (#{DISTRIBUTION_PARTS.fetch(part)})", source: [:capital_distribution, id], amount_cents: sign * amount)
    end
  end

  def trades(part)
    trades = memo(:trades) do
      PortfolioInvestment.where(fund_id: @fund.id, investment_date: start..@to).where.not(quantity: 0).includes(:portfolio_company).to_a
    end
    trades.filter_map do |pi|
      buy = pi.quantity.positive?
      amount = pi.amount_cents.to_d
      cost = pi.cost_of_sold_cents.to_d.abs
      cents = case part
              when :bank then buy ? -amount : amount
              when :cost then buy ? amount : -cost
              when :gain then buy ? nil : amount - cost
              end
      next if cents.nil?

      Leg.new(date: pi.investment_date, label: "#{buy ? 'Purchase' : 'Sale'} — #{pi.portfolio_company&.investor_name}",
              source: [:portfolio_investment, pi.id], amount_cents: cents)
    end
  end

  def journal_legs
    approved = FundLedgerJournalLine.joins(:journal)
                                    .where(fund_ledger_journals: { fund_id: @fund.id, status: "approved",
                                                                   journal_date: [@from, @context.base_date].max..@to })
    columns = [:financial_statement_account_id, Arel.sql("fund_ledger_journals.id"), Arel.sql("fund_ledger_journals.journal_date"),
               Arel.sql("fund_ledger_journals.description"), Arel.sql("fund_ledger_journal_lines.amount_cents")]
    lines = if @sharing
              # Excel sheet: every approved line of the period, for all accounts at once
              Array(memo(:journal_lines) { approved.pluck(*columns).group_by(&:first) }[@account.id])
            else
              # E59 — drill-down popup: this account's lines only
              approved.where(financial_statement_account_id: @account.id).pluck(*columns)
            end
    lines.map do |_account_id, id, date, description, cents|
      Leg.new(date:, label: "Journal ##{id} — #{description}", source: [:journal, id], amount_cents: cents.to_d)
    end
  end
end
