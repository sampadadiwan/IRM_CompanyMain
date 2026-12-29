# frozen_string_literal: true

# The figures people ask of a statement in their own words (what the fund owns, what the companies are worth, how much of a profit is on paper), for
# the same columns as the statement's lines. Worked out from the stored figures by kind of account, so a layout that names its lines differently
# gives the same answer. Costs and what is owed are plain amounts here, not minus.
class LedgerStatementTotals
  BIGGEST = 5

  # @param now, before, earlier [LedgerStatementSet, nil] this period; the one before; the last year end or the same day last year
  # @param accounts [Hash{Integer => FinancialStatementAccount}]
  # @param jobs [Hash{String => Integer}] "bank" => account id
  # @param sum [#call] cents to words
  def initialize(now, before, earlier, accounts, jobs, sum)
    @now = now
    @before = before
    @earlier = earlier
    @accounts = accounts
    @jobs = jobs
    @sum = sum
  end

  def at_date
    lines = { "What the fund owns" => ->(set) { set.type("asset", "balance") }, "Companies, at their value" => job("investments_cost", "fv_adjustment"), "Companies, at cost" => job("investments_cost"), "Bank" => job("bank"),
              "Due from investors" => job("drawdown_receivable"), "What the fund owes" => ->(set) { set.type("liability", "balance") }, "Left for the investors" => ->(set) { set.capital("balance") } }.compact
    { balances: balances? ? "yes" : "no", key_figures: lines.map { |what, read| at_date_line(what, read) } }
  end

  def for_period
    { key_figures: results.map { |what, read| period_line(what, read) }, biggest_costs_year_to_date: costs.presence }.compact
  end

  private

  def said(cents) = cents && @sum.call(cents)
  def less(now, then_) = now && then_ && (now - then_)

  # The accounts with these jobs together; nil when the fund's ledger has none
  def job(*names)
    ids = @jobs.values_at(*names).compact
    ->(set) { ids.sum(0.to_d) { |id| set.figure(id, "balance") } } if ids.any?
  end

  def balances? = (@now.type("asset", "balance") - @now.type("liability", "balance") - @now.capital("balance")).abs < ::FinancialStatementCalculator::TOLERANCE_CENTS

  def at_date_line(what, read)
    now, start, year = [@now, @before, @earlier].map { |set| set && read.call(set) }
    { what:, at_end: said(now), at_start: said(start), change_in_period: said(less(now, start)), at_last_year_end: said(year), change_since_year_end: said(less(now, year)) }.compact
  end

  # ---- For a period ----------------------------------------------------------------------------------------------------------------------

  def results
    paper = @jobs["unrealised_gain"]
    { "Income" => ->(set, point) { set.type("income", point) }, "Costs" => ->(set, point) { set.type("expense", point) },
      # A rise in value that nobody has been paid
      "Change in the companies' value, on paper" => (->(set, point) { set.figure(paper, point) } if paper), "Gains on what was sold" => (->(set, point) { set.type("gain_loss", point) - set.figure(paper, point) } if paper),
      "Result: profit, or loss as minus" => ->(set, point) { set.result(point) }, "Result without the change in value" => (->(set, point) { set.result(point) - set.figure(paper, point) } if paper) }.compact
  end

  def period_line(what, read)
    year = read.call(@now, "ytd")
    last = @earlier && read.call(@earlier, "ytd")
    { what:, this_period: said(read.call(@now, "period")), period_before: said(@before && read.call(@before, "period")), year_to_date: said(year), same_time_last_year: said(last) }.compact
  end

  def costs
    total = @now.type("expense", "ytd")
    return [] unless total.positive?

    @accounts.values.select { |account| account.account_type == "expense" }.map { |account| [account.name, @now.figure(account.id, "ytd")] }.select { |_, cents| cents.positive? }.sort_by { |_, cents| -cents }.first(BIGGEST)
             .map { |name, cents| { line: name, amount: said(cents), percent_of_costs: (cents * 100 / total).round(1).to_f } }
  end
end
