# frozen_string_literal: true

# What moved on one account of a fund's ledger between two days, and what it stood at before: the transactions behind the ledger's own screens
# (FundLedgerLegs), each summed in SQL, with the dated steps of entries kept as running totals, which those screens show as one line.
#
# Only the days asked about are read as transactions. What the account stood at before them is one sum in SQL for each kind of record, the ones the
# statements are made with (FundLedgerLegDeriver), so a ledger of many years costs no more than a new one.
#
# The accounts that carry the change in the holdings' value are not read here: that change is one figure worked out from every valuation.
class LedgerMovements
  Refused = FundMoneyReading::Refused
  VALUED = %w[fv_adjustment unrealised_gain].freeze
  KINDS = { "capital_call" => "Called from investors", "collection" => "Received from investors", "distribution" => "Distributions", "entries" => "Entries", "journal" => "Journals" }.freeze
  Move = Struct.new(:day, :what, :kind, :cents)

  # The recipes' sums without the value of the holdings, which no account read here carries and which takes a valuation of each
  class Sums < FundLedgerLegDeriver
    private

    def holdings = nil
  end

  # @param context [FundLedgerContext]
  # @param account [FinancialStatementAccount]
  def initialize(context, account, from:, to:, places: nil)
    @context = context
    @account = account
    @from = [from, context.go_live_date].max
    @to = to
    @places = places || LedgerEntryPlaces.new(context.fund, since: context.go_live_date)
    raise Refused, "#{account.name} moves with the value of the companies: use compare_portfolio_holdings for each company's change, or view statement for the account." if valued?
  end

  # Oldest first, in the account's own sign: more of what it holds is up
  # @return [Array<Move>]
  def all = @all ||= (transactions + steps).reject { |move| move.cents.zero? }.sort_by { |move| [move.day, move.what] }

  # What it stood at when the first day began: the opening balances' journal, and everything since
  def opening = @opening ||= Sums.balances(@context, cut_offs: { "before" => before }).dig(@account.id, "before").to_d + entries_before.sum(0.to_d, &:last)
  def closing = opening + all.sum(0.to_d, &:cents)

  # The last day something left the account, looked for before the days asked about only when nothing left it in them. For the bank
  def last_out = all.rfind { |move| move.cents.negative? }&.day || last_out_before

  private

  def valued? = VALUED.any? { |kind| @context.system_account_id(kind) == @account.id }

  def before = @from - 1

  # [name's last day, cents on this account] of the entries before the first day, summed by name in SQL
  def entries_before
    @entries_before ||= @places.behind(signs.keys, from: @from, year_from: @context.go_live_date, to: before)
                               .map { |entry| [entry.last_on, entry.year * signs[@places.rule(entry.type, entry.name).financial_statement_account_id]] }
  end

  def last_out_before
    days = @context.go_live_date..before
    fund_id = @context.fund.id
    paid = ::FundLedgerJournalLine.joins(:journal).where(financial_statement_account_id: @account.id, amount_cents: ...0, fund_ledger_journals: { fund_id:, status: "approved", journal_date: days })
    [paid.unscope(:order).maximum("fund_ledger_journals.journal_date"), ::CapitalDistributionPayment.where(fund_id:, completed: true, payment_date: days).unscope(:order).maximum(:payment_date),
     ::PortfolioInvestment.where(fund_id:, investment_date: days, conversion_date: nil).where("portfolio_investments.quantity > 0").unscope(:order).maximum(:investment_date), *entries_before.select { |_, cents| cents.negative? }.map(&:first)].compact.map(&:to_date).max
  end

  def transactions
    legs = FundLedgerLegs.new(@context, account: @account, from: @from, to: @to)
    legs.transactions.filter_map do |txn|
      # A name kept as a running total counts by its steps, not by any entry beside them
      next if txn.kind == "entries" && running.key?(txn.source.last(2))

      lines = txn.lines.select { |line| line.account_id == @account.id }
      Move.new(txn.date.to_date, words(txn), kind(txn), lines.sum(0.to_d) { |line| line.amount_cents.to_d }) if lines.any?
    end
  end

  def words(txn) = txn.kind == "entries" ? txn.source.last : txn.label

  def kind(txn)
    return journal_kinds.fetch(txn.source.last, KINDS["journal"]) if txn.kind == "journal"

    txn.kind == "trade" ? "#{txn.label.split(' — ').first}s of investments" : KINDS.fetch(txn.kind, txn.kind.humanize)
  end

  # journal id => Payment, Receipt, Opening balance...
  def journal_kinds
    @journal_kinds ||= FundLedgerJournal.where(fund_id: @context.fund.id, status: "approved", journal_date: @from..@to).unscope(:order).pluck(:id, :kind)
                                        .to_h { |id, kind| [id, kind == "opening" ? "Opening balance" : "#{FundLedgerJournal.kind_label(kind)}s"] }
  end

  # ---- Running totals --------------------------------------------------------------------------------------------------------------------

  # A quarter's fee kept as "fee to date" moves the account by what it rose since the entry before
  def steps
    running.flat_map do |(type, name), values|
      own = signs[@places.rule(type, name)&.financial_statement_account_id]
      next [] unless own

      last = values.rfind { |day, _| day < @from }&.last.to_d
      values.select { |day, _| day >= @from }.map do |day, value|
        change = (value - last) * own
        last = value
        Move.new(day, name, KINDS["entries"], change)
      end
    end
  end

  def running = @running ||= @places.running_totals(types, to: @to)

  # The entry types with a rule to an account that moves this one
  def types = @places.rules.flat_map(&:values).select { |rule| !rule.excluded && signs.key?(rule.financial_statement_account_id) }.map(&:entry_type).uniq

  # account id => how an entry on it moves this account: itself, or an income or cost whose other side is here (as FundLedgerLegs)
  def signs
    @signs ||= begin
      fed = @context.settles.select { |_, target| target == @account.id }.keys
      ::FinancialStatementAccount.where(fund_id: @context.fund.id, id: fed + [@account.id]).to_h do |source|
        flip = source.flip_sign ? -1 : 1
        next [source.id, flip] if source.id == @account.id

        # Income adds to what the fund has and a cost takes from it; an account of what is owed goes the other way
        [source.id, flip * (source.account_type == "income" ? 1 : -1) * (@account.account_type == "asset" ? 1 : -1)]
      end
    end
  end
end
