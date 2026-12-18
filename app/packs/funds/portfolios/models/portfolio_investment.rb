class PortfolioInvestment < ApplicationRecord
  # Values every valuation / sale recompute overwrites (PortfolioComputations). Auditing them wrote a row
  # per investment per recompute — over 95% of this model's update audits — and the valuation that drives
  # them is already audited on Valuation. Edits a person makes are still audited.
  AUDIT_EXCLUDED_COMPUTED_COLUMNS = %w[
    fmv_cents instrument_currency_fmv_cents entity_currency_fmv_cents tracking_fmv_cents
    net_quantity net_amount_cents quantity_as_of_date
    cost_of_remaining_cents instrument_currency_cost_of_remaining_cents
    unrealized_gain_cents instrument_currency_unrealized_gain_cents gain_cents
    unrealized_price_effect_cents realized_price_effect_cents valuation_id
    fmv_as_of fmv_exchange_rate_id fmv_exchange_rate
  ].freeze # PF-G1: the date and rate behind fmv_cents are recomputed with it, so they write no audits either

  ##########################################################
  ###################### INCLUDED MODULES ##################
  ##########################################################

  include WithFolder                   # Handles folder_path logic
  include WithSnapshot                 # Snapshot support (historical views)
  include WithExchangeRate             # Currency conversion and tracking
  include Trackable.new(audit_except: AUDIT_EXCLUDED_COMPUTED_COLUMNS) # Track changes people make, not recomputes
  include PortfolioComputations        # Financial computations
  include Memoized                     # Caching of heavy methods
  include PortfolioInvestmentCounters  # Counter cache logic
  include WithCustomField              # JSON-based custom field support
  include ForInvestor                  # Scopes for investor filtering
  include WithNextSteps                # has_many :tasks (polymorphic owner) + task template generation
  include RansackerAmounts.new(fields: %w[amount cost_of_sold fmv gain])
  include PortfolioInvestmentShared
  include WithValidationRules          # Blocker rules from the validation rule engine (e.g. date range)

  ##########################################################
  ####################### ATTRIBUTES #######################
  ##########################################################

  attr_accessor :created_by_import

  ##########################################################
  ###################### ASSOCIATIONS ######################
  ##########################################################

  belongs_to :entity
  belongs_to :portfolio_company, class_name: "Investor"
  belongs_to :investment_instrument
  belongs_to :fund, -> { with_snapshots } # Loads fund snapshot if enabled
  attr_readonly :fund_id # never moves to another fund (funds_api_security_policy_plan.md, B)
  belongs_to :aggregate_portfolio_investment, -> { with_snapshots }
  # This is the capital distribution that this PI is linked to, when sold, and proceeds are distributed
  belongs_to :capital_distribution, optional: true
  # Valuations for the investment_instrument
  has_many :valuations, through: :investment_instrument
  # This is the latest valuation that was applied to the PI for FMV
  belongs_to :valuation, optional: true

  has_many :portfolio_attributions, foreign_key: :sold_pi_id, dependent: :destroy
  has_many :buys_portfolio_attributions, class_name: "PortfolioAttribution", foreign_key: :bought_pi_id, dependent: :destroy
  has_many :stock_conversions, foreign_key: :from_portfolio_investment_id, dependent: :destroy

  has_many :account_entries, -> { where(parent_type: "PortfolioInvestment") }, foreign_key: :parent_id

  ##########################################################
  ######################## VALIDATIONS #####################
  ##########################################################

  before_validation :normalize_excused_folio_ids

  validates :investment_date, :quantity, :amount_cents, presence: true
  validates :base_amount, :amount_cents, numericality: { greater_than_or_equal_to: 0 }
  validate  :sell_quantity_allowed
  validate  :capital_distribution_id_kosher
  validates :portfolio_company_name, length: { maximum: 100 }
  validates :category, length: { maximum: 10 }, allow_blank: true
  validates :folio_id, length: { maximum: 40 }, allow_blank: true
  validates :investment_domicile, length: { maximum: 10 }, allow_blank: true
  validates :sector, length: { maximum: 100 }, allow_blank: true
  validates :sub_category, length: { maximum: 100 }, allow_blank: true
  validates :portfolio_company_name, uniqueness: { scope: %i[investment_date ex_expenses_base_amount_cents quantity investment_instrument_id fund_id entity_id ref_id] }

  ##########################################################
  ######################## CALLBACKS #######################
  ##########################################################

  before_create :update_name

  ##########################################################
  ##################### MONETIZED FIELDS ###################
  ##########################################################

  monetize :tracking_amount_cents, :tracking_fmv_cents,
           with_currency: ->(i) { i.fund.tracking_currency.presence || i.fund.currency }

  monetize :entity_currency_amount_cents, :entity_currency_fmv_cents,
           with_currency: ->(i) { i.fund.entity.currency }

  monetize :ex_expenses_base_amount_cents, :base_amount_cents, :instrument_currency_fmv_cents, :instrument_currency_cost_of_remaining_cents, :instrument_currency_unrealized_gain_cents,
           with_currency: ->(i) { i.investment_instrument&.currency || i.fund.currency }

  monetize :net_bought_amount_cents, :net_amount_cents, :ex_expenses_amount_cents,
           :amount_cents, :cost_cents, :fmv_cents, :gain_cents,
           :unrealized_gain_cents, :cost_of_sold_cents, :cost_of_remaining_cents,
           :transfer_amount_cents,
           with_currency: ->(i) { i.fund.currency }

  # Per-share values computed from the amounts (not columns, never entered), so they carry no
  # validators. With validators, the form's client-side validations computes them when a
  # rejected create re-renders the form before the amounts exist, and divides nil by quantity.
  monetize :base_cost_cents,
           disable_validation: true,
           with_currency: ->(i) { i.investment_instrument&.currency || i.fund.currency }

  monetize :sale_price_per_share_cents, :cost_of_sold_per_share_cents,
           disable_validation: true,
           with_currency: ->(i) { i.fund.currency }

  ##########################################################
  ########################## SCOPES ########################
  ##########################################################

  # Returns buys that are eligible to be matched to sells
  scope :allocatable_buys, lambda { |pc_id, inst_id|
    where("portfolio_company_id = ? AND investment_instrument_id = ? AND quantity > 0 AND net_quantity > 0", pc_id, inst_id)
      .order(investment_date: :asc)
  }

  # A lot created by a stock conversion carries the *original* investment date (so IRR keeps its
  # history) but only exists from its conversion_date. A sell dated before the conversion must not
  # be matched against it - most visibly after a merger, where ABC's lot becomes XYZ's oldest lot.
  scope :held_on, ->(date) { where("portfolio_investments.conversion_date IS NULL OR portfolio_investments.conversion_date <= ?", date) }

  # Scope: contains **all** of the given folio IDs simultaneously (AND behavior)
  scope :with_all_excused_folio_ids, lambda { |ids|
    ids = Array(ids).map(&:to_i).uniq
    where("JSON_CONTAINS(excused_folio_ids, ?)", ids.to_json)
  }

  # Since all computations, calcs, rollups, etc. are done on non-proforma records,
  default_scope { where(proforma: false) }
  scope :include_proforma, lambda {
    unscope(where: :proforma)
  }
  scope :proforma, -> { include_proforma.where(proforma: true) }

  ##########################################################
  ###################### CONSTANTS #########################
  ##########################################################

  STANDARD_COLUMNS = {
    "Portfolio Company; text-col" => "portfolio_company_name; text-col",
    "Instrument; text-col" => "investment_instrument_name; text-col",
    "Investment Date; date-col" => "investment_date; date-col",
    "Amount; num-col" => "amount; num-col",
    "Quantity; num-col" => "quantity; num-col",
    "Cost Per Share; num-col" => "cost; num-col",
    "FMV; num-col" => "fmv; num-col",
    "Unrealized Gain; num-col" => "unrealized_gain; num-col",
    "Realized Gain; num-col" => "gain; num-col",
    "FIFO Cost; num-col" => "cost_of_sold; num-col",
    "Notes; text-col" => "notes; text-col"
  }.freeze

  ADDITIONAL_COLUMNS = {
    "Tracking Amount; num-col" => "tracking_amount; num-col",
    "Tracking FMV; num-col" => "tracking_fmv; num-col",
    "Entity Currency Amount; num-col" => "entity_currency_amount; num-col",
    "Entity Currency FMV; num-col" => "entity_currency_fmv; num-col",
    "Cost Of Sold Per Share; num-col" => "cost_of_sold_per_share; num-col",
    "Sale Price Per Share; num-col" => "sale_price_per_share; num-col",
    "Sector; text-col" => "sector; text-col",
    # Filterable fields the "Add a column" picker did not offer
    "Net Quantity; num-col" => "net_quantity; num-col",
    "Sold Quantity; num-col" => "sold_quantity; num-col",
    "Snapshot Date; date-col" => "snapshot_date; date-col"
  }.freeze

  ADDITIONAL_COLUMNS_FROM = %w[fund aggregate_portfolio_investment portfolio_company valuation].freeze

  ##########################################################
  ####################### HELPERS ##########################
  ##########################################################

  def self.ag_grids_default_columns
    super.map do |col|
      if col[:key] == "portfolio_company_name"
        col.merge(data_type: "html")
      else
        col
      end
    end
  end

  def capital_distribution_id_kosher
    return if capital_distribution_id.nil?

    errors.add(:capital_distribution_id, "can only be linked to a sell investment") if buy?
    errors.add(:capital_distribution_id, "must belong to the same fund") unless capital_distribution&.fund_id == fund_id
  end

  def normalize_excused_folio_ids
    # ensures array of unique integers
    self.excused_folio_ids = Array(excused_folio_ids).map(&:to_i).uniq
  end

  def excused_folio_ids?
    excused_folio_ids.present?
  end

  def buy?
    quantity.positive?
  end

  def sell?
    quantity.negative?
  end

  def buy_sell
    buy? ? 'Buy' : 'Sell'
  end

  def non_proforma?
    !proforma
  end

  def to_s
    "#{portfolio_company_name} #{investment_instrument} #{buy_sell} #{I18n.l(investment_date)}"
  end

  def folder_path
    "#{portfolio_company.folder_path}/Portfolio Investments"
  end

  def name
    "#{portfolio_company_name} #{investment_instrument.name} #{investment_date}"
  end

  # Returns cost per share in fund currency
  def cost_cents
    quantity.positive? ? (amount_cents / quantity).abs : 0
  end

  def sale_price_per_share_cents
    quantity.negative? ? (amount_cents / quantity).abs : 0
  end

  def cost_of_sold_per_share_cents
    quantity.negative? ? (cost_of_sold_cents / quantity).abs : 0
  end

  # Returns cost per share in instrument's base currency
  def base_cost_cents
    quantity.positive? ? (base_amount_cents / quantity).abs : 0
  end

  ##########################################################
  ################### AGGREGATE SETUP ######################
  ##########################################################

  # Ensures the record is linked to an AggregatePortfolioInvestment.
  # If not linked, creates or updates it with appropriate form_type.
  def setup_aggregate
    if aggregate_portfolio_investment_id.blank?
      self.aggregate_portfolio_investment = AggregatePortfolioInvestment.find_or_initialize_by(
        fund_id: fund_id, portfolio_company_id: portfolio_company_id, entity_id: entity_id, investment_instrument_id: investment_instrument_id
      )

      aggregate_portfolio_investment.form_type = entity.form_types.where(name: "AggregatePortfolioInvestment").last
      success = aggregate_portfolio_investment.save
      logger.error "Aggregate PI setup failed: #{aggregate_portfolio_investment.errors.full_messages}" unless success
      success
    elsif aggregate_portfolio_investment.form_type_id.blank?
      aggregate_portfolio_investment.form_type = entity.form_types.where(name: "AggregatePortfolioInvestment").last
      aggregate_portfolio_investment.save
    else
      true
    end
  end

  ##########################################################
  ################### AMOUNT COMPUTATION ###################
  ##########################################################

  # Computes final amount_cents and sets base_amount, transfer_amount, etc.
  # Handles currency conversion if needed between base and fund currencies.
  def compute_amount_cents
    # Add any explicitly declared expenses (recorded in base currency)
    self.base_amount_cents = ex_expenses_base_amount_cents + expense_cents

    if fund.currency == investment_instrument.currency || investment_instrument.currency.nil?
      # No conversion needed — same currency
      self.ex_expenses_amount_cents = ex_expenses_base_amount_cents
      self.amount_cents = base_amount_cents
    else
      # Convert both fields to fund currency
      self.ex_expenses_amount_cents = convert_currency(
        investment_instrument.currency, fund.currency, ex_expenses_base_amount_cents, investment_date
      )

      self.amount_cents = convert_currency(
        investment_instrument.currency, fund.currency, base_amount_cents, investment_date
      )

      # Store the actual exchange rate used
      self.exchange_rate = get_exchange_rate(investment_instrument.currency, fund.currency, investment_date)
    end

    # Transfer amount is computed as cost * transferred quantity
    self.transfer_amount_cents = -transfer_quantity * cost_cents
  end

  ##########################################################
  ####################### EXPENSES #########################
  ##########################################################

  # Sums up all form custom fields tagged as 'Expense'
  def expense_cents
    # No form type means no custom fields - and form_custom_fields through a nil form_type would still
    # run a query that can never match, once per investment in UpdatePortfolioInvestmentsJob
    expense_fields = form_type_id.present? ? form_custom_fields.where(meta_data: "Expense").pluck(:name) : []

    # Convert values to cents and sum
    total = expense_fields.filter_map do |name|
      json_fields[name].to_d
    rescue StandardError
      nil
    end.sum * 100

    # Now add up all the account entries tagged as 'Expense' for this investment. The filter is a
    # support-set expression evaluated on this investment (none is stored in production): safe_eval!
    # in every mode, the expense_filter sandbox profile in log / enforce mode (C2)
    # (read inline, not into a local, so the binding the filter sees keeps exactly its old locals)
    if entity.entity_setting.portflio_expense_account_entry_filter.present?
      total += FormulaSandbox.evaluate(entity.entity_setting.portflio_expense_account_entry_filter, binding,
                                       profile: "expense_filter", context: "EntitySetting portflio_expense_account_entry_filter").sum(:amount_cents)
    end

    # Negative if sell, positive if buy
    buy? ? total : -total
  end

  ##########################################################
  ################ SNAPSHOT & TEMPORAL HELPERS #############
  ##########################################################

  # Computes cumulative quantity as of a date across all matching PIs
  def compute_quantity_as_of_date
    self.quantity_as_of_date = aggregate_portfolio_investment
                               .portfolio_investments
                               .where(investment_date: ..investment_date)
                               .sum(:quantity)
  end

  # Returns a copy of the record with values as of the given date
  def as_of(end_date)
    compute_all_numbers_on(end_date)
  end

  ##########################################################
  #################### CALLBACK METHODS ####################
  ##########################################################

  # Fills in portfolio_company_name from associated record
  def update_name
    self.portfolio_company_name ||= portfolio_company.investor_name
  end

  ##########################################################
  ################# AGGREGATE METRIC UPDATE ################
  ##########################################################

  # Forces recomputation of aggregate-level cost metrics
  def compute_avg_cost
    aggregate_portfolio_investment.reload
    aggregate_portfolio_investment.save
  end

  ##########################################################
  #################### ATTRIBUTION SETUP ###################
  ##########################################################

  # Links this investment (sell) to its buys for gain allocation
  def setup_attribution
    AttributionService.new(self).setup_attribution
  end

  ##########################################################
  ################### STOCK SPLITTING ######################
  ##########################################################

  # Applies a stock split (used for backward adjustments)
  def split(stock_split_ratio)
    StockSplitter.new(self).split(stock_split_ratio)
  end

  ##########################################################
  ################# DUPLICATE SELL DETECTION ###############
  ##########################################################

  # Sells matching `candidate`'s date/quantity/amount/company/instrument/fund/entity,
  # ignoring ref_id — ref_id is exactly the field used to tell two otherwise-identical
  # sells apart, so it must stay out of the match itself. Used by the duplicate-PI
  # confirmation flow (PortfolioInvestmentsController#check_duplicate_sell) to warn the
  # user before save, instead of letting a second identical sell silently get a wrong
  # realized gain out of AttributionService (see the row-locking fix there for the other
  # half of this bug: even a non-duplicate concurrent sell could race on the same buy lot).
  def self.matching_sells(candidate)
    scope = sells.where(
      portfolio_company_id: candidate.portfolio_company_id,
      investment_instrument_id: candidate.investment_instrument_id,
      fund_id: candidate.fund_id,
      entity_id: candidate.entity_id,
      investment_date: candidate.investment_date,
      quantity: candidate.quantity,
      ex_expenses_base_amount_cents: candidate.ex_expenses_base_amount_cents
    )
    # Only exclude self when editing a persisted record; a brand-new candidate has no id yet.
    candidate.id.present? ? scope.where.not(id: candidate.id) : scope
  end

  ##########################################################
  ################## RANSACK SEARCH SUPPORT ################
  ##########################################################

  def self.ransackable_attributes(_auth_object = nil)
    %w[
      amount cost_of_sold created_at fmv folio_id gain investment_date
      net_quantity notes portfolio_company_name quantity sector sold_quantity
      updated_at snapshot_date snapshot portfolio_company_id fund_id
    ].sort
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[fund portfolio_company investment_instrument]
  end
end
