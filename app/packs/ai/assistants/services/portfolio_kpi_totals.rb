# frozen_string_literal: true

# Adds a company's monthly, quarterly or half-yearly figures up into a longer stretch (compare_portfolio_kpis, add_up), or turns one of them
# into a yearly rate (annualise).
#
#   last_12_months    ending at each reported date: 30/09/2026 is October 2025 to September 2026
#   year_to_date      from the start of the company's financial year to each reported date
#   financial_year    whole financial years only
#
# Two rules keep a total honest:
#   nothing is added over a gap   three quarters are never called a year: that company gets no total, and a note says what is missing
#   balances are never added      four quarters of revenue are a year's revenue; four quarters of cash or store count are nothing
#
# The financial year is the company's own, else the firm's, else the site's default (KpiDateUtils), as for the KPI screens.
class PortfolioKpiTotals
  MODES = %w[last_12_months financial_year year_to_date].freeze
  # KpiReport#period, down-cased, that can be added up into a year => how many make one
  PER_YEAR = { "month" => 12, "quarter" => 4, "half year" => 2 }.freeze
  PLURAL = { "month" => "months", "quarter" => "quarters", "half year" => "half years" }.freeze

  # What a KPI's name or statement says about it. There is no column for this; checked in this order
  # A loan book filed under the income statement is still a balance: four quarters of it read 575 instead of 166 (Dec 21, 2026)
  AS_AT = /\b(balance|opening|closing|ending|in hand|retained earnings|loan book|receivables?|payables?|cash (and|&) (cash )?equivalents?|cash (and|&) bank)\b|\b(end|beginning|start) of (the )?(period|month|quarter|year)\b/i
  # Things that happen in a period though they are named after a balance: "New customers", "Loans disbursed", "Net cash flow"
  MOVEMENT = /\bnew\b|\b(disburs\w*|added|acquired|opened|repaid|collected|collections?|cash ?flows?)\b/i
  FLOW_CATEGORY = %r{income|p&l|p/l|profit|cash ?flow}i
  BALANCE_CATEGORY = /balance sheet|cap ?table/i
  BALANCE_NAME = /\b(cash|equity|assets?|liabilit\w*|debt|borrowings?|loans?|net worth|reserves|count|stores?|outlets?|hubs|branches|clinics|employees|headcount|
                  customers|borrowers|learners|users|subscribers|members|merchants|distributors|inventor\w*|receivables?|payables?|aum|runway|arr|mrr|
                  mau|dau|wau|team|working capital|order book|pipeline|funnel|deposits?|nav|funds?|capital employed)\b/ix
  RATE_NAME = /%|\b(average|avg|per|rate|ratio|index|share|days|growth|margin|arpu|arpc|aov|asp|nps|percentage|cac|ltv|churn|occupancy|utili[sz]ation|
                payback|yield|irr|moic|npa|gnpa|nnpa|tat|multiple|price)\b/ix
  # What a period earns, spends or does. Anything that is none of these is not added up on a guess
  FLOW_NAME = /\b(revenues?|sales|income|profits?|loss(es)?|earnings|pat|pbt|ebitda|ebit|cm\d?|contribution|expens\w*|costs?|cogs|spend|opex|capex|burn|tax(es)?|
               interest|depreciation|amorti[sz]ation|salar\w*|wages|rent|marketing|advertis\w*|logistics|orders?|bookings?|billings?|gmv|gtv|gov|tpv|
               transactions?|units|volumes?|shipments?|deliveries|visits|downloads|dividends?|purchases?|premiums?|fees?)\b/ix

  # Company id => why it has no total
  attr_reader :gaps

  # @param fiscal_start [Proc] company id => the month its financial year starts in, 1 to 12
  def initialize(mode, fiscal_start)
    @mode = mode
    @fiscal_start = fiscal_start
    @gaps = {}
  end

  # @return [Symbol] :flow (may be added up), :balance (a figure as at a date), :rate, or :unknown
  def self.nature(name, category, autofill, data_type)
    return :rate if data_type == "percentage" || name.match?(RATE_NAME)
    return :balance if name.match?(AS_AT) || category.to_s.match?(BALANCE_CATEGORY) || autofill == "forward_fill"
    # The firm itself has it added up, or its statement says so
    return :flow if autofill == "cumulate" || category.to_s.match?(FLOW_CATEGORY) || name.match?(MOVEMENT)
    return :balance if name.match?(BALANCE_NAME)

    name.match?(FLOW_NAME) ? :flow : :unknown
  end

  # @param points [Array<PortfolioKpiComparison::Point>] one KPI, one period type, any number of companies
  # @return [Array<Point>] one for each date whose whole stretch is there
  def call(points)
    points.group_by(&:company_id).flat_map do |company_id, list|
      list = list.sort_by(&:as_of)
      totals = list.filter_map { |point| total_at(point, list) }
      gap = gap_of(list.last, list)
      @gaps[company_id] = gap if gap
      totals
    end
  end

  private

  def total_at(point, list)
    # Already a whole year: nothing to add
    return (point.dup.tap { |year| year.period = @mode } if @mode != "year_to_date") if point.period == "year"

    wanted = wanted_at(point)
    return if @mode == "financial_year" && wanted != PER_YEAR.fetch(point.period)

    window = window_of(point, list)
    return unless window.size == wanted
    # Two currencies cannot be added
    return if window.map(&:signature).uniq.size > 1

    total = point.dup
    total.stored = window.sum(&:stored)
    total.period = @mode
    # Two companies' years so far may be of different lengths
    total.months = wanted * 12 / PER_YEAR.fetch(point.period) if @mode == "year_to_date"
    total.doubtful = window.any?(&:doubtful)
    total.made_of = "Sum of #{wanted} #{wanted == 1 ? point.period : PLURAL.fetch(point.period)} to #{I18n.l(point.as_of)}."
    total
  end

  # How many periods the stretch ending here should hold
  def wanted_at(point)
    per_year = PER_YEAR.fetch(point.period)
    return per_year if @mode == "last_12_months"

    start = year_start(point)
    months = ((point.as_of.year - start.year) * 12) + point.as_of.month - start.month + 1
    (months / (12.0 / per_year)).ceil
  end

  def window_of(point, list)
    # Half a period of slack, so that 30 Sep last year is outside the twelve months and a report dated a few days off is inside
    from = @mode == "last_12_months" ? (point.as_of << 12) + (182 / PER_YEAR.fetch(point.period)) : year_start(point)
    list.select { |other| other.as_of.between?(from, point.as_of) }
  end

  def year_start(point) = KpiDateUtils.fiscal_year_start(point.as_of, @fiscal_start.call(point.company_id))

  # Said beside a company with no total for its newest date
  def gap_of(point, list)
    return if point.period == "year"

    have = window_of(point, list).size
    wanted = @mode == "year_to_date" ? wanted_at(point) : PER_YEAR.fetch(point.period)
    "Not added up: #{have} of #{wanted} #{PLURAL.fetch(point.period)} reported." if have < wanted
  end
end
