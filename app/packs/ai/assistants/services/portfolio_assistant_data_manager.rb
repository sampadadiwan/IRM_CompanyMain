# PortfolioAssistantDataManager
#
# Handles business logic and data retrieval for the PortfolioAssistant.
# Focused on portfolio company specific data: valuations, investments, KPIs, and documents.
#
class PortfolioAssistantDataManager
  # Documents are named, opened and analysed only when the user may open them (security review H1)
  include AssistantDocumentAccess

  include WithFilterParams

  # Query object for filtering Investors/portfolio companies. HasScope only ever invokes
  # scopes declared here, so an LLM-supplied `scope` string can never reach an arbitrary
  # method (e.g. `destroy_all`) the way a raw `relation.send(scope)` could.
  class InvestorQuery
    include HasScope

    has_scope :portfolio_companies, type: :boolean
    has_scope :not_portfolio_companies, type: :boolean
    has_scope :advisors, type: :boolean
    has_scope :rms, type: :boolean
    has_scope :without_investor_accesses, type: :boolean

    def perform(collection:, params:)
      apply_scopes(collection, params)
    end
  end

  # Query object for filtering Valuations.
  class ValuationQuery
    include HasScope

    has_scope :with_synthetic, type: :boolean

    def perform(collection:, params:)
      apply_scopes(collection, params)
    end
  end

  # Query object for filtering Documents.
  class DocumentQuery
    include HasScope

    has_scope :approved, type: :boolean
    has_scope :not_approved, type: :boolean
    has_scope :template, type: :boolean
    has_scope :not_template, type: :boolean
    has_scope :sent_for_esign, type: :boolean
    has_scope :not_sent_for_esign, type: :boolean
    has_scope :signed, type: :boolean
    has_scope :esign_status_completed, type: :boolean
    has_scope :esign_status_failed, type: :boolean
    has_scope :esign_status_requested, type: :boolean

    def perform(collection:, params:)
      apply_scopes(collection, params)
    end
  end

  # Query object for filtering PortfolioInvestments.
  class PortfolioInvestmentQuery
    include HasScope

    has_scope :buys, type: :boolean
    has_scope :sells, type: :boolean
    has_scope :conversions, type: :boolean
    has_scope :distributed, type: :boolean
    has_scope :not_distributed, type: :boolean
    has_scope :proforma, type: :boolean
    has_scope :non_proforma, type: :boolean

    def perform(collection:, params:)
      apply_scopes(collection, params)
    end
  end

  # Query object for filtering holdings (AggregatePortfolioInvestment, one row per fund x company x instrument).
  # The status scopes are mutually exclusive and, together, cover every holding with nothing left to hold, so
  # "written off" can never be confused with "sold" or "converted into another instrument":
  #   held         quantity still held
  #   exited       nothing left, and the sale brought in proceeds
  #   written_off  nothing left, never sold for anything and never converted (the cost is simply gone)
  #   converted    nothing left because it became another instrument (CCD -> equity); the cost moved with it
  # HOLDING_STATUS_SQL is the single definition, shared with the row-level status in #holding_status.
  class HoldingQuery
    include HasScope

    T = "aggregate_portfolio_investments"

    has_scope(:held, type: :boolean) { |_c, scope, _v| scope.where("#{T}.quantity > 0") }
    has_scope(:exited, type: :boolean) do |_c, scope, _v|
      scope.where("#{T}.quantity <= 0 AND #{T}.bought_quantity > 0 AND #{T}.sold_amount_cents <> 0")
    end
    has_scope(:written_off, type: :boolean) do |_c, scope, _v|
      scope.where("#{T}.quantity <= 0 AND #{T}.bought_quantity > 0 AND #{T}.sold_amount_cents = 0 AND #{T}.transfer_quantity = 0")
    end
    has_scope(:converted, type: :boolean) do |_c, scope, _v|
      scope.where("#{T}.quantity <= 0 AND #{T}.bought_quantity > 0 AND #{T}.sold_amount_cents = 0 AND #{T}.transfer_quantity > 0")
    end

    def perform(collection:, params:)
      apply_scopes(collection, params)
    end
  end

  # Query object for filtering KPIs.
  class KpiQuery
    include HasScope

    has_scope :actuals, type: :boolean
    has_scope :budgets, type: :boolean
    has_scope :ics, type: :boolean
    has_scope :monthly, type: :boolean
    has_scope :quarterly, type: :boolean
    has_scope :yearly, type: :boolean
    has_scope :ytd, type: :boolean
    # The firm's own red / amber / green rule on the KPI. The column is JSON, so it is compared as text: a plain where never matches
    %w[red amber green].each { |colour| has_scope(colour.to_sym, type: :boolean) { |_c, scope, _v| scope.where("kpis.rag_status->>'$' = ?", colour) } }

    def perform(collection:, params:)
      Rails.logger.debug { "[KpiQuery] perform called with collection class: #{collection.klass.name}, params: #{params.inspect}" }
      result = apply_scopes(collection, params)
      Rails.logger.debug { "[KpiQuery] perform returning collection with SQL: #{result.to_sql}" }
      result
    end
  end

  # Server-side ceiling applied whenever a caller (the LLM) doesn't supply an explicit
  # `limit`. Prompt instructions alone ("ALWAYS pass limit") are not a reliable guardrail --
  # this backstops it in code so an unfiltered/unlimited-looking request can't pull an
  # unbounded result set into the LLM's context.
  DEFAULT_QUERY_LIMIT = 500

  def initialize(user:)
    @user = user
  end

  # Applies the caller's limit if given, otherwise falls back to DEFAULT_QUERY_LIMIT.
  def bounded_limit(relation, limit)
    relation.limit(FundAssistantDataManager.row_cap(limit))
  end
  private :bounded_limit

  # Returns an error hash when `scope` was supplied but isn't declared on `query_class` (a
  # HasScope-including *Query class). Before this, an unrecognized/hallucinated scope name
  # was silently dropped -- the LLM's tool call looked successful but quietly returned an
  # *unfiltered* result, with no signal that the requested scope didn't exist. Returns nil
  # when scope is blank or recognized, so callers can `return error if error`. Not used by
  # list_portfolio_kpis, which has its own deliberate compound-scope fallback behavior.
  def unrecognized_scope_error(query_class, scope)
    return nil if scope.blank? || query_class.scopes_configuration.key?(scope.to_sym)

    { error: "Unknown scope '#{scope}'. Valid scopes: #{query_class.scopes_configuration.keys.join(', ')}" }
  end
  private :unrecognized_scope_error

  # Resolves a single portfolio_company_id (when given) to a 1-element id array, or --
  # when nil -- to every portfolio company id the user is allowed to see. Centralizes the
  # "optional company scope" fallback shared by list_valuations/list_portfolio_investments/
  # list_documents so a chart/report request that spans the whole portfolio doesn't need a
  # company pre-resolved first.
  def resolve_owner_ids(portfolio_company_id)
    scope = Pundit.policy_scope(@user, Investor).portfolio_companies
    if portfolio_company_id.present?
      scope.where(id: portfolio_company_id).pluck(:id)
    else
      scope.pluck(:id)
    end
  end
  private :resolve_owner_ids

  # Lists portfolio companies (Investors with category 'Portfolio Company').
  def list_portfolio_companies(fund_ids: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    Rails.logger.debug { "[PortfolioAssistantDataManager] list_portfolio_companies called with scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}, aggregate: #{aggregate.inspect}" }
    ransack_query = query || {}
    ransack_query[:s] ||= sort if sort.present?

    relation = Pundit.policy_scope(@user, Investor).portfolio_companies
    # A company is in a fund when the fund has an investment in it
    relation = relation.where(id: PortfolioInvestment.where(fund_id: McpListToolSupport.funds_for(@user, fund_ids)).select(:portfolio_company_id)) if fund_ids.present?

    # Route scope through a declared allowlist (HasScope), never a raw `send` -- Investor
    # (like every AR model) responds_to? real methods such as destroy_all/delete_all/
    # update_all, so `relation.send(scope) if relation.respond_to?(scope)` would let an
    # LLM-supplied scope string execute one of those against every row this user can see.
    scope_error = unrecognized_scope_error(InvestorQuery, scope)
    return scope_error if scope_error

    scope_params = scope.present? ? { scope.to_sym => true } : {}
    relation = InvestorQuery.new.perform(collection: relation, params: scope_params)
    results = relation.ransack(ransack_query).result

    return FundAssistantDataManager.new(user: @user).send(:perform_aggregation, results, aggregate, field: query&.dig(:aggregate_field), group_by: query&.dig(:group_by)) if aggregate.present?

    results = bounded_limit(results, limit)

    CutList.map(results) do |c|
      {
        id: c.id,
        name: c.investor_name,
        category: c.category,
        city: c.city,
        tags: c.tag_list,
        view_link: "/investors/#{c.id}"
      }
    end
  end

  # Gets basic details for a specific portfolio company.
  def get_portfolio_company_details(portfolio_company_id:)
    Rails.logger.debug { "[PortfolioAssistantDataManager] get_portfolio_company_details called with portfolio_company_id: #{portfolio_company_id.inspect}" }
    # S-2 — scope + show? (enable_investors), as the company's show screen
    company = AssistantRecordAccess.find(@user, Pundit.policy_scope(@user, Investor).portfolio_companies, portfolio_company_id)
    return "Portfolio Company not found or access denied" unless company

    {
      id: company.id,
      name: company.investor_name,
      category: company.category,
      primary_email: company.primary_email,
      tags: company.tag_list.to_s,
      city: company.city,
      amount_invested: company.amount_invested.format,
      # "never" when there is no note: a new company carries a made-up date ten years back, which was read out as the last contact
      last_interaction: LastContact.on(@user, company)&.then { |day| I18n.l(day) } || LastContact::NEVER,
      view_link: "/investors/#{company.id}"
    }
  end

  # Lists valuations for a portfolio company. When portfolio_company_id is omitted, lists
  # across every portfolio company the user can see instead -- this is what lets
  # plot_chart_from_query(resource: "valuations") work without pre-resolving a single
  # company; previously portfolio_company_id was a mandatory keyword here, which raised
  # ArgumentError whenever that tool's generic fetch path called this without one.
  def list_valuations(portfolio_company_id: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    Rails.logger.debug { "[PortfolioAssistantDataManager] list_valuations called with portfolio_company_id: #{portfolio_company_id.inspect}, scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}, aggregate: #{aggregate.inspect}" }
    owner_ids = resolve_owner_ids(portfolio_company_id)
    return [] if owner_ids.empty?

    ransack_query = query || {}
    ransack_query[:s] ||= sort if sort.present?

    relation = Pundit.policy_scope(@user, Valuation).includes(:portfolio_company, :entity, :investment_instrument).where(owner_type: 'Investor', owner_id: owner_ids)

    # See list_portfolio_companies above for why this must be a declared allowlist, not a raw send.
    scope_error = unrecognized_scope_error(ValuationQuery, scope)
    return scope_error if scope_error

    scope_params = scope.present? ? { scope.to_sym => true } : {}
    relation = ValuationQuery.new.perform(collection: relation, params: scope_params)
    results = relation.ransack(ransack_query).result

    return FundAssistantDataManager.new(user: @user).send(:perform_aggregation, results, aggregate, field: query&.dig(:aggregate_field), group_by: query&.dig(:group_by)) if aggregate.present?

    # Newest first unless asked otherwise: a cut list must lose the oldest prices, never the latest
    results = results.order(valuation_date: :desc, id: :desc) if ransack_query[:s].blank?
    results = bounded_limit(results, limit)
    earlier = valuations_before(results)
    converted = conversion_prices(results)

    CutList.map(results) do |v|
      before = earlier[v.id]
      {
        id: v.id,
        entity: v.entity.name,
        owner: v.portfolio_company&.investor_name,
        instrument: v.investment_instrument&.name,
        valuation_date: (I18n.l(v.valuation_date) if v.valuation_date),
        per_share_value: (v.per_share_value_cents / 100.0),
        currency: v.currency,
        source: v.source,
        # Whole-company value in the same currency, where one was recorded
        company_valuation: (Money.new(v.valuation_cents, v.currency).format if v.valuation_cents.to_d.positive?),
        change_percent: (((v.per_share_value_cents - before) / before * 100).to_f.round(1) if before&.positive?),
        investment_instrument_id: v.investment_instrument_id,
        synthetic: v.synthetic,
        # CareFirst, 5 July 2026 at 264.16, read as a fall of a fifth: it is what a note turned into shares at
        note: (CONVERSION_PRICE if v.source == "cost" && converted.include?([v.investment_instrument_id, v.valuation_date])),
        view_link: "/valuations/#{v.id}"
      }
    end
  end

  CONVERSION_PRICE = "The price a note was turned into shares at, which was agreed with the note. It is not a valuation, and not a fall or a rise in value.".freeze

  # [instrument id, day] of the prices on this page that a conversion recorded: it writes them as a purchase does, with nothing to tell them apart
  def conversion_prices(page)
    paid = page.select { |valuation| valuation.source == "cost" }
    return Set.new if paid.empty?

    Pundit.policy_scope(@user, PortfolioInvestment).unscope(:order).where(investment_instrument_id: paid.map(&:investment_instrument_id).uniq).where.not(conversion_date: nil)
          .distinct.pluck(:investment_instrument_id, :investment_date).to_set
  end

  # Valuation id => the valuation before it of the same instrument, so that a change is never left to the model. The price of a purchase
  # stands in only when nothing was valued before, as in compare_portfolio_holdings, and is not itself a change in value. Read together
  def valuations_before(page)
    instruments = page.map(&:investment_instrument_id).uniq
    # A long feed of market prices is not a history anyone reads out
    return {} if instruments.empty? || instruments.size > MAX_COMPARED_INSTRUMENTS

    history = Pundit.policy_scope(@user, Valuation).where(owner_type: "Investor", investment_instrument_id: instruments, valuation_date: ..page.map(&:valuation_date).max)
                    .unscope(:order).order(:valuation_date, :id).pluck(:id, :investment_instrument_id, :owner_id, :source, :per_share_value_cents)
    history.group_by { |_id, instrument, owner, *| [instrument, owner] }.values.each_with_object({}) do |same, found|
      paid = valued = nil
      same.each do |id, _instrument, _owner, source, price|
        next paid = price if source == "cost"

        found[id] = valued || paid
        valued = price
      end
    end
  end
  private :valuations_before
  MAX_COMPARED_INSTRUMENTS = 25

  # Lists portfolio investments for a portfolio company. As with list_valuations,
  # portfolio_company_id is optional and falls back to every portfolio company the user
  # can see -- required for plot_chart_from_query(resource: "portfolio_investments"),
  # which the system prompt explicitly directs the model to use for cross-portfolio charts.
  def list_portfolio_investments(portfolio_company_id: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    Rails.logger.debug { "[PortfolioAssistantDataManager] list_portfolio_investments called with portfolio_company_id: #{portfolio_company_id.inspect}, scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}, aggregate: #{aggregate.inspect}" }
    owner_ids = resolve_owner_ids(portfolio_company_id)
    return [] if owner_ids.empty?

    ransack_query = query || {}
    ransack_query[:s] ||= sort if sort.present?

    relation = Pundit.policy_scope(@user, PortfolioInvestment).includes(:fund, :portfolio_company, :investment_instrument, :valuation).where(portfolio_company_id: owner_ids)

    # See list_portfolio_companies above for why this must be a declared allowlist, not a raw
    # send. PortfolioInvestmentQuery already existed above but was unused here -- this call
    # site was the vulnerable one.
    scope_error = unrecognized_scope_error(PortfolioInvestmentQuery, scope)
    return scope_error if scope_error

    scope_params = scope.present? ? { scope.to_sym => true } : {}
    relation = PortfolioInvestmentQuery.new.perform(collection: relation, params: scope_params)

    results = relation.ransack(ransack_query).result

    return FundAssistantDataManager.new(user: @user).send(:perform_aggregation, results, aggregate, field: query&.dig(:aggregate_field), group_by: query&.dig(:group_by)) if aggregate.present?

    # Newest first unless asked otherwise: a cut list must lose the oldest, and "our last three purchases" are the first three
    results = results.order(investment_date: :desc, id: :desc) if ransack_query[:s].blank?
    results = bounded_limit(results, limit)

    splits = splits_of(results)
    CutList.map(results) do |i|
      {
        id: i.id,
        fund: i.fund&.name,
        portfolio_company: i.portfolio_company&.investor_name,
        instrument: i.investment_instrument&.name,
        investment_date: (I18n.l(i.investment_date) if i.investment_date),
        conversion_date: (I18n.l(i.conversion_date) if i.conversion_date),
        instrument_currency: i.investment_instrument&.currency.to_s,
        amount: i.amount.format,
        ex_expenses_amount: i.ex_expenses_amount.format,
        net_amount: i.net_amount.format,
        quantity: i.quantity,
        valuation: i.valuation&.to_s,
        buy: i.buy?,
        transaction: transaction_kind(i),
        amount_in_instrument_currency: (i.base_amount.format if i.investment_instrument && i.investment_instrument.currency != i.fund&.currency),
        sale_multiple: sale_multiple(i),
        portfolio_company_id: i.portfolio_company_id,
        valuation_id: i.valuation_id,
        valuation_date: i.valuation&.valuation_date&.iso8601,
        valuation_source: i.valuation&.source,
        fmv_as_of: i.fmv_as_of&.iso8601,
        fmv_exchange_rate: i.fmv_exchange_rate&.to_f,
        investment_instrument_id: i.investment_instrument_id,
        sold_quantity: (i.sold_quantity if i.buy?),
        transfer_quantity: (i.transfer_quantity if i.buy?),
        transfer_amount: (i.transfer_amount.format if i.buy?),
        net_quantity: (i.net_quantity if i.buy?),
        cost_of_remaining: (i.cost_of_remaining.format if i.buy?),
        cost_per_share: (i.cost.format if i.buy?),
        fmv: i.fmv.format,
        sale_price_per_share: (i.sale_price_per_share.format if i.sell?),
        cost_of_sold: (i.cost_of_sold.format if i.sell?),
        cost_of_sold_per_share: (i.cost_of_sold_per_share.format if i.sell?),
        gain: (i.gain.format if i.sell?),
        unrealized_gain: (i.unrealized_gain.format unless i.sell?),
        startup: i.startup,
        proforma: i.proforma,
        adjusted_for: splits[i.investment_instrument_id],
        view_link: "/portfolio_investments/#{i.id}"
      }
    end
  end

  # A share split rewrites the units and prices of every purchase before it: "56.42 a share" was 282.10 on the day, and nothing on the row said so
  # @return [Hash] instrument id => "1:5 split…"
  def splits_of(investments)
    StockAdjustment.where(investment_instrument_id: investments.map(&:investment_instrument_id).uniq).order(:id).pluck(:investment_instrument_id, :adjustment).group_by(&:first)
                   .transform_values { |rows| "units and prices are after a split or bonus of #{rows.map { |_, by| "#{by.to_f.to_s.delete_suffix('.0')} for 1" }.join(', then ')}: before it, units were fewer and prices higher" }
  end
  private :splits_of

  # What one row is, in a word: a converted-in purchase put no new money in
  def transaction_kind(investment)
    return "sale" if investment.sell?

    investment.conversion_date ? "converted from another instrument" : "purchase"
  end
  private :transaction_kind

  # What a sale brought in for each unit of money the sold units had cost
  def sale_multiple(investment)
    cost = investment.cost_of_sold_cents.to_d.abs
    (investment.amount_cents.to_d.abs / cost).to_f.round(2) if investment.sell? && cost.positive?
  end
  private :sale_multiple

  # Money fields of a holding returned (and summable) in major units of the FUND's currency.
  HOLDING_MONEY_FIELDS = %w[fmv cost_of_remaining unrealized_gain gain portfolio_income bought_amount sold_amount
                            cost_of_sold transfer_amount].freeze
  HOLDING_QUANTITY_FIELDS = %w[quantity bought_quantity sold_quantity transfer_quantity].freeze

  # Lists positions: one row per fund x portfolio company x instrument (AggregatePortfolioInvestment), with cost, FMV,
  # realised and unrealised gain, income and MOIC. Rows come from AggregatePortfolioInvestmentPolicy's scope, so a fund
  # the user cannot see never contributes a row or a total; snapshot rows are excluded by the model's default scope.
  # Money is in the FUND's currency (the instrument's own currency is a separate field), and totals are split by
  # currency rather than added across funds that report in different ones.
  def list_portfolio_holdings(fund_ids: nil, portfolio_company_id: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    ransack_query = (query || {}).with_indifferent_access
    aggregate_field = ransack_query.delete(:aggregate_field)
    group_by = ransack_query.delete(:group_by)
    ransack_query[:s] ||= sort if sort.present?

    relation = Pundit.policy_scope(@user, AggregatePortfolioInvestment)
    relation = relation.where(portfolio_company_id: resolve_owner_ids(portfolio_company_id)) if portfolio_company_id.present?
    relation = relation.where(fund_id: McpListToolSupport.funds_for(@user, fund_ids)) if fund_ids.present?

    scope_error = unrecognized_scope_error(HoldingQuery, scope)
    return scope_error if scope_error

    relation = HoldingQuery.new.perform(collection: relation, params: scope.present? ? { scope.to_sym => true } : {})
    results = relation.ransack(ransack_query).result

    return holdings_aggregation(results, aggregate, field: aggregate_field, group_by: group_by) if aggregate.present?

    results = results.includes(:fund, :investment_instrument)
    results = results.order(:fund_id, :portfolio_company_name, :id) if ransack_query[:s].blank?
    page = bounded_limit(results, limit)
    irrs = holding_irrs(page.map(&:id))
    CutList.map(page) { |h| holding_row(h).merge(nothing_back?(h) ? NO_IRR : irrs.fetch(h.id, NO_IRR)) }
  end

  NO_IRR = { irr_percent: nil, irr_as_of: nil }.freeze

  # No value and never sold for anything: its IRR is stored as 0, and "0 percent a year" is neither what losing everything means nor what
  # having no price means. The same for an instrument wholly converted into another
  def nothing_back?(holding) = holding.fmv_cents.zero? && holding.sold_amount_cents.zero?
  private :nothing_back?

  # Holding id => its stored IRR, the figure the portfolio screens show: worked out by the fund's ratio run in the fund's currency, as of
  # that run's date. One query for the page. The value is a percentage (45.51), nil when the cash flows have no rate.
  # The other currencies' ("IRR (USD)") and Scenario Studio's what-ifs are left out.
  def holding_irrs(ids)
    # A ratio follows its own policy: an investor sees it only where the fund shows ratios
    Pundit.policy_scope(@user, FundRatio)
          .where(owner_type: "AggregatePortfolioInvestment", owner_id: ids, name: "IRR", latest: true, computation_context_id: nil)
          .where(scenario: ["Default", nil]).pluck(:owner_id, :value, :end_date)
          .to_h { |id, value, as_of| [id, { irr_percent: value&.to_f&.round(2), irr_as_of: as_of&.iso8601 }] }
  end
  private :holding_irrs

  # One holding as the CFO reads it. Amounts are plain numbers in major units of `currency` (the fund's);
  # *_in_instrument_currency are the same figures in the instrument's own currency.
  def holding_row(holding)
    fund = holding.fund
    instrument = holding.investment_instrument
    {
      id: holding.id,
      fund: fund&.name,
      fund_id: holding.fund_id,
      currency: fund&.currency,
      portfolio_company: holding.portfolio_company_name,
      portfolio_company_id: holding.portfolio_company_id,
      instrument: instrument&.name,
      instrument_category: instrument&.category,
      instrument_sub_category: instrument&.sub_category,
      sector: instrument&.sector,
      instrument_currency: instrument&.currency,
      status: holding_status(holding),
      quantity: holding.quantity.to_f,
      invested: holding_invested(holding),
      cost_of_remaining: holding_major(holding.cost_of_remaining_cents),
      fmv: holding_major(holding.fmv_cents),
      unrealized_gain: holding_major(holding.unrealized_gain_cents),
      realized_gain: holding_major(holding.gain_cents),
      sale_proceeds: holding_major(holding.sold_amount_cents.abs),
      portfolio_income: holding_major(holding.portfolio_income_cents),
      moic: holding_moic(holding),
      fmv_in_instrument_currency: holding_major(holding.instrument_currency_fmv_cents),
      cost_of_remaining_in_instrument_currency: holding_major(holding.instrument_currency_cost_of_remaining_cents),
      unrealized_gain_in_instrument_currency: holding_major(holding.instrument_currency_unrealized_gain_cents),
      view_link: "/aggregate_portfolio_investments/#{holding.id}"
    }
  end
  private :holding_row

  # Cents as a plain Float in major units. A BigDecimal would reach the client as a string ("2500.0").
  def holding_major(cents)
    (cents.to_d / 100).to_f
  end
  private :holding_major

  # Same rules as HoldingQuery's scopes (and the same order of tests), evaluated on a loaded row.
  def holding_status(holding)
    return "held" if holding.quantity.positive?
    return "no_purchases" unless holding.bought_quantity.positive?
    return "exited" unless holding.sold_amount_cents.zero?

    holding.transfer_quantity.positive? ? "converted" : "written_off"
  end
  private :holding_status

  # What was paid for the holding, less the cost that moved to another instrument on conversion
  # (transfer_amount is stored negative). Major units.
  def holding_invested(holding)
    holding_major(holding.bought_amount_cents + holding.transfer_amount_cents)
  end
  private :holding_invested

  # (FMV + sale proceeds) / invested, rounded to 2 places; nil when nothing was invested (e.g. everything converted
  # out) so a missing multiple is never read as 0.00x. Income is not in it. The SQL twin is the :moic ransacker on
  # AggregatePortfolioInvestment, kept in step so filter, sort and displayed value agree.
  def holding_moic(holding)
    invested = holding.bought_amount_cents + holding.transfer_amount_cents
    return nil unless invested.positive?

    ((holding.fmv_cents + holding.sold_amount_cents.abs) / invested).to_f.round(2)
  end
  private :holding_moic

  # count / sum / group_by over holdings, in SQL. Money is returned in MAJOR units and always split by the fund's
  # currency (never one number across INR and USD funds); quantities are plain sums. A group_by dimension is taken only
  # from the ontology's groupable fields, so nothing the client typed reaches the SQL.
  def holdings_aggregation(results, aggregate, field:, group_by:)
    entity = McpOntology["portfolio_holding"]
    results = results.unscope(:order)
    table = "aggregate_portfolio_investments"

    case aggregate.to_s
    when "count"
      { count: results.count }
    when "sum"
      column, money = holding_sum_column(field)
      return { error: "aggregate_field must be one of #{(HOLDING_MONEY_FIELDS + HOLDING_QUANTITY_FIELDS).join(', ')}" } unless column
      return { total: results.sum(Arel.sql(column)).to_f } unless money

      by_currency = holding_sums(results, column).transform_keys(&:last)
      return { total: 0 } if by_currency.empty?
      return { total: holding_major(by_currency.values.first), currency: by_currency.keys.first } if by_currency.size == 1

      { totals_by_currency: by_currency.map { |currency, cents| { currency: currency, total: holding_major(cents) } },
        warning: "Funds in different currencies: returned per currency, not added together." }
    when "group_by"
      spec = entity.fields[group_by.to_s]
      return { error: "Unknown group_by field '#{group_by}'." } unless spec && entity.groupable_fields.include?(group_by.to_s)

      # A name on the fund or instrument is grouped by its id in SQL and named here: MySQL (only_full_group_by) refuses a
      # group by a sub-select, so these groupings failed outside the tests
      key_column, label = HOLDING_GROUP_KEYS[group_by.to_s] || ["#{table}.#{group_by}", nil]
      named = ->(pairs) { holding_group_names(pairs, label) }
      return { groups: named.call(results.group(Arel.sql(key_column)).count).map { |key, n| { group: key, count: n } } } if field.to_s == "id"

      column, money = holding_sum_column(field)
      return { error: "aggregate_field must be one of #{(HOLDING_MONEY_FIELDS + HOLDING_QUANTITY_FIELDS).join(', ')} or id" } unless column
      return { groups: named.call(results.group(Arel.sql(key_column)).sum(Arel.sql(column))).map { |key, v| { group: key, total: v.to_f } } } unless money

      grouped = named.call(holding_sums(results, column, Arel.sql(key_column)))
      { groups: grouped.map { |(key, currency), cents| { group: key, currency: currency, total: holding_major(cents) } },
        note: "Each group is split by the fund's currency." }
    else
      { error: "Unsupported aggregation type: #{aggregate}" }
    end
  end
  private :holdings_aggregation

  # @return [Hash{Array => Numeric}] sums keyed by [*group, fund currency]. Grouped by fund in SQL and folded into
  #   currencies here: MySQL (only_full_group_by) refuses a group by a sub-select of the fund's currency, so every
  #   holdings total failed outside the tests
  def holding_sums(results, column, *group)
    by_fund = results.group(*group, "aggregate_portfolio_investments.fund_id").sum(Arel.sql(column))
    currencies = Fund.where(id: by_fund.keys.map { |key| Array(key).last }.uniq).pluck(:id, :currency).to_h
    by_fund.each_with_object({}) do |(key, sum), sums|
      *head, fund_id = Array(key)
      grouped_key = [*head, currencies[fund_id]]
      sums[grouped_key] = sums.fetch(grouped_key, 0) + sum
    end
  end
  private :holding_sums

  # group_by field => [the id column grouped in SQL, [model, attribute] that names it]
  HOLDING_GROUP_KEYS = {
    "fund_name" => ["aggregate_portfolio_investments.fund_id", ["Fund", :name]],
    **%w[name category sub_category sector currency].to_h do |attr|
      ["investment_instrument_#{attr}", ["aggregate_portfolio_investments.investment_instrument_id", ["InvestmentInstrument", attr.to_sym]]]
    end
  }.freeze

  # Replaces the id at the front of each key with the name it stands for, and adds up keys that end up the same
  # (two instruments in one sector are one group)
  def holding_group_names(pairs, label)
    return pairs unless label

    model, attr = label
    ids = pairs.keys.map { |key| Array(key).first }.uniq
    names = model.constantize.where(id: ids).pluck(:id, attr).to_h
    pairs.each_with_object({}) do |(key, value), out|
      id, *rest = Array(key)
      named = rest.empty? ? names[id] : [names[id], *rest]
      out[named] = out.fetch(named, 0) + value
    end
  end
  private :holding_group_names

  # @return [Array(String, Boolean), nil] the SQL column and whether it is money (cents), nil when not summable
  def holding_sum_column(field)
    name = field.to_s
    if HOLDING_MONEY_FIELDS.include?(name)
      ["aggregate_portfolio_investments.#{name}_cents", true]
    elsif HOLDING_QUANTITY_FIELDS.include?(name)
      ["aggregate_portfolio_investments.#{name}", false]
    end
  end
  private :holding_sum_column

  # Lists KPIs for portfolio companies.
  def list_portfolio_kpis(portfolio_company_ids: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    Rails.logger.debug { "[PortfolioAssistantDataManager] list_portfolio_kpis called with portfolio_company_ids: #{portfolio_company_ids.inspect}, scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}, aggregate: #{aggregate.inspect}" }
    # When portfolio_company_ids is provided, scope KPIs to those specific companies.
    # When nil (e.g. LLM calls with only scope/query filters), fall back to all portfolio
    # companies the user has access to — prevents a silent [] return from WHERE id IS NULL.
    # NOTE: portfolio_company_ids was previously required, causing two problems:
    #   1. The LLM could call this with only scope/query filters (no company IDs) — Ruby raised
    #      ArgumentError before even reaching the guard clause in the tool layer.
    #   2. Even after making it optional in the tool layer, passing nil here produced
    #      WHERE id IS NULL in SQL, returning 0 companies and silently returning [] regardless
    #      of what scope or query filters were provided.
    companies = Pundit.policy_scope(@user, Investor).portfolio_companies
    companies = companies.where(id: portfolio_company_ids) if portfolio_company_ids.present?
    return [] if companies.empty?
    # S-2 — the KPI screen needs enable_kpis
    return [] unless Pundit.policy(@user, Kpi).index?

    ransack_query = (query || {}).with_indifferent_access
    ransack_query[:s] ||= sort if sort.present?

    # Default kpi_report_as_of to 12 months ago if not provided, but allow user to override
    default_window = !(ransack_has_attr?(ransack_query, :kpi_report_as_of) || ActiveRecord::Type::Boolean.new.cast(ransack_query[:all_time_eq]))
    ransack_query[:kpi_report_as_of_gteq] ||= 12.months.ago.to_date if default_window

    # unless ransack_has_attr?(ransack_query, :period) ||
    #   # Add monthly to the scope
    #   scope += ",monthly"
    # end

    # If scope does not have actuals or budget then add actuals
    scope ||= ""
    # "ics" as well: an investment-case row is never tagged Actual, so asking for both always answered nothing
    scope += ",actuals" unless scope.match?(/actuals|budget|ics/)

    Rails.logger.debug { "[KpiQuery Debug] Incoming scope: #{scope.inspect}" }

    # Helper lambda to build and execute the query
    execute_query = lambda do |current_scope|
      # S-2 — the KPI scope (firm-level rows only, as the KPI screen lists), not every KPI of the company
      relation = Pundit.policy_scope(@user, Kpi).where(portfolio_company_id: companies.pluck(:id)).includes(:portfolio_company)

      if current_scope.present?
        # If scope is a comma-separated string, convert to hash for KpiQuery
        scope_params = if current_scope.is_a?(String)
                         current_scope.split(',').to_h { |s| [s.strip.to_sym, "true"] }
                       elsif current_scope.is_a?(Symbol)
                         { current_scope => "true" }
                       else
                         current_scope # Assume it's already a hash or compatible
                       end

        Rails.logger.debug { "[KpiQuery Debug] Applying scopes with params: #{scope_params.inspect}" }
        relation = KpiQuery.new.perform(collection: relation, params: scope_params)
      end
      relation.joins(:kpi_report).includes(:kpi_report).ransack(ransack_query).result
    end

    # 1. Determine initial scope to use
    scope_to_use = scope || "monthly,actuals"
    results = execute_query.call(scope_to_use)

    # 2. Smart Fallback Logic
    # If no results found, scope was NOT explicitly provided by user (it was defaulted),
    # then try falling back to a broader search (no scope).
    if results.empty? && scope.nil?
      Rails.logger.info "[PortfolioAssistant] No results found with default 'monthly,actuals' scope. Falling back to unfiltered search."
      results = execute_query.call(nil)
    end

    # 3. The 12-month window was ours, not the caller's: a company that stopped reporting over a year ago is not a company with
    # no KPIs. Search its whole history, newest first; every row carries its as_of date, so the client sees how old the figures
    # are. (Jarvis, 2026-12-18: "no KPI figures recorded for S Pvt Ltd" three times, whose last report was 31 Jul 2025.) A window
    # the caller set itself — kpi_report_as_of_* or all_time_eq — is never widened.
    if results.empty? && default_window
      Rails.logger.info "[PortfolioAssistant] Nothing in the default 12-month window. Searching all KPI history, newest first."
      ransack_query.delete(:kpi_report_as_of_gteq)
      ransack_query[:s] ||= "kpi_report_as_of desc"
      results = execute_query.call(scope_to_use)
      results = execute_query.call(nil) if results.empty? && scope.nil?
    end

    return FundAssistantDataManager.new(user: @user).send(:perform_aggregation, results, aggregate, field: query&.dig(:aggregate_field), group_by: query&.dig(:group_by)) if aggregate.present?

    results = bounded_limit(results, limit)

    Rails.logger.debug { "[KpiQuery Debug] SQL after ransack: #{results.to_sql}" }
    CutList.map(results.includes(:investor_kpi_mapping, :entity)) { |k| kpi_row(k) }
  end

  # One KPI with the unit it is reported in. `value` alone is not comparable between companies: Revenue can be in
  # lakhs for one and crores or millions of USD for another, so the row carries the mapping's standard name, data type
  # and denomination, the currency the figure is in, and the RAG status the firm's own rule gave it.
  #
  # The database holds the FULL amount, and a percentage as a fraction; the row carries both in the KPI's own unit (KpiUnit), so that
  # value + unit read together are right: 11,319,106 under millions goes out as 11.319106 "millions", and 0.42 as 42 "%".
  #
  # currency: a converted KPI (original_value present, see KpiFxConverter) is stored in the firm's currency, with the
  # company's own reporting currency in original_currency; an unconverted money KPI is in the company's kpi_currency
  # (from its json_fields), which is unknown when the company has not set one.
  def kpi_row(kpi)
    mapping = kpi.investor_kpi_mapping
    company = kpi.portfolio_company
    converted = kpi.original_value.present? && kpi.fx_rate_used.present?
    company_currency = company&.json_fields&.dig("kpi_currency").presence
    money = mapping&.data_type == "money"
    # A plain number goes out as stored with unit "number", so it has no unit to undo
    unit_mapping = mapping unless mapping&.data_type == "numeric"
    {
      id: kpi.id,
      portfolio_company: company&.investor_name,
      portfolio_company_id: kpi.portfolio_company_id,
      as_of: (I18n.l(kpi.kpi_report.as_of) if kpi.kpi_report&.as_of),
      as_of_date: kpi.kpi_report&.as_of&.to_date&.iso8601,
      name: kpi.name,
      standard_kpi_name: mapping&.standard_kpi_name,
      category: mapping&.category,
      period: kpi.kpi_report&.period,
      value: KpiUnit.reported(kpi.value, unit_mapping),
      display_value: kpi_display_value(kpi, unit_mapping),
      data_type: mapping&.data_type,
      denomination: (mapping.denomination if money),
      unit: kpi_unit(mapping),
      currency: (if money
                   converted ? kpi.entity&.currency : company_currency
                 end),
      original_value: (KpiUnit.reported(kpi.original_value, unit_mapping) if converted),
      original_currency: (company_currency if converted),
      status: kpi.status,
      entry_source: kpi.source,
      rag_status: kpi.rag_status,
      rag_comparator_tag: mapping&.rag_comparator_tag,
      rag_direction: mapping&.rag_direction,
      rag_red_threshold: kpi_threshold(mapping&.rag_red_threshold, mapping, unit_mapping),
      rag_green_threshold: kpi_threshold(mapping&.rag_green_threshold, mapping, unit_mapping),
      # Guard against a bare "%" cell when there's no prior period to compare against.
      # 0.0 is the column's default, and stays until the change is worked out, which it is not for a figure waiting for approval
      percentage_change: ("#{kpi.percentage_change}%" if kpi.approved? && !kpi.percentage_change.to_d.zero?),
      # How the firm works the KPI out, when it is computed rather than reported, and what was written beside this figure
      formula: mapping&.compute_formula.presence,
      notes: kpi.notes.presence,
      tag_list: kpi.kpi_report&.tag_list,
      unit_doubtful: kpi_unit_doubtful?(kpi.value, mapping),
      view_link: "/kpis/#{kpi.id}"
    }
  end
  private :kpi_row

  # Above this full amount a fund's portfolio company KPI is far likelier a unit slip than real: ₹10,000 crore, or 100 billion of any
  # currency. One limit for every denomination: firms reporting rupees in "millions" really do reach ₹16 billion. The value is never
  # changed; the row only says to check its unit, so a rare real giant costs one look, never a wrong figure.
  IMPLAUSIBLE_AMOUNT = 10**11
  # A percentage is stored as a fraction, so this is 1,000%: a margin of 22.95% typed as a bare 22.95 is shown as 2,295% on the KPI screens
  IMPLAUSIBLE_FRACTION = 10

  # The upload keeps a copy of the stored value in display_value ("11319106.0"), so that copy is put in the KPI's unit too ("11.32").
  # Anything a person typed there ("93 Cr", or a number that is not the stored value) is returned as it is.
  def kpi_display_value(kpi, mapping)
    display = kpi.display_value
    return display if KpiUnit.scale(mapping) == 1 || kpi.value.nil? || !display.to_s.match?(/\A-?\d+(\.\d+)?\z/)

    # The value column keeps 6 decimals and the copy may hold more, so the two are compared to 5
    (display.to_d - kpi.value).abs < 0.00001 ? KpiUnit.text(kpi.value, mapping) : display
  end
  private :kpi_display_value

  # A RAG threshold judged on the figure itself is stored like the figure (a full amount, a fraction). One judged against a comparator
  # (Budget, PriorPeriod) is a ratio, which has no unit (see RagStatusEvaluator).
  def kpi_threshold(threshold, mapping, unit_mapping)
    mapping&.rag_comparator_tag.present? ? threshold : KpiUnit.reported(threshold, unit_mapping)
  end
  private :kpi_threshold

  # A KPI whose stored value is impossible for a portfolio company: full rupees in a sheet for a KPI set to crores (the upload multiplied
  # them again), or 45 typed for 45%. The value is never corrected here (which was meant is a guess); every consumer says the unit looks
  # wrong instead of quoting it. Judged on the value as stored: multiplying by the denomination here as well flagged 99% of the KPIs set
  # to crores or millions (Dec 21, 2026: FreshCart's revenue of 11.3 million was read as 11 trillion and never said).
  def kpi_unit_doubtful?(value, mapping)
    return false unless value

    case mapping&.data_type
    when "money" then value.to_d.abs > IMPLAUSIBLE_AMOUNT
    when "percentage" then value.to_d.abs > IMPLAUSIBLE_FRACTION
    else false
    end
  end
  private :kpi_unit_doubtful?

  # "crores", "%", "number" or nil when the KPI has no mapping (its unit is then unknown, not assumed)
  def kpi_unit(mapping)
    return nil unless mapping

    case mapping.data_type
    when "money" then mapping.denomination.presence || "units"
    when "percentage" then "%"
    else "number"
    end
  end
  private :kpi_unit

  # Lists fund ratios.
  #
  # @param portfolio_company_id [Integer, nil] Filter by portfolio company ID.
  # @param query [Hash] Ransack query parameters.
  # @param sort [String, nil] Sort string.
  # @param limit [Integer, nil] Maximum number of records to return.
  # @param aggregate [String, nil] Type of aggregation to perform.
  # @param scope [String, nil] Optional scope name to filter fund ratios (e.g., "latest").
  # @return [Array<Hash>] List of fund ratios.
  def list_fund_ratios(portfolio_company_id: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    Rails.logger.debug { "[PortfolioAssistantDataManager] list_fund_ratios called with portfolio_company_id: #{portfolio_company_id.inspect}, scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}, aggregate: #{aggregate.inspect}" }
    ransack_query = query || {}
    ransack_query[:s] ||= sort if sort.present?
    ransack_query[:owner_id_eq] = portfolio_company_id if portfolio_company_id.present?
    ransack_query[:owner_type_eq] = 'Investor' if portfolio_company_id.present?

    relation = Pundit.policy_scope(@user, FundRatio).preload(:fund, :computation_context)
    results = relation.ransack(ransack_query).result

    return FundAssistantDataManager.new(user: @user).send(:perform_aggregation, results, aggregate, field: query&.dig(:aggregate_field), group_by: query&.dig(:group_by)) if aggregate.present?

    results = bounded_limit(results, limit)

    CutList.map(results) do |r|
      {
        id: r.id,
        fund_id: r.fund_id,
        fund_name: r.fund&.name,
        name: r.name,
        value: r.value,
        display_value: r.display_value,
        end_date: r.end_date,
        latest: r.latest,
        owner_type: r.owner_type,
        owner_id: r.owner_id,
        scenario: r.scenario,
        portfolio_scenario: r.computation_context&.name,
        view_link: "/fund_ratios/#{r.id}"
      }
    end
  end

  # Lists documents associated with the portfolio company. portfolio_company_id is
  # optional, same fallback as list_valuations -- lets plot_chart_from_query(resource:
  # "documents") work across the whole portfolio instead of raising ArgumentError.
  def list_documents(portfolio_company_id: nil, scope: nil, query: {}, sort: nil, limit: nil)
    Rails.logger.debug { "[PortfolioAssistantDataManager] list_documents called with portfolio_company_id: #{portfolio_company_id.inspect}, scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}" }
    owner_ids = resolve_owner_ids(portfolio_company_id)
    return [] if owner_ids.empty?

    ransack_query = query || {}
    ransack_query[:s] ||= sort if sort.present?

    # Documents are often associated through WithFolder or specific polymorphic associations
    # Assuming documents can be found via the company's entity or specific document relation.
    # kpi_report_ids stays a SQL subquery (not a loaded array of records) so this scales the
    # same way for one company as for the whole portfolio.
    kpi_report_ids = KpiReport.where(portfolio_company_id: owner_ids).select(:id)
    # .includes(:folder) avoids an N+1 -- the map below calls `d.folder&.full_path` per row.
    # Papers on our own purchases (IC notes) are the company's papers too, as in find_in_company_documents
    investment_ids = Pundit.policy_scope(@user, PortfolioInvestment).unscope(:order, :select).where(portfolio_company_id: owner_ids).select(:id)
    filed = Pundit.policy_scope(@user, Document)
    relation = filed.where(owner_type: 'Investor', owner_id: owner_ids).or(filed.where(owner_type: 'KpiReport', owner_id: kpi_report_ids))
                    .or(filed.where(owner_type: 'PortfolioInvestment', owner_id: investment_ids)).includes(:folder)
    # See list_portfolio_companies above for why this must be a declared allowlist, not a raw send.
    scope_error = unrecognized_scope_error(DocumentQuery, scope)
    return scope_error if scope_error

    scope_params = scope.present? ? { scope.to_sym => true } : {}
    relation = DocumentQuery.new.perform(collection: relation, params: scope_params)
    documents = relation.ransack(ransack_query).result
    documents = bounded_limit(documents, limit)

    # H1 — only the documents the user may open
    shown = visible_documents(documents).map do |d|
      {
        id: d.id,
        name: d.name,
        folder: d.folder&.full_path,
        tags: d.tag_list,
        owner_tag: d.owner_tag,
        created_at: (I18n.l(d.created_at) if d.created_at),
        belongs_to: d.owner_type,
        esign_status: d.esign_status&.titleize,
        esign_on_page: d.display_on_page&.titleize,
        esign_order_forced: d.force_esign_order,
        # S-1b — the signed link is built only for a document the user may open (visible_documents above)
        download_file_url: d.file&.url,
        view_link: "/documents/#{d.id}"
      }
    end
    CutList.of(shown, documents)
  end

  # Gets details and text for a specific document.
  def get_document(document_id: nil, name: nil)
    Rails.logger.debug { "[PortfolioAssistantDataManager] get_document called with document_id: #{document_id.inspect}, name: #{name.inspect}" }
    scope = Pundit.policy_scope(@user, Document)
    # Two documents of one name: the first was given as if it were the only one (Bharat's side letter when Vridhi's was meant)
    matches = document_id.present? ? [] : visible_documents_named(scope, name)
    return which_document(name, matches) if matches.many?

    # H1 — only a document the user may open; a hidden one reads as not found
    document = document_id.present? ? visible_document(scope, document_id:) : matches.first

    return "Document not found or access denied" unless document

    {
      id: document.id,
      name: document.name,
      folder: document.folder&.full_path,
      tags: document.tag_list,
      owner_tag: document.owner_tag,
      created_at: (I18n.l(document.created_at) if document.created_at),
      belongs_to: document.owner_type,
      owner_name: (document.owner.respond_to?(:name) ? document.owner.name : document.owner&.to_s),
      # S-1b — only reached past the visible_document guard, so a hidden document stays "not found"
      file_url: document.file&.url,
      view_link: "/documents/#{document.id}"
    }
  end

  # @return [Hash] the documents a name fits, each with the record it is on, for the user to choose from
  def which_document(name, documents)
    names = RecordNames.new(documents)
    { message: "#{matches_in_words(documents)} documents fit the name #{name.to_json}. Ask the user which one, then call again with its document_id.",
      matches: documents.map { |d| { document_id: d.id, name: d.name, **names.for(d), created_at: (I18n.l(d.created_at) if d.created_at), view_link: "/documents/#{d.id}" }.compact } }
  end
  private :which_document

  # Analyzes documents using RubyLLM and their file_urls.
  def analyze_documents(prompt:, document_ids: [], document_names: [])
    Rails.logger.debug { "[PortfolioAssistantDataManager] analyze_documents called with prompt: #{prompt.inspect}, document_ids: #{document_ids.inspect}, document_names: #{document_names.inspect}" }
    scope = Pundit.policy_scope(@user, Document)
    documents = []

    # H1 — only documents the user may open are sent for analysis
    documents += visible_documents(scope.where(id: document_ids)) if document_ids.present?

    if document_names.present?
      document_names.each do |name|
        doc = visible_document(scope, name:)
        documents << doc if doc
      end
    end

    documents.uniq!

    return "No documents found to analyze." if documents.empty?

    # Prepare file URLs for RubyLLM
    attachments = documents.group_by { |d| d.extension.to_sym }.transform_values { |docs| docs.map { |d| d.file.url } }

    chat = LlmService.ruby_llm_chat(entity: @user.entity)
    response = chat.ask prompt, with: attachments
    response.content
  end

  # Generates a cap table for a portfolio company.
  #
  # @param portfolio_company_id [Integer] The ID of the portfolio company.
  # @param funding_rounds [Array<String>, nil] Only these rounds; the latest cap table on the screen when left out.
  # @param group_by_field [String, Symbol] One of CapTableReading::GROUPS.
  # @return [Array<Hash>, Hash] The cap table data, or { error: }.
  def get_cap_table(portfolio_company_id:, funding_rounds: nil, group_by_field: :investor_name)
    Rails.logger.debug { "[PortfolioAssistantDataManager] get_cap_table called with portfolio_company_id: #{portfolio_company_id.inspect}, funding_rounds: #{funding_rounds.inspect}, group_by_field: #{group_by_field.inspect}" }
    # S-2 — the company's show? and the investments the cap table screen lists (enable_investments)
    company = AssistantRecordAccess.find(@user, Pundit.policy_scope(@user, Investor).portfolio_companies, portfolio_company_id)
    return "Portfolio Company not found or access denied" unless company && Pundit.policy(@user, Investment).index?

    CapTableReading.new(company:, funding_rounds:, group_by: group_by_field).call
  end

  # Gets investments in cap table across portfolio companies.
  #
  # @param portfolio_company_ids [Array<Integer>] List of portfolio company IDs.
  # @param query [Hash] Optional Ransack query hash.
  # @param sort [String] Optional sort string.
  # @param limit [Integer, nil] Maximum number of records to return.
  # @return [Array<Hash>] List of investments.
  def get_investments_in_cap_table(portfolio_company_ids:, query: {}, sort: nil, limit: nil)
    Rails.logger.debug { "[PortfolioAssistantDataManager] get_investments_in_cap_table called with portfolio_company_ids: #{portfolio_company_ids.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}" }
    companies = Pundit.policy_scope(@user, Investor).portfolio_companies.where(id: portfolio_company_ids)
    return [] if companies.empty?
    # S-2 — the Investments screen needs enable_investments, and its scope is the user's firm
    return [] unless Pundit.policy(@user, Investment).index?

    ransack_query = query || {}
    ransack_query[:s] ||= sort if sort.present?

    investments = Pundit.policy_scope(@user, Investment).where(portfolio_company_id: companies.pluck(:id)).ransack(ransack_query).result
    investments = bounded_limit(investments, limit)

    CutList.map(investments) do |i|
      {
        id: i.id,
        portfolio_company: i.portfolio_company&.investor_name,
        category: i.category,
        investor_name: i.investor_name,
        investment_type: i.investment_type,
        funding_round: i.funding_round,
        currency: i.currency,
        price: i.price.format,
        investment_date: (I18n.l(i.investment_date) if i.investment_date),
        amount: i.amount.format,
        quantity: i.quantity,
        view_link: "/investments/#{i.id}"
      }
    end
  end

  # Gets a high-level snapshot for a specific portfolio company.
  def get_portfolio_company_snapshot(portfolio_company_id:)
    # S-2 — scope + show? (enable_investors)
    company = AssistantRecordAccess.find(@user, Pundit.policy_scope(@user, Investor).portfolio_companies, portfolio_company_id)
    return "Portfolio Company not found or access denied" unless company

    latest_valuation = list_valuations(portfolio_company_id: portfolio_company_id, sort: 'valuation_date desc', limit: 1).first
    tvpi = list_fund_ratios(portfolio_company_id: portfolio_company_id, query: { name_eq: 'TVPI', latest_eq: true }, limit: 1).first
    rvpi = list_fund_ratios(portfolio_company_id: portfolio_company_id, query: { name_eq: 'RVPI', latest_eq: true }, limit: 1).first

    # portfolio_investments.fmv_cents / amount_cents are stored in the FUND's currency (not the
    # instrument's), so a company held by several funds has no single FMV or invested total:
    # adding Fund A's INR to Fund B's USD yields a meaningless number (and was once presented as
    # one fund's figure). Report one row per fund instead, each in that fund's own currency.
    # Scoping: only holdings the user's PortfolioInvestment policy scope allows, same as
    # list_portfolio_investments / list_fund_ratios, so a fund the user cannot see never shows
    # up by name, id or value. A subquery (not a join) keeps rows from being double counted when
    # a user has several access rights on the same fund.
    visible = company.portfolio_investments.where(id: Pundit.policy_scope(@user, PortfolioInvestment).select(:id))
    # One grouped query: funds supplies name + currency, so there is no per-fund lookup (no N+1).
    # holdings and invested count/sum BUY rows only (quantity > 0), so sells are left out. A stock
    # conversion creates a new buy row carrying the converted cost, so it is counted here exactly
    # as Investor#amount_invested counts it. FMV sums all rows, as it always did (sells carry no FMV).
    fmv_rows = visible.joins(:fund)
                      .group('funds.id', 'funds.name', 'funds.currency')
                      .order('funds.name')
                      .pluck('funds.id', 'funds.name', 'funds.currency',
                             Arel.sql('SUM(portfolio_investments.fmv_cents)'),
                             Arel.sql('SUM(CASE WHEN portfolio_investments.quantity > 0 THEN portfolio_investments.amount_cents ELSE 0 END)'),
                             Arel.sql('SUM(CASE WHEN portfolio_investments.quantity > 0 THEN 1 ELSE 0 END)'),
                             Arel.sql('SUM(CASE WHEN portfolio_investments.quantity > 0 AND portfolio_investments.conversion_date IS NOT NULL THEN portfolio_investments.amount_cents ELSE 0 END)'))
    fmv_by_fund = fmv_rows.map do |fund_id, fund_name, currency, fmv_cents, invested_cents, buys, converted_cents|
      # Money formats in the fund's currency, so each figure carries its own symbol.
      { fund: fund_name, fund_id: fund_id, currency: currency,
        fmv: Money.new(fmv_cents.to_i, currency).format,
        invested: Money.new(invested_cents.to_i, currency).format,
        # `invested` counts converted cost twice, as the company page does: this is the money really paid (CareFirst 18.86 crore, not 21.86)
        money_paid: Money.new(invested_cents.to_i - converted_cents.to_i, currency).format,
        holdings: buys.to_i }
    end

    {
      id: company.id,
      name: company.investor_name,
      fmv_by_fund: fmv_by_fund,
      fmv_note: 'FMV and invested are shown per fund, in that fund\'s own currency, as stored today (not as of a ratio date). ' \
                'Never add these figures across funds, and quote each against its fund. ' \
                'For what we put in, say money_paid: invested counts cost twice when one instrument was converted into another.',
      latest_valuation: latest_valuation&.slice(:valuation_date, :per_share_value, :currency),
      multiples: {
        tvpi: tvpi&.dig(:display_value) || tvpi&.dig(:value),
        rvpi: rvpi&.dig(:display_value) || rvpi&.dig(:value)
      },
      # "What is our IRR on it" usually follows a snapshot: each holding's multiple and IRR, one row per fund and instrument
      returns_by_holding: Array.wrap(list_portfolio_holdings(portfolio_company_id: portfolio_company_id)).map do |holding|
        # What was put in is money_paid here as in fmv_by_fund above, where `invested` also counts converted cost
        holding.slice(:fund, :instrument, :status, :currency, :fmv, :unrealized_gain, :sale_proceeds, :moic, :irr_percent, :irr_as_of)
               .merge(money_paid: holding[:invested])
      end,
      view_link: "/investors/#{company.id}"
    }
  end
end
