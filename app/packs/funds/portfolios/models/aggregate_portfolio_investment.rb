class AggregatePortfolioInvestment < ApplicationRecord
  # Indexing for Elasticsearch updates when this record is saved
  update_index('aggregate_portfolio_investment') { self if index_record?(AggregatePortfolioInvestmentIndex) }

  # Include shared behaviors for snapshots, folders, tracking, investor views, etc.
  include WithSnapshot
  include WithFolder
  include Trackable.new
  include ForInvestor
  include WithCustomField
  include AggregatePortfolioInvestmentShared

  # Adds dynamic search capabilities for monetary fields
  include RansackerAmounts.new(fields: %w[sold_amount bought_amount fmv avg_cost gain])

  # Associations
  belongs_to :entity, touch: true
  belongs_to :fund, -> { with_snapshots }
  attr_readonly :fund_id # never moves to another fund (funds_api_security_policy_plan.md, B)
  belongs_to :portfolio_company, class_name: "Investor"
  belongs_to :investment_instrument

  has_many :portfolio_cashflows, dependent: :destroy
  has_many :portfolio_investments, dependent: :destroy
  has_many :ci_track_records, as: :owner, dependent: :destroy
  has_many :ci_widgets, as: :owner, dependent: :destroy

  monetize :tracking_bought_amount_cents, :tracking_sold_amount_cents, :tracking_fmv_cents,
           with_currency: ->(i) { i.fund.tracking_currency.presence || i.fund.currency }

  # Define monetized fields using fund's currency
  monetize :unrealized_gain_cents, :gain_cents, :bought_amount_cents, :net_bought_amount_cents,
           :sold_amount_cents, :transfer_amount_cents, :avg_cost_cents, :cost_of_sold_cents,
           :fmv_cents, :cost_of_remaining_cents, :portfolio_income_cents, :ex_expenses_amount_cents,
           with_currency: ->(i) { i.fund.currency }

  # Validations for length restrictions
  validates :portfolio_company_name, length: { maximum: 100 }
  validates :investment_domicile, length: { maximum: 10 }

  STANDARD_COLUMNS = {
    "Portfolio Company; text-col" => "portfolio_company_name; text-col",
    "Instrument; text-col" => "investment_instrument_name; text-col",
    "Current Quantity; num-col" => "quantity; num-col",
    "Net Bought Amount; num-col" => "bought_amount; num-col",
    "Sold Amount; num-col" => "sold_amount; num-col",
    "Fmv; num-col" => "fmv; num-col",
    "Unrealized Gain; num-col" => "unrealized_gain; num-col",
    "Realized Gain; num-col" => "gain; num-col",
    "Avg Cost / Share; num-col" => "avg_cost; num-col"
  }.freeze

  ADDITIONAL_COLUMNS = {
    "Tracking Bought Amount; num-col" => "tracking_bought_amount; num-col",
    "Tracking FMV; num-col" => "tracking_fmv; num-col",
    "Tracking Sold Amount; num-col" => "tracking_sold_amount; num-col",
    # H1 H3 offered as an optional column; E3 E5 not standard, so the default columns and the transactions
    # grid's related group (which offers only STANDARD_COLUMNS) are unchanged
    # openspec/changes/portfolio-income-grid-column — D1, D2
    "Portfolio Income; num-col" => "portfolio_income; num-col",
    # Filterable fields the "Add a column" picker did not offer
    "Bought Quantity; num-col" => "bought_quantity; num-col",
    "Sold Quantity; num-col" => "sold_quantity; num-col",
    "Transfer Quantity; num-col" => "transfer_quantity; num-col",
    "Transfer Amount; num-col" => "transfer_amount; num-col",
    "Cost Of Sold; num-col" => "cost_of_sold; num-col",
    "Cost Of Remaining; num-col" => "cost_of_remaining; num-col"
  }.freeze

  ADDITIONAL_COLUMNS_FROM = %w[portfolio_company investment_instrument].freeze

  # Column header help (RansackTableHeader)
  COLUMN_HELP = {
    "quantity" => "Shares or units the fund holds today",
    "bought_amount" => "What the fund has paid for this holding, net of shares sold",
    "sold_amount" => "What the fund has received from selling this holding",
    "fmv" => "Fair market value: what the holding is worth now, per the latest valuation",
    "unrealized_gain" => "Gain not yet cashed in: FMV - cost of the shares still held",
    "gain" => "Gain already cashed in on shares sold",
    "avg_cost" => "Average price the fund paid per share",
    "portfolio_income" => "Cash received from this holding (dividends, interest…): Actual cashflows only"
  }.freeze

  STANDARD_COLUMNS_WITH_FUND = { "Fund Name; text-col" => "fund_name; text-col" }.merge(STANDARD_COLUMNS).freeze
  INVESTOR_TAB_STANDARD_COLUMNS = STANDARD_COLUMNS_WITH_FUND.except("Portfolio Company; text-col").freeze

  # An LP's own share for this holding, set per request by LpOwnShareSummary for the holdings grid (not stored)
  # openspec/changes/lp-folio-portfolio-dashboard — H3
  attr_accessor :lp_your_cost, :lp_your_fmv, :lp_your_multiple
  # The company cell in an LP's list: a link to its LP page when openable, else plain text (E44)
  attr_accessor :lp_company_cell, :lp_company_path

  # Callbacks
  before_create :update_name
  before_save :compute_avg_cost, if: -> { bought_quantity.positive? }

  # Set name based on portfolio company if not already set
  def update_name
    self.portfolio_company_name ||= portfolio_company.investor_name
  end

  # Construct a folder path used for storing files related to this investment
  def folder_path
    "/AggregatePortfolioInvestment/#{portfolio_company_name.delete('/')}_#{id_or_random_int}"
  end

  # Basic string representation
  def to_s
    "#{portfolio_company_name}  #{investment_instrument}"
  end

  # Compute average cost if quantity exists
  def compute_avg_cost
    self.avg_cost_cents = bought_amount_cents / bought_quantity
  end

  # Returns a duplicate of this object as of a specified end_date
  # Used extensively in historical accounting and allocation engines
  # quantity_parts: this holding's net_quantity_parts(end_date), when a caller valuing many holdings read them
  # for all at once (net_quantity_parts_by_id); otherwise read here as before
  def as_of(end_date, quantity_parts: nil)
    api = dup

    # Fetch PIs before the end_date and calculate their state as of that date
    records = portfolio_investments.before(end_date).includes(:fund).to_a
    # Each investment's price lookup (latest_valuation_on) reads its instrument and portfolio company - the
    # holding's own, loaded once here - instead of loading them again per investment
    share_instrument_and_company(records)
    # Each buy's quantities as of end_date for all of them in grouped queries, not four SUMs per buy (H10):
    # set_buy_quantities' sold/transferred, and net_quantity_on's (only asked for a past date - today uses
    # net_quantity). Sells use neither.
    bought = records.select(&:buy?)
    PortfolioInvestment.with_buy_quantities(bought, date: end_date)
    PortfolioInvestment.with_net_quantities_on(bought, end_date) unless end_date == Time.zone.today
    pis = records.map { |pi| pi.as_of(end_date) }
    api.portfolio_investments = pis

    # Partition into buys and sells for financial calculation
    buys, sells = pis.partition { |pi| pi.quantity.positive? }

    api.bought_quantity = buys.sum(&:quantity)
    api.bought_amount_cents = buys.sum(&:amount_cents)
    api.sold_quantity = sells.sum(&:quantity)
    api.sold_amount_cents = sells.sum(&:amount_cents)

    api.avg_cost_cents = api.bought_amount_cents / api.bought_quantity if api.bought_quantity.positive?
    # The bought / converted / sold quantities up to end_date, read once for fmv_on_date and the bought-only
    # quantity below (each used to run the same three queries again)
    quantity_parts ||= net_quantity_parts(end_date)
    api.fmv_cents = fmv_on_date(end_date, parts: quantity_parts)

    # Compute quantity transfers through stock conversions
    api.transfer_quantity = fund.stock_conversions.where(from_portfolio_investment_id: pis.map(&:id), conversion_date: ..end_date).sum(:from_quantity)
    api.transfer_amount_cents = buys.sum(&:transfer_amount_cents)
    api.quantity = pis.sum(&:quantity) - api.transfer_quantity

    # Realized and unrealized gain calculations
    api.cost_of_sold_cents = sells.sum(&:cost_of_sold_cents)
    api.cost_of_remaining_cents = api.bought_amount_cents + api.cost_of_sold_cents + api.transfer_amount_cents
    api.unrealized_gain_cents = api.fmv_cents - api.cost_of_remaining_cents
    api.gain_cents = api.sold_amount_cents + api.cost_of_sold_cents

    # Calculate net bought amount
    net_bought_quantity = net_quantity_on(end_date, only_buys: true, parts: quantity_parts)
    api.net_bought_amount_cents = net_bought_quantity * api.avg_cost_cents

    # Base currency conversions
    api.instrument_currency_fmv_cents = buys.sum(&:instrument_currency_fmv_cents)
    api.instrument_currency_cost_of_remaining_cents = buys.sum(&:instrument_currency_cost_of_remaining_cents)
    api.instrument_currency_unrealized_gain_cents = buys.sum(&:instrument_currency_unrealized_gain_cents)
    # Gain split rolled up from the transactions (H9, E33)
    api.unrealized_price_effect_cents = buys.sum(&:unrealized_price_effect_cents)
    api.realized_price_effect_cents = sells.sum(&:realized_price_effect_cents)
    api.portfolio_income_cents = portfolio_cashflows.where(payment_date: ..end_date).sum(:amount_cents)
    api.freeze
  end

  # Allocate sold amount proportionally to capital commitment’s ICP
  def sold_amount_allocation(commitment, _end_date)
    portfolio_investments.sum do |pi|
      next 0 unless pi.sell?

      ae = commitment.account_entries.where(name: "Investable Capital Percentage", reporting_date: ..pi.investment_date).order(:reporting_date).last
      pct = ae.amount_cents / 10_000.0
      pi.amount_cents * pct
    end
  end

  # Allocate average cost of sold units to the capital commitment
  def avg_cost_of_sold_allocation(commitment, _end_date)
    portfolio_investments.sum do |pi|
      next 0 unless pi.sell?

      ae = commitment.account_entries.where(name: "Investable Capital Percentage", reporting_date: ..pi.investment_date).order(:reporting_date).last
      pct = ae.amount_cents / 10_000.0
      avg_cost_cents * pi.quantity * pct
    end
  end

  # Perform a stock split on all related portfolio investments
  def split(ratio)
    portfolio_investments.each do |pi|
      logger.info("Stock split #{ratio} for #{pi}")
      pi.split(ratio)
    end
  end

  # Adds ransack support for additional fields
  # H2 E2 portfolio_income sorts by amount, like fmv
  include RansackerAmounts.new(fields: %w[avg_cost bought_amount sold_amount fmv cost_of_remaining cost_of_sold net_bought_amount transfer_amount unrealized_gain portfolio_income])

  # Multiple on invested capital, (FMV + sale proceeds) / (bought amount net of what was converted out). The same
  # arithmetic as PortfolioAssistantDataManager#holding_moic, which the list_portfolio_holdings MCP tool returns; this
  # one exists so the tool can filter and sort on it. A holding with nothing invested (a converted-out instrument)
  # has no multiple: NULLIF makes it NULL rather than a divide-by-zero. transfer_amount is stored negative, so
  # adding it removes the cost that moved to the new instrument; sold_amount is taken as a magnitude.
  ransacker :moic, formatter: proc { |v| v.to_d } do |_parent|
    Arel.sql("1.0 * (aggregate_portfolio_investments.fmv_cents + ABS(aggregate_portfolio_investments.sold_amount_cents)) / " \
             "NULLIF(aggregate_portfolio_investments.bought_amount_cents + aggregate_portfolio_investments.transfer_amount_cents, 0)")
  end

  # fund_id, portfolio_company_id and investment_instrument_id are what "holdings of Fund 1 / of company X" filter on
  # (MCP list_portfolio_holdings); moic is the ransacker above
  def self.ransackable_attributes(_auth_object = nil)
    %w[avg_cost bought_amount bought_quantity cost_of_remaining cost_of_sold fmv fund_id gain investment_instrument_id moic net_bought_amount portfolio_company_id portfolio_company_name portfolio_income quantity sold_amount sold_quantity transfer_amount transfer_quantity unrealized_gain updated_at]
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[fund investment_instrument portfolio_company]
  end

  # Reserved for future use
  def avg_cost_on(date); end

  # Calculates net quantity as of a given date
  # Optionally restricts to only buy transactions
  # parts: net_quantity_parts(end_date) when the caller needs this date more than once (as_of asks for the
  # net and the bought-only quantity of the same date) - read once and handed to both
  def net_quantity_on(end_date, only_buys: false, parts: nil)
    parts ||= net_quantity_parts(end_date)
    return 0 if parts[:buy_qty].zero?

    only_buys ? parts[:buy_qty] - parts[:converted_qty] : parts[:buy_qty] + parts[:sells] - parts[:converted_qty]
  end

  # net_quantity_parts for many holdings at once - { holding_id => parts } - from three grouped queries
  # instead of three per holding (a fund-ratio run values every holding for RVPI, TVPI, XIRR...).
  # Same rows and the same SUMs as #net_quantity_parts, holding by holding:
  #  - buy_qty:       portfolio_investments.buys.before(end_date).sum(:quantity)
  #  - converted_qty: fund.stock_conversions.where(from_portfolio_investment_id: <those buys>,
  #                   conversion_date: ..end_date).sum(:from_quantity) - only the holding's own fund's rows
  #  - sells:         portfolio_investments.sells.where(investment_date: ..end_date).sum(:quantity)
  # and, as there, only buy_qty when it is zero. unscope(:order): `before` orders by investment_date, which
  # a GROUP BY rejects under MySQL's ONLY_FULL_GROUP_BY (SQLite would not complain).
  def self.net_quantity_parts_by_id(holdings, end_date)
    ids = holdings.map(&:id)
    return {} if ids.empty?

    buys = PortfolioInvestment.where(aggregate_portfolio_investment_id: ids).buys.before(end_date).unscope(:order)
    buy_qty = buys.group(:aggregate_portfolio_investment_id).sum(:quantity)
    # Conversions of those buys, summed per holding in SQL (one SUM per holding over the same rows),
    # keeping only conversions recorded under the holding's own fund (fund.stock_conversions)
    converted = StockConversion.joins("INNER JOIN portfolio_investments conv_pi ON conv_pi.id = stock_conversions.from_portfolio_investment_id")
                               .joins("INNER JOIN aggregate_portfolio_investments conv_api ON conv_api.id = conv_pi.aggregate_portfolio_investment_id")
                               .where(from_portfolio_investment_id: buys.select(:id), conversion_date: ..end_date)
                               .where("stock_conversions.fund_id = conv_api.fund_id")
                               .group("conv_api.id").sum(:from_quantity)
    sells = PortfolioInvestment.where(aggregate_portfolio_investment_id: ids).sells.where(investment_date: ..end_date)
                               .unscope(:order).group(:aggregate_portfolio_investment_id).sum(:quantity)

    ids.index_with do |id|
      # An empty SUM is 0, as #net_quantity_parts' sum on no rows
      bought = buy_qty.fetch(id, 0)
      next { buy_qty: bought } if bought.zero?

      { buy_qty: bought, converted_qty: converted.fetch(id, 0), sells: sells.fetch(id, 0) }
    end
  end

  # The bought, converted and sold quantities up to end_date that net_quantity_on combines
  def net_quantity_parts(end_date)
    buys = portfolio_investments.buys.before(end_date)
    buy_qty = buys.sum(:quantity)
    return { buy_qty: buy_qty } if buy_qty.zero?

    # Adjust for stock conversions before the given date
    converted_qty = fund.stock_conversions.where(from_portfolio_investment_id: buys.pluck(:id), conversion_date: ..end_date).sum(:from_quantity)

    sells = portfolio_investments.sells.where(investment_date: ..end_date).sum(:quantity)

    { buy_qty: buy_qty, converted_qty: converted_qty, sells: sells }
  end

  # Calculates FMV as of a given date based on the latest valuation
  # FMV with the price and rate this fund accepts (PriceResolver + FxRateResolver). The open-ended
  # NAV reads this, so it is policy-aware with no NAV change (design › Bridge).
  def fmv_on_date(end_date, parts: nil)
    qty = net_quantity_on(end_date, parts:)
    return 0 if qty.zero?

    val = accepted_valuation_on(end_date)
    raise "No valuation found for #{portfolio_company.investor_name}, #{investment_instrument.name} prior to #{end_date}" unless val

    qty * val.per_share_value_in(fund.currency, end_date, fund:)
  end

  def accepted_valuation_on(end_date)
    PriceResolver.lookup(instrument: investment_instrument, owner: portfolio_company, as_of: end_date, policy: SourcePolicy.for(fund))&.valuation
  end

  # Hands each investment this holding's instrument and portfolio company, so as_of's per-investment price
  # lookups don't load the same two rows once per investment. Only where the ids match (an investment under
  # another instrument or company keeps loading its own) and only when nothing is loaded on it yet.
  def share_instrument_and_company(records)
    # Read once here: the holding's own rows (already preloaded by callers that value many holdings)
    instrument = investment_instrument
    company = portfolio_company
    records.each do |pi|
      pi.association(:investment_instrument).target = instrument if instrument && pi.investment_instrument_id == instrument.id && !pi.association(:investment_instrument).loaded?
      pi.association(:portfolio_company).target = company if company && pi.portfolio_company_id == company.id && !pi.association(:portfolio_company).loaded?
    end
  end

  # Calculates FMV in base currency (raw cents)
  def instrument_currency_fmv_on_date(end_date)
    qty = net_quantity_on(end_date)
    return 0 if qty.zero?

    val = accepted_valuation_on(end_date)
    raise "No valuation found for #{portfolio_company.investor_name}, #{investment_instrument.name} prior to #{end_date}" unless val

    qty * val.per_share_value_cents
  end

  # Sums a specific custom field (from JSON) across investments up to a given date
  def sum_custom_field(cf_name, end_date)
    portfolio_investments.where(investment_date: ..end_date).sum { |pi| (pi.json_fields[cf_name] || 0).to_d }
  end
end
