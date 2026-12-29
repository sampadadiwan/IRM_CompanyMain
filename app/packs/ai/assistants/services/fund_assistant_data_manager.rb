# FundAssistantDataManager
#
# Handles the business logic and data retrieval for the FundAssistant.
# This class contains the implementation of the actions exposed by the assistant's tools.
# It uses Pundit policies to ensure the user only accesses authorized data and
# Ransack for flexible querying.
#
class FundAssistantDataManager
  # The splits a total may bring along, by column, and the most parts one may have (split_of)
  SPLITS = { "fund_id" => :by_fund, "capital_call_id" => :by_call, "capital_distribution_id" => :by_distribution }.freeze
  MAX_SPLIT = 12

  attr_accessor :assistant

  # Query object for filtering CapitalRemittances.
  class CapitalRemittanceQuery
    include HasScope

    has_scope :late, type: :boolean
    has_scope :paid, type: :boolean
    has_scope :unpaid, type: :boolean
    has_scope :pending, type: :boolean
    has_scope :verified, type: :boolean
    has_scope :unverified, type: :boolean

    def perform(collection:, params:)
      apply_scopes(collection, params)
    end
  end

  # Query object for filtering Funds.
  class FundQuery
    include HasScope

    has_scope :feeder_funds, type: :boolean
    has_scope :master_funds, type: :boolean

    def perform(collection:, params:)
      apply_scopes(collection, params)
    end
  end

  # Query object for filtering FundRatios.
  class FundRatioQuery
    include HasScope

    has_scope :latest, type: :boolean
    has_scope :default, type: :boolean

    def perform(collection:, params:)
      apply_scopes(collection, params)
    end
  end

  # Query object for filtering CapitalCommitments.
  class CapitalCommitmentQuery
    include HasScope

    has_scope :lp_onboarding_complete, type: :boolean
    has_scope :lp_onboarding_incomplete, type: :boolean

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

  # Query object for filtering CapitalDistributionPayments.
  class CapitalDistributionPaymentQuery
    include HasScope

    has_scope :completed, type: :boolean
    has_scope :incomplete, type: :boolean
    has_scope :notification_sent, type: :boolean
    has_scope :notification_not_sent, type: :boolean

    def perform(collection:, params:)
      apply_scopes(collection, params)
    end
  end

  # Query object for filtering AccountEntries.
  class AccountEntryQuery
    include HasScope

    has_scope :cumulative, type: :boolean
    has_scope :not_cumulative, type: :boolean
    has_scope :generated, type: :boolean
    has_scope :fund_entries, type: :boolean
    has_scope :reporting, type: :boolean
    has_scope :accounting, type: :boolean
    has_scope :for_folios, type: :boolean
    has_scope :for_portfolio_investments, type: :boolean
    has_scope :for_portfolio_companies, type: :boolean

    def perform(collection:, params:)
      apply_scopes(collection, params)
    end
  end

  # Server-side ceiling applied whenever a caller (the LLM) doesn't supply an explicit
  # `limit`. Prompt instructions alone ("ALWAYS pass limit") are not a reliable guardrail --
  # this backstops it in code so an unfiltered/unlimited-looking request can't pull an
  # unbounded result set into the LLM's context (or blow the AI_TIMEOUT on a large fund).
  # Mirrors PortfolioAssistantDataManager::DEFAULT_QUERY_LIMIT.
  DEFAULT_QUERY_LIMIT = 500

  # Models whose money (`_cents`) fields are denominated in one unambiguous currency, and
  # where to find it, for perform_aggregation's 'sum'/'group_by' branches. Without this, a
  # plain `results.sum('amount_cents')` adds cents across whatever currencies happen to be
  # in the relation -- e.g. USD cents plus EUR cents into one meaningless number -- the same
  # bug class fixed for the FMV snapshot in PortfolioAssistantDataManager
  # #get_portfolio_company_snapshot, but here it's the backend for every "total"/"sum"
  # question these assistants answer.
  #
  # Fund and Investment carry their own `currency` column. CapitalCall/CapitalDistribution/
  # AccountEntry have no currency of their own -- they're always in their fund's currency,
  # so grouping by the joined `funds.currency` is safe. PortfolioInvestment's amount/fmv/gain/
  # cost columns are ALSO stored in the FUND's currency (the instrument's own currency is kept
  # only in the instrument_currency_* columns), so it groups by `funds.currency` too; grouping
  # by the instrument's currency would add one fund's USD cents to another's INR under one label.
  #
  # CapitalCommitment, CapitalRemittance, CapitalRemittancePayment, CapitalDistributionPayment and FundUnit also keep
  # a few columns in another currency; see currency_source: `folio_*` / `*_folio_*` columns are in the folio's currency,
  # `tracking_*` in the fund's tracking currency, every other money column in the fund's. (net_of_account_entries is
  # declared as folio money on the distribution payment but computed in fund currency, so it groups by fund.)
  CURRENCY_GROUPING = {
    'Fund' => { column: 'currency' },
    'Investment' => { column: 'currency' },
    'DealInvestor' => { join: :deal, column: 'deals.currency' },
    'CapitalCall' => { join: :fund, column: 'funds.currency' },
    'CapitalDistribution' => { join: :fund, column: 'funds.currency' },
    'AccountEntry' => { join: :fund, column: 'funds.currency' },
    # Fund currency, not instrument currency (see comment above); instrument_currency_* columns
    # are the exception and are not covered by this grouping.
    'PortfolioInvestment' => { join: :fund, column: 'funds.currency' },
    'CapitalCommitment' => { join: :fund, column: 'funds.currency', folio_join: :fund },
    'CapitalRemittance' => { join: :fund, column: 'funds.currency', folio_join: %i[fund capital_commitment] },
    'CapitalRemittancePayment' => { join: :fund, column: 'funds.currency', folio_join: %i[fund capital_commitment] },
    'CapitalDistributionPayment' => { join: :fund, column: 'funds.currency', folio_join: %i[fund capital_commitment] },
    'FundUnit' => { join: :fund, column: 'funds.currency' }
  }.freeze

  # A folio with no currency of its own is in the fund's (same fallback as the models' monetize).
  FOLIO_CURRENCY_SQL = "COALESCE(NULLIF(capital_commitments.folio_currency, ''), funds.currency)".freeze
  TRACKING_CURRENCY_SQL = "COALESCE(NULLIF(funds.tracking_currency, ''), funds.currency)".freeze

  # Money measures that are a difference of two columns rather than a column of their own, summable like any money
  # field (in cents, split by currency, exactly like committed_amount and call_amount). `uncalled` is the commitment
  # not yet drawn: committed - called. The SQL twin of the `uncalled` ransacker on Fund and CapitalCommitment.
  # Keyed by model name, then the field a client names; the value is the SQL, so it never comes from the client.
  DERIVED_MONEY_FIELDS = {
    'Fund' => { 'uncalled' => 'funds.committed_amount_cents - funds.call_amount_cents' },
    'CapitalCommitment' => { 'uncalled' => 'capital_commitments.committed_amount_cents - capital_commitments.call_amount_cents' },
    'CapitalRemittance' => { 'outstanding' => CapitalRemittance::OUTSTANDING_CENTS_SQL,
                             'unverified_collected' => CapitalRemittance::UNVERIFIED_COLLECTED_CENTS_SQL }
  }.freeze

  # Initializes the data manager.
  #
  # @param user [User] The user context for data retrieval.
  def initialize(user:)
    @user = user
  end

  def data_manager
    self
  end

  # Applies the caller's limit if given, otherwise falls back to DEFAULT_QUERY_LIMIT.
  # The rows a lookup may return: the caller's limit, at least 1 and never more than DEFAULT_QUERY_LIMIT. The schema said
  # "max 500" but nothing held it, so limit: 100000 loaded a whole large table (review finding 8)
  def self.row_cap(limit)
    limit.blank? ? DEFAULT_QUERY_LIMIT : limit.to_i.clamp(1, DEFAULT_QUERY_LIMIT)
  end

  def bounded_limit(relation, limit)
    relation.limit(FundAssistantDataManager.row_cap(limit))
  end
  private :bounded_limit

  # Returns an error hash when `scope` was supplied but isn't declared on `query_class` (a
  # HasScope-including *Query class). Before this, an unrecognized/hallucinated scope name
  # was silently dropped -- the LLM's tool call looked successful but quietly returned an
  # *unfiltered* result, with no signal that the requested scope didn't exist. Returns nil
  # when scope is blank or recognized, so callers can `return error if error`.
  def unrecognized_scope_error(query_class, scope)
    return nil if scope.blank? || query_class.scopes_configuration.key?(scope.to_sym)

    { error: "Unknown scope '#{scope}'. Valid scopes: #{query_class.scopes_configuration.keys.join(', ')}" }
  end
  private :unrecognized_scope_error

  # Lists funds based on filters.
  #
  # @param scope [String, nil] Predefined scope name (e.g., 'master_funds').
  # @param query [Hash] Ransack query parameters.
  # @param sort [String, nil] Sort string (e.g., 'name asc').
  # @param limit [Integer, nil] Maximum number of records to return.
  # @param aggregate [String, nil] Optional aggregation: 'count'.
  # @return [Array<Hash>, Hash] List of fund data or aggregate result.
  def list_funds(scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    Rails.logger.debug { "[FundAssistantDataManager] list_funds called with scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}, aggregate: #{aggregate.inspect}" }
    ransack_query = (query || {}).with_indifferent_access
    ransack_query[:s] ||= sort if sort.present?

    relation = Pundit.policy_scope(@user, Fund)

    # Use HasScope to apply filters safely
    scope_error = unrecognized_scope_error(FundQuery, scope)
    return scope_error if scope_error

    scope_params = scope.present? ? { scope.to_sym => true } : {}
    relation = FundQuery.new.perform(collection: relation, params: scope_params)

    results = relation.ransack(ransack_query).result

    return perform_aggregation(results, aggregate, field: query&.dig(:aggregate_field), group_by: query&.dig(:group_by)) if aggregate.present?

    results = bounded_limit(results, limit)

    undrawn = undrawn_of(results)
    CutList.map(results) do |f|
      {
        id: f.id,
        name: f.name,
        currency: f.currency,
        unit_types: f.unit_types,
        first_close_date: f.first_close_date,
        last_close_date: f.last_close_date,
        tracking_currency: f.tracking_currency,
        collected_amount: f.collected_amount.format,
        committed_amount: f.committed_amount.format,
        distribution_amount: f.distribution_amount.format,
        call_amount: f.call_amount.format,
        # committed less called, so a total of dry powder is never the model's own subtraction
        uncalled: (f.committed_amount - f.call_amount).format,
        **undrawn.fetch(f.id),
        view_link: "/funds/#{f.id}"
      }
    end
  end

  # `uncalled` takes off calls nobody has approved, as the screens do. A call not approved is nobody's debt yet: this is the money that can still be
  # called today, for each fund and for the funds listed together, one total for each currency
  # @return [Hash] fund id => { undrawn_on_approved_calls:, undrawn_of_funds_listed: }
  def undrawn_of(listed)
    # An open-ended fund takes its money as subscriptions: committed less called says nothing there
    closed = listed.reject { |fund| fund.respond_to?(:evergreen?) && fund.evergreen? }
    called = CapitalCall.where(fund_id: closed.map(&:id), approved: true).unscope(:order).group(:fund_id).sum(:call_amount_cents)
    left = closed.to_h { |fund| [fund.id, Money.new([fund.committed_amount_cents - called.fetch(fund.id, 0), 0].max, fund.currency)] }
    together = left.values.group_by(&:currency).values.map { |same| same.sum.format }.join(" + ").presence
    listed.to_h { |fund| [fund.id, { undrawn_on_approved_calls: left[fund.id]&.format, undrawn_of_funds_listed: (together if left.size > 1) }] }
  end
  private :undrawn_of

  # Retrieves detailed information for a specific fund.
  #
  # @param fund_id [Integer] ID of the fund.
  # @return [Hash, String] Fund details or error message if not found/denied.
  def get_fund_details(fund_id:)
    Rails.logger.debug { "[FundAssistantDataManager] get_fund_details called with fund_id: #{fund_id.inspect}" }
    # S-2 — scope + show? (enable_funds; an RM is refused)
    fund = AssistantRecordAccess.find(@user, Fund, fund_id)
    return "Fund not found or access denied" unless fund

    details = {
      id: fund.id,
      name: fund.name,
      entity: fund.entity&.name,
      currency: fund.currency,
      unit_types: fund.unit_types,
      tags: fund.tag_list.to_s,
      details: fund.details,
      first_close_date: fund.first_close_date,
      last_close_date: fund.last_close_date,
      # The fund's own headline amounts, as list_funds gives them, so "how much have we called from Fund I?" needs one lookup
      committed_amount: fund.committed_amount.format,
      call_amount: fund.call_amount.format,
      uncalled: (fund.committed_amount - fund.call_amount).format,
      collected_amount: fund.collected_amount.format,
      distribution_amount: fund.distribution_amount.format,
      signatory_emails: fund.esign_emails,
      # The Fund ratios switch under What LPs see: "can our investors see Fund I's returns when they log in?"
      investors_see_ratios: fund.features.show_fund_ratios?,
      view_link: "/funds/#{fund.id}"
    }

    details[:master_fund] = fund.master_fund&.name if fund.master_fund_id.present?

    if fund.has_tracking_currency?
      details[:tracking_currency] = {
        currency: fund.tracking_currency,
        committed: fund.tracking_committed_amount.format,
        call_amount: fund.tracking_call_amount.format,
        collected: fund.tracking_collected_amount.format,
        distributed: fund.tracking_distribution_amount.format
      }
    end

    details
  end

  # Lists capital calls for a fund.
  #
  # @param fund_ids [Array<Integer>, Integer, nil] Filter by fund IDs.
  # @param scope [String, nil] Predefined scope name.
  # @param query [Hash] Ransack query parameters.
  # @param sort [String, nil] Sort string.
  # @param limit [Integer, nil] Maximum number of records to return.
  # @param aggregate [String, nil] Optional aggregation: 'count'.
  # @return [Array<Hash>, Hash] List of capital calls or aggregate result.
  # Fund deadlines (FundDeadlines): capital calls, distributions, side letter obligations,
  # compliance duties and register items. Every condition is a virtual field of the
  # `fund_deadline` ontology, read here rather than by Ransack (the rows are not one table).
  # Default range: everything overdue, however old, then 30 days back to 90 days ahead; at most two years for a range that is given.
  def list_fund_deadlines(fund_ids: nil, query: {}, sort: nil, limit: nil)
    conditions = (query || {}).to_h.stringify_keys
    today = Time.zone.today
    from = to = nil
    conditions.each do |key, value|
      next unless key.start_with?("date_")

      date = parse_iso_date(value)
      return { error: "`#{key}` needs a date like \"#{today.iso8601}\"." } unless date

      case key
      when "date_eq" then from = to = date
      when "date_gt" then from = date + 1
      when "date_gteq" then from = date
      when "date_lt" then to = date - 1
      when "date_lteq" then to = date
      end
    end
    # "Due by X" (only an end) starts from 30 days ago, like the default, unless X itself is in the past
    from ||= to && to < today ? to - 90 : today - 30
    to ||= from + (conditions.keys.any? { |k| k.start_with?("date_") } ? 90 : 120)
    return { error: "The date range is empty (the start is after the end)." } if to < from

    to = [to, from + 730].min

    kinds = FundDeadlines::ICONS.keys.map(&:to_s)
    kinds &= Array(conditions["kind_eq"]).map(&:to_s) if conditions.key?("kind_eq")
    kinds &= Array(conditions["kind_in"]).map(&:to_s) if conditions.key?("kind_in")
    kinds -= Array(conditions["kind_not_eq"]).map(&:to_s) if conditions.key?("kind_not_eq")
    kinds -= Array(conditions["kind_not_in"]).map(&:to_s) if conditions.key?("kind_not_in")
    sources = FundDeadlines::KINDS_BY_SOURCE.select { |_, ks| ks.map(&:to_s).intersect?(kinds) }.keys

    # No dates asked for: what was missed before the window too
    undated = UndatedDeadlines.new(@user, fund_ids: fund_ids.presence, sources:) if conditions.keys.none? { |k| k.start_with?("date_") }
    rows = (undated || FundDeadlines.new(@user, fund_ids: fund_ids.presence, sources:)).between(from, to)
    full = undated ? undated.full : UndatedDeadlines.full_kinds(rows)
    rows = rows.select { |d| kinds.include?(d.kind.to_s) }
    states = %w[open overdue]
    states &= Array(conditions["state_eq"]).map(&:to_s) if conditions.key?("state_eq")
    states &= Array(conditions["state_in"]).map(&:to_s) if conditions.key?("state_in")
    states -= Array(conditions["state_not_eq"]).map(&:to_s) if conditions.key?("state_not_eq")
    states -= Array(conditions["state_not_in"]).map(&:to_s) if conditions.key?("state_not_in")
    rows = rows.select { |d| states.include?(d.state.to_s) }
    rows = rows.reverse if sort.to_s == "date desc"
    all = rows
    rows = rows.first(FundAssistantDataManager.row_cap(limit))

    owners = User.where(id: rows.filter_map(&:owner_id).uniq).index_by(&:id)
    links = DeadlineLinks.new
    listed = rows.map do |d|
      {
        kind: d.kind.to_s, title: d.title, date: d.date, state: d.state.to_s,
        fund: d.fund&.name, investor: d.detail, owner: owners[d.owner_id]&.full_name,
        missed_occurrences: undated&.missed(d), view_link: links.fund_deadline_path(d)
      }
    end
    listed.first&.merge!(deadline_counts(all, listed, full)) if all.size > listed.size || full.any?
    all.size > listed.size ? CutList.new(listed, total_count: all.size) : listed
  end

  # When the list is cut, or a kind was only read in part: how much of what there is, so that one page of old overdue rows does not read as all.
  # A call or distribution whose date has passed is neither: whether it was paid is not said here
  # @return [Hash] for the first row
  def deadline_counts(rows, listed, full)
    late, others = rows.partition(&:overdue?)
    coming, passed = others.partition { |deadline| deadline.date >= Time.zone.today }
    note = "In all #{late.size} overdue and #{coming.size} coming#{", and #{passed.size} call or distribution dates already passed" if passed.any?}; #{listed.size} listed here."
    note += " There may be more: only the first #{FundDeadlines::LIMIT} were read of #{full.map { |kind| kind.to_s.tr('_', ' ') }.to_sentence}." if full.any?
    { overdue_in_all: late.size, coming_in_all: coming.size, note: }
  end
  private :deadline_counts

  def parse_iso_date(value)
    Date.iso8601(value.to_s)
  rescue Date::Error
    nil
  end
  private :parse_iso_date

  # Events on fund calendars (owner_type Fund) the user can see. Fund deadlines are not events -
  # they come from list_capital_calls / list_capital_distributions.
  # @param events [ActiveRecord::Relation, nil] other events in the user's scope: those of one record (ListFundEventsTool)
  def list_fund_events(fund_ids: nil, query: {}, sort: nil, limit: nil, aggregate: nil, events: nil)
    ransack_query = (query || {}).with_indifferent_access
    ransack_query[:s] ||= sort if sort.present?

    relation = events || Pundit.policy_scope(@user, Event).where(owner_type: "Fund")
    relation = relation.where(owner_id: Array(fund_ids)) if fund_ids.present?
    results = relation.ransack(ransack_query).result

    return perform_aggregation(results, aggregate, field: query&.dig(:aggregate_field), group_by: query&.dig(:group_by)) if aggregate.present?

    results = bounded_limit(results.includes(:user, :attendees).order(:start_time), limit)
    names = RecordNames.new(results.to_a)
    CutList.map(results) do |e|
      {
        id: e.id,
        title: e.title,
        **names.for(e).slice(:fund, :about, :deal, :investor),
        start_time: e.start_time,
        end_time: e.end_time,
        all_day: e.all_day,
        description: e.description,
        organiser: e.user&.full_name,
        attendees: e.attendees.map(&:full_name),
        view_link: "/events/#{e.id}"
      }
    end
  end

  def list_capital_calls(fund_ids: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    Rails.logger.debug { "[FundAssistantDataManager] list_capital_calls called with fund_ids: #{fund_ids.inspect}, scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}, aggregate: #{aggregate.inspect}" }
    ransack_query = (query || {}).with_indifferent_access
    ransack_query[:s] ||= sort if sort.present?
    ransack_query[:fund_id_in] = Array(fund_ids) if fund_ids.present?

    relation = Pundit.policy_scope(@user, CapitalCall)

    # `scope` is intentionally not applied via `relation.send(scope)` here: CapitalCall
    # defines no named scopes, and AR relations always respond_to? real methods like
    # destroy_all/delete_all/update_all, so that pattern would let an LLM-supplied scope
    # string execute one of those against every capital call this user can see. No tool
    # currently forwards a `scope` param to this method; if one is added later, wire it
    # through a HasScope-based allowlist (see InvestorQuery/ValuationQuery in
    # PortfolioAssistantDataManager for the pattern) instead of resurrecting `send`. Any
    # scope value is unrecognized here (there are none to recognize), so tell the LLM
    # rather than silently ignoring it -- see unrecognized_scope_error's comment.
    return { error: "list_capital_calls does not support a `scope` filter (CapitalCall has no named scopes). Use `query` (Ransack) instead." } if scope.present?

    results = relation.ransack(ransack_query).result

    return perform_aggregation(results, aggregate, field: query&.dig(:aggregate_field), group_by: query&.dig(:group_by)) if aggregate.present?

    results = bounded_limit(results, limit)
    owed = CapitalRemittance.outstanding_cents_by_call(Pundit.policy_scope(@user, CapitalRemittance).where(capital_call_id: results.map(&:id)))
    today = Time.zone.today

    CutList.map(results) do |c|
      outstanding = Money.new(owed.fetch(c.id, 0), c.fund.currency)
      {
        id: c.id,
        name: c.name,
        due_date: c.due_date,
        call_basis: c.call_basis,
        call_date: c.call_date,
        call_amount: c.call_amount.format,
        collected_amount: c.collected_amount.format,
        # "How much of Call 5 is in?" is asked as a share: verified money over the call, as the two amounts beside it
        collected_percent: ((c.collected_amount_cents.to_d / c.call_amount_cents * 100).round(1).to_f unless c.call_amount_cents.to_d.zero?),
        due_amount: c.due_amount.format,
        # Owed by investors, counting money received but not verified as received; overdue is the same once the call is
        # approved and past its due date, else zero. Adding due_amount over calls gave "18.4 crore outstanding" with a call
        # not yet approved or due in it
        outstanding: outstanding.format,
        overdue: (c.approved && c.due_date && c.due_date < today ? outstanding : Money.new(0, c.fund.currency)).format,
        percentage_called: c.percentage_called,
        close_percentages: c.close_percentages,
        approved: c.approved,
        view_link: "/capital_calls/#{c.id}"
      }
    end
  end

  # Lists capital commitments filtered by fund, folio, or other criteria.
  #
  # @param fund_ids [Array<Integer>, Integer, nil] Filter by fund IDs.
  # @param folio_ids [Array<String>, String, nil] Filter by folio IDs.
  # @param scope [String, nil] Predefined scope name.
  # @param query [Hash] Ransack query parameters.
  # @param sort [String, nil] Sort string.
  # @param limit [Integer, nil] Maximum number of records to return.
  # @param aggregate [String, nil] Optional aggregation: 'count'.
  # @return [Array<Hash>, Hash] List of capital commitments or aggregate result.
  def list_capital_commitments(fund_ids: nil, folio_ids: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    Rails.logger.debug { "[FundAssistantDataManager] list_capital_commitments called with fund_ids: #{fund_ids.inspect}, folio_ids: #{folio_ids.inspect}, scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}, aggregate: #{aggregate.inspect}" }
    ransack_query = (query || {}).with_indifferent_access
    ransack_query[:s] ||= sort if sort.present?
    ransack_query[:fund_id_in] = Array(fund_ids) if fund_ids.present?
    ransack_query[:folio_id_in] = Array(folio_ids) if folio_ids.present?

    relation = Pundit.policy_scope(@user, CapitalCommitment).includes(:fund)

    # Use HasScope to apply filters safely
    scope_error = unrecognized_scope_error(CapitalCommitmentQuery, scope)
    return scope_error if scope_error

    scope_params = scope.present? ? { scope.to_sym => true } : {}
    relation = CapitalCommitmentQuery.new.perform(collection: relation, params: scope_params)

    # Join with investor if sorting or grouping by investor attributes
    relation = relation.joins(:investor) if query&.dig(:group_by)&.include?("investor_") || query&.dig(:aggregate_field)&.include?("investor_") || sort&.include?("investor_")

    results = relation.ransack(ransack_query).result

    return largest_first(perform_aggregation(results, aggregate, field: query&.dig(:aggregate_field), group_by: query&.dig(:group_by))) if aggregate.present?

    results = bounded_limit(results, limit)
    # A share tells the size of the whole fund: for its own staff only
    staff = !LoanPolicy.outsider?(@user)

    CutList.map(results) do |c|
      {
        id: c.id,
        folio_id: c.folio_id,
        investor: c.investor_name,
        fund: c.fund.name,
        folio_currency: c.folio_currency,
        **(staff ? { percentage: c.percentage&.round(2) } : {}),
        unit_type: c.unit_type,
        fund_close: c.fund_close,
        committed_amount: c.committed_amount.format,
        # What the investor itself promised, when that is in another currency than the fund's
        **(c.folio_currency.present? && c.folio_currency != c.fund.currency ? { committed_in_folio_currency: c.folio_committed_amount.format } : {}),
        call_amount: c.call_amount.format,
        uncalled: (c.committed_amount - c.call_amount).format,
        collected_amount: c.collected_amount.format,
        distribution_amount: c.distribution_amount.format,
        commitment_date: c.commitment_date,
        onboarding_completed: c.onboarding_completed,
        view_link: "/capital_commitments/#{c.id}"
      }
    end
  end

  # Lists capital remittances filtered by fund, folio, or other criteria.
  #
  # @param fund_ids [Array<Integer>, Integer, nil] Filter by fund IDs.
  # @param folio_ids [Array<String>, String, nil] Filter by folio IDs.
  # @param scope [String, nil] Predefined scope name.
  # @param query [Hash] Ransack query parameters.
  # @param sort [String, nil] Sort string.
  # @param limit [Integer, nil] Maximum number of records to return.
  # @param aggregate [String, nil] Optional aggregation: 'count'.
  # @return [Array<Hash>, Hash] List of capital remittances or aggregate result.
  def list_capital_remittances(fund_ids: nil, folio_ids: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    Rails.logger.debug { "[FundAssistantDataManager] list_capital_remittances called with fund_ids: #{fund_ids.inspect}, folio_ids: #{folio_ids.inspect}, scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}, aggregate: #{aggregate.inspect}" }
    ransack_query = (query || {}).with_indifferent_access
    ransack_query[:s] ||= sort if sort.present?
    ransack_query[:fund_id_in] = Array(fund_ids) if fund_ids.present?
    ransack_query[:folio_id_in] = Array(folio_ids) if folio_ids.present?

    relation = Pundit.policy_scope(@user, CapitalRemittance).includes(:fund, :capital_call, :capital_commitment)

    # Use HasScope to apply filters safely
    scope_error = unrecognized_scope_error(CapitalRemittanceQuery, scope)
    return scope_error if scope_error

    scope_params = scope.present? ? { scope.to_sym => true } : {}
    relation = CapitalRemittanceQuery.new.perform(collection: relation, params: scope_params)

    results = relation.ransack(ransack_query).result

    return perform_aggregation(results, aggregate, field: query&.dig(:aggregate_field), group_by: query&.dig(:group_by)) if aggregate.present?

    results = bounded_limit(results, limit)

    CutList.map(results) do |r|
      {
        id: r.id,
        investor: r.investor_name,
        folio_id: r.folio_id,
        capital_call: r.capital_call&.name,
        # Filterable already, but a row that leaves them out cannot say whether THIS notice went out or
        # link the remittance back to its call and folio
        capital_call_id: r.capital_call_id,
        capital_commitment_id: r.capital_commitment_id,
        remittance_date: r.remittance_date,
        payment_date: r.payment_date,
        percentage: r.percentage,
        notification_sent: r.notification_sent,
        call_amount: r.call_amount.format,
        collected_amount: r.collected_amount.format,
        due_amount: r.due_amount.format,
        # Still owed (never negative), and money that arrived but the fund has not verified: status reads Pending for both
        outstanding: Money.new([r.due_amount.cents, 0].max, r.due_amount.currency).format,
        unverified_collected: r.under_verification_amount.format,
        status: r.status,
        verified: r.verified,
        fees: {
          capital: r.capital_fee.format,
          other: r.other_fee.format,
          investment: r.investment_amount.format
        },
        view_link: "/capital_remittances/#{r.id}"
      }
    end
  end

  # Lists capital distributions for a fund.
  #
  # @param fund_ids [Array<Integer>, Integer, nil] Filter by fund IDs.
  # @param scope [String, nil] Predefined scope name.
  # @param query [Hash] Ransack query parameters.
  # @param sort [String, nil] Sort string.
  # @param limit [Integer, nil] Maximum number of records to return.
  # @param aggregate [String, nil] Optional aggregation: 'count'.
  # @return [Array<Hash>, Hash] List of capital distributions or aggregate result.
  def list_capital_distributions(fund_ids: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    Rails.logger.debug { "[FundAssistantDataManager] list_capital_distributions called with fund_ids: #{fund_ids.inspect}, scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}, aggregate: #{aggregate.inspect}" }
    ransack_query = (query || {}).with_indifferent_access
    ransack_query[:s] ||= sort if sort.present?
    ransack_query[:fund_id_in] = Array(fund_ids) if fund_ids.present?

    relation = Pundit.policy_scope(@user, CapitalDistribution).includes(:fund)

    # See list_capital_calls above: CapitalDistribution has no named scopes, and a raw
    # `relation.send(scope)` would let an LLM-supplied scope string reach destroy_all/
    # delete_all/update_all instead. Not currently wired to any tool.
    return { error: "list_capital_distributions does not support a `scope` filter (CapitalDistribution has no named scopes). Use `query` (Ransack) instead." } if scope.present?

    results = relation.ransack(ransack_query).result

    return perform_aggregation(results, aggregate, field: query&.dig(:aggregate_field), group_by: query&.dig(:group_by)) if aggregate.present?

    results = bounded_limit(results, limit)

    CutList.map(results) do |d|
      {
        id: d.id,
        title: d.title,
        distribution_date: d.distribution_date,
        gross_amount: d.gross_amount.format,
        net_amount: d.distribution_amount.format,
        income: d.income.format,
        reinvestment: d.reinvestment.format,
        notes: d.notes,
        approved: d.approved,
        completed: d.completed,
        view_link: "/capital_distributions/#{d.id}"
      }
    end
  end

  # Lists payments for capital remittances.
  #
  # @param fund_ids [Array<Integer>, Integer, nil] Filter by fund IDs.
  # @param folio_ids [Array<String>, String, nil] Filter by folio IDs.
  # @param scope [String, nil] Predefined scope name.
  # @param query [Hash] Ransack query parameters.
  # @param sort [String, nil] Sort string.
  # @param limit [Integer, nil] Maximum number of records to return.
  # @param aggregate [String, nil] Optional aggregation: 'count'.
  # @return [Array<Hash>, Hash] List of remittance payments or aggregate result.
  def list_capital_remittance_payments(fund_ids: nil, folio_ids: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    Rails.logger.debug { "[FundAssistantDataManager] list_capital_remittance_payments called with fund_ids: #{fund_ids.inspect}, folio_ids: #{folio_ids.inspect}, scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}, aggregate: #{aggregate.inspect}" }
    ransack_query = (query || {}).with_indifferent_access
    ransack_query[:s] ||= sort if sort.present?
    ransack_query[:fund_id_in] = Array(fund_ids) if fund_ids.present?
    ransack_query[:capital_commitment_folio_id_in] = Array(folio_ids) if folio_ids.present?

    relation = Pundit.policy_scope(@user, CapitalRemittancePayment).includes(:fund, :capital_commitment)

    # See list_capital_calls above: CapitalRemittancePayment has no named scopes, and a raw
    # `relation.send(scope)` would let an LLM-supplied scope string reach destroy_all/
    # delete_all/update_all instead. Not currently wired to any tool.
    return { error: "list_capital_remittance_payments does not support a `scope` filter (CapitalRemittancePayment has no named scopes). Use `query` (Ransack) instead." } if scope.present?

    results = relation.ransack(ransack_query).result

    return perform_aggregation(results, aggregate, field: query&.dig(:aggregate_field), group_by: query&.dig(:group_by)) if aggregate.present?

    results = bounded_limit(results, limit)

    CutList.map(results) do |p|
      {
        id: p.id,
        fund_name: p.fund.name,
        investor: p.capital_commitment.investor_name,
        folio_id: p.capital_commitment.folio_id,
        amount: p.amount.format,
        payment_date: p.payment_date,
        reference_no: p.reference_no,
        view_link: "/capital_remittance_payments/#{p.id}"
      }
    end
  end

  # Lists payments for capital distributions.
  #
  # @param fund_ids [Array<Integer>, Integer, nil] Filter by fund IDs.
  # @param folio_ids [Array<String>, String, nil] Filter by folio IDs.
  # @param scope [String, nil] Predefined scope name.
  # @param query [Hash] Ransack query parameters.
  # @param sort [String, nil] Sort string.
  # @param limit [Integer, nil] Maximum number of records to return.
  # @param aggregate [String, nil] Optional aggregation: 'count'.
  # @return [Array<Hash>, Hash] List of distribution payments or aggregate result.
  def list_capital_distribution_payments(fund_ids: nil, folio_ids: nil, capital_distribution_ids: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    Rails.logger.debug { "[FundAssistantDataManager] list_capital_distribution_payments called with fund_ids: #{fund_ids.inspect}, folio_ids: #{folio_ids.inspect}, capital_distribution_ids: #{capital_distribution_ids.inspect}, scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}, aggregate: #{aggregate.inspect}" }
    ransack_query = (query || {}).with_indifferent_access
    ransack_query[:s] ||= sort if sort.present?
    ransack_query[:fund_id_in] = Array(fund_ids) if fund_ids.present?
    ransack_query[:capital_commitment_folio_id_in] = Array(folio_ids) if folio_ids.present?

    relation = Pundit.policy_scope(@user, CapitalDistributionPayment).includes(:fund, :capital_commitment)
    # B10-5 — capital_distribution_id is not a ransackable attribute (a condition on it is dropped), so it is a parameter
    relation = relation.where(capital_distribution_id: Array(capital_distribution_ids)) if capital_distribution_ids.present?

    # Use HasScope to apply filters safely
    scope_error = unrecognized_scope_error(CapitalDistributionPaymentQuery, scope)
    return scope_error if scope_error

    scope_params = scope.present? ? { scope.to_sym => true } : {}
    relation = CapitalDistributionPaymentQuery.new.perform(collection: relation, params: scope_params)

    results = relation.ransack(ransack_query).result

    return perform_aggregation(results, aggregate, field: query&.dig(:aggregate_field), group_by: query&.dig(:group_by)) if aggregate.present?

    results = bounded_limit(results, limit)

    CutList.map(results) do |p|
      {
        id: p.id,
        fund_name: p.fund.name,
        investor: p.investor_name,
        folio_id: p.capital_commitment.folio_id,
        capital_distribution_id: p.capital_distribution_id,
        # What decides whether the notice goes out, and the parts the payable is made of
        completed: p.completed,
        notification_sent: p.notification_sent,
        percentage: p.percentage,
        income: p.income.format,
        reinvestment: p.reinvestment.format,
        cost_of_investment: p.cost_of_investment.format,
        net_payable: p.net_payable.format,
        gross_payable: p.gross_payable.format,
        payment_date: p.payment_date,
        units_quantity: p.units_quantity,
        view_link: "/capital_distribution_payments/#{p.id}"
      }
    end
  end

  # Lists portfolio investments.
  #
  # @param fund_ids [Array<Integer>, Integer, nil] Filter by fund IDs.
  # @param scope [String, nil] Predefined scope name.
  # @param query [Hash] Ransack query parameters.
  # @param sort [String, nil] Sort string.
  # @param limit [Integer, nil] Maximum number of records to return.
  # @param aggregate [String, nil] Optional aggregation: 'count'.
  # @return [Array<Hash>, Hash] List of portfolio investments or aggregate result.
  def list_portfolio_investments(fund_ids: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    Rails.logger.debug { "[FundAssistantDataManager] list_portfolio_investments called with fund_ids: #{fund_ids.inspect}, scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}, aggregate: #{aggregate.inspect}" }
    ransack_query = (query || {}).with_indifferent_access
    ransack_query[:s] ||= sort if sort.present?

    relation = Pundit.policy_scope(@user, PortfolioInvestment).includes(:fund, :portfolio_company, :investment_instrument)
    relation = relation.where(fund_id: fund_ids) if fund_ids.present?

    # Use HasScope to apply filters safely
    scope_error = unrecognized_scope_error(PortfolioInvestmentQuery, scope)
    return scope_error if scope_error

    scope_params = scope.present? ? { scope.to_sym => true } : {}
    relation = PortfolioInvestmentQuery.new.perform(collection: relation, params: scope_params)

    results = relation.ransack(ransack_query).result

    return perform_aggregation(results, aggregate, field: query&.dig(:aggregate_field), group_by: query&.dig(:group_by)) if aggregate.present?

    results = bounded_limit(results, limit)

    CutList.map(results) do |i|
      {
        id: i.id,
        portfolio_company_name: i.portfolio_company&.name,
        investment_instrument_name: i.investment_instrument&.name,
        investment_date: i.investment_date,
        amount: i.amount.format,
        fmv: i.fmv.format,
        quantity: i.quantity,
        unrealized_gain: i.unrealized_gain.format,
        gain: i.gain.format,
        fund_name: i.fund.name,
        view_link: "/portfolio_investments/#{i.id}"
      }
    end
  end

  # Lists fund ratios.
  #
  # @param fund_ids [Array<Integer>, Integer, nil] Filter by fund IDs.
  # @param scope [String, nil] Predefined scope name.
  # @param query [Hash] Ransack query parameters.
  # @param sort [String, nil] Sort string.
  # @param limit [Integer, nil] Maximum number of records to return.
  # @param aggregate [String, nil] Optional aggregation: 'count'.
  # @return [Array<Hash>, Hash] List of fund ratios or aggregate result.
  def list_fund_ratios(fund_ids: nil, scope: nil, query: {}, sort: nil, limit: nil, owner: nil, aggregate: nil)
    Rails.logger.debug { "[FundAssistantDataManager] list_fund_ratios called with fund_ids: #{fund_ids.inspect}, scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}, aggregate: #{aggregate.inspect}" }
    ransack_query = (query || {}).with_indifferent_access
    ransack_query[:s] ||= sort if sort.present?
    ransack_query[:fund_id_in] = Array(fund_ids) if fund_ids.present?

    relation = Pundit.policy_scope(@user, FundRatio).preload(:fund, :computation_context)
    if owner.present?
      ransack_query[:owner_type_eq] = owner[:type]
      ransack_query[:owner_id_eq] = owner[:id]
    else
      ransack_query[:owner_type_eq] = 'Fund'
      ransack_query[:owner_id_eq] = fund_ids if fund_ids.present?
    end

    # Route scope through a declared allowlist (HasScope), never a raw `send` -- see
    # list_capital_calls above for why. FundRatio does have real scopes ('latest',
    # 'default'), so those are what get allowlisted rather than dropping scope entirely.
    scope_error = unrecognized_scope_error(FundRatioQuery, scope)
    return scope_error if scope_error

    scope_params = scope.present? ? { scope.to_sym => true } : {}
    relation = FundRatioQuery.new.perform(collection: relation, params: scope_params)

    results = relation.ransack(ransack_query).result

    return perform_aggregation(results, aggregate, field: query&.dig(:aggregate_field), group_by: query&.dig(:group_by)) if aggregate.present?

    results = bounded_limit(results, limit)
    real_dates = real_ratio_dates(results, owner)

    mapped = CutList.map(results) do |r|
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
        view_link: "/fund_ratios/#{r.id}",
        **what_if_words(r, real_dates)
      }
    end

    return mapped if mapped.present?

    # Fund ratios (TVPI, DPI, RVPI, IRR, ...) are only ever available through this tool. An
    # empty array here is ambiguous to a model -- it can read as "the metric doesn't exist yet"
    # and invite it to derive one from calls/distributions instead. Say so explicitly so the
    # correct answer is "no computed ratio is available" rather than a self-computed multiple.
    {
      results: [],
      message: "No stored fund ratios found for the given fund(s)/filters. Fund ratios " \
               "(TVPI, DPI, RVPI, IRR and similar) are only retrievable through this " \
               "list_fund_ratios tool -- do not compute them yourself from calls, " \
               "distributions or other raw data. Tell the user no computed ratio is " \
               "available for this fund/date/scenario instead."
    }
  end

  # A what-if is a row of another scenario, or one worked out inside a saved scenario
  def what_if_ratio?(ratio) = (ratio.scenario.present? && ratio.scenario != "Default") || %w[FundScenario PortfolioScenario].include?(ratio.computation_context_type)

  # Publishing a what-if takes the `latest` mark off the fund's real rows, so scope latest gave Banyan Fund I's what-if of July 2027 as its
  # return (Dec 27, 2026). The newest real date of each such fund, to say where the real figures are; no query without a what-if in the list
  # @return [Hash{Integer => Date}]
  def real_ratio_dates(ratios, owner)
    fund_ids = owner.present? ? [] : ratios.select { |ratio| what_if_ratio?(ratio) }.filter_map(&:fund_id).uniq
    return {} if fund_ids.empty?

    Pundit.policy_scope(@user, FundRatio).unscope(:order).where(owner_type: 'Fund', owner_id: fund_ids, scenario: "Default", computation_context_type: nil).group(:fund_id).maximum(:end_date)
  end

  # Said on the row itself, so that it cannot be read as an actual figure
  def what_if_words(ratio, real_dates)
    return {} unless what_if_ratio?(ratio)

    real = real_dates[ratio.fund_id]
    where = "The real figures are for #{real.iso8601}: ask again with scenario_eq Default and end_date_eq #{real.iso8601}." if real
    { what_if: true, note: ["A saved what-if, not the fund's actual figure.", where].compact.join(" ") }
  end
  private :what_if_ratio?, :real_ratio_dates, :what_if_words

  # Lists account entries based on filters.
  #
  # @param fund_ids [Array<Integer>, Integer, nil] Filter by fund IDs.
  # @param folio_ids [Array<String>, String, nil] Filter by folio IDs.
  # @param scope [String, nil] Predefined scope name.
  # @param query [Hash] Ransack query parameters.
  # @param sort [String, nil] Sort string.
  # @param limit [Integer, nil] Maximum number of records to return.
  # @param aggregate [String, nil] Optional aggregation: 'count', 'sum', 'group_by'.
  # @return [Hash] List of account entry data or aggregate result.
  def list_account_entries(fund_ids: nil, folio_ids: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    Rails.logger.debug { "[FundAssistantDataManager] list_account_entries called with fund_ids: #{fund_ids.inspect}, folio_ids: #{folio_ids.inspect}, scope: #{scope.inspect}, query: #{query.inspect}, sort: #{sort.inspect}, limit: #{limit.inspect}, aggregate: #{aggregate.inspect}" }

    raise "Aggregation is MANDATORY for list_account_entries. Individual records cannot be fetched." if aggregate.blank?

    # Checked at the sink, so every caller is covered: the MCP tool (which also refuses it via the
    # ontology's require_one_of), the embedded Fund Assistant, and anything added later. An
    # all-funds read of account_entries filled the prod IN database disk on 2026-12-10. [nil] and
    # [""] are not a fund either.
    fund_ids = Array(fund_ids).compact_blank
    return { error: "fund_ids is required for list_account_entries: pass the ID of at least one fund (resolve names with list_funds). Totals across every fund are not served." } if fund_ids.empty?

    ransack_query = (query || {}).with_indifferent_access
    ransack_query[:s] ||= sort if sort.present?
    ransack_query[:fund_id_in] = fund_ids
    ransack_query[:folio_id_in] = Array(folio_ids) if folio_ids.present?

    relation = Pundit.policy_scope(@user, AccountEntry).includes(:fund)

    # Use HasScope to apply filters safely
    scope_error = unrecognized_scope_error(AccountEntryQuery, scope)
    return scope_error if scope_error

    scope_params = scope.present? ? { scope.to_sym => true } : {}
    relation = AccountEntryQuery.new.perform(collection: relation, params: scope_params)

    results = relation.ransack(ransack_query).result

    result = perform_aggregation(results, aggregate, field: ransack_query[:aggregate_field] || 'amount', group_by: ransack_query[:group_by])
    result = with_dates_covered(result, results, ransack_query)
    aggregate.to_s == "count" ? result : with_mixed_entries(result, results, ransack_query)
  end

  private

  # The largest group first, within each currency: "who committed most" read a list in the order the rows were made. Dates keep their own order
  def largest_first(result)
    groups = result[:groups] if result.is_a?(Hash)
    return result if groups.blank? || groups.any? { |group| group[:group].is_a?(Date) || group[:group].is_a?(Time) }

    result.merge(groups: groups.sort_by { |group| [group[:currency].to_s, -(group[:total] || group[:count]).to_d] })
  end
  private :largest_first

  # A NAV or a balance is booked again every quarter: a sum over several reporting dates added four quarters' NAV into one
  # figure (review finding 18). The answer says how many dates it covers, and warns when that is more than one.
  def with_dates_covered(result, results, query)
    return result unless result.is_a?(Hash) && result.exclude?(:error) && query[:group_by].to_s != "reporting_date"

    dates = results.unscope(:order).distinct.count(:reporting_date)
    result = result.merge(reporting_dates_covered: dates)
    return result if dates <= 1

    result.merge(warning: "This adds up entries of #{dates} reporting dates. A NAV or balance must be read for one date " \
                          "(reporting_date_eq), never summed across dates.")
  end
  private :with_dates_covered

  # The figure is still returned; what was added together is said with it
  def with_mixed_entries(result, results, query)
    # How many entries there are is true however they are mixed
    return result if !result.is_a?(Hash) || result.key?(:error) || query[:aggregate_field].to_s == "id"

    words = MixedEntries.warning(results, by: query[:group_by].presence)
    words ? result.merge(warning: [result[:warning], words].compact.join(" ")) : result
  end
  private :with_mixed_entries

  # Rejects an aggregate/group_by field that is not a real column on the model.
  #
  # This is a SQL injection guard, not a typo guard. `relation.sum(field)` and
  # `relation.group(field)` interpolate their argument as RAW SQL -- unlike `order`,
  # ActiveRecord does not check either against the model's columns. Both values originate
  # from an LLM (the MCP tools' `query` hash, and the embedded assistants' tool arguments),
  # so an unvalidated field is directly executable:
  #
  #   sum("(SELECT max(id) FROM users)")                  -> executes the subquery
  #   group("(SELECT email FROM users LIMIT 1)")          -> returns that email as the
  #                                                          GROUP KEY, i.e. an arbitrary
  #                                                          read that bypasses Pundit
  #
  # Checking at the sink covers every caller -- MCP tools, embedded assistants and anything
  # added later -- rather than relying on each one to validate first.
  #
  # @return [Hash, nil] an error hash when a field is not a column, nil when both are safe
  def aggregation_column_error(model, aggregate, field, group_by)
    columns = model.column_names
    column = lambda do |name|
      name = name.to_s
      name == 'id' || columns.include?(name) || columns.include?("#{name}_cents") || DERIVED_MONEY_FIELDS.dig(model.name, name)
    end

    # Written as a skip for the one branch that demonstrably ignores `field` ('count'),
    # rather than an allowlist of the two that read it today: a branch added later (avg,
    # min, max) then inherits the check instead of silently bypassing it back into raw SQL.
    return { error: "Unknown aggregate field '#{field}' for #{model.name}." } if aggregate.to_s != 'count' && field.present? && !column.call(field)
    return nil if group_by.blank? || column.call(group_by)
    # investor_category is the one joined-table dimension, and ONLY the group_by branch
    # maps it (to investors.category) -- as a sum field it would still reach invalid SQL.
    return nil if group_by.to_s == 'investor_category'

    { error: "Unknown group_by field '#{group_by}' for #{model.name}." }
  end
  private :aggregation_column_error

  # Performs aggregation on a relation using database queries.
  # This method ensures that aggregations (count, sum, group_by) are performed
  # at the database level rather than loading all records into memory.
  #
  # @param results [ActiveRecord::Relation] The relation to aggregate.
  # @param aggregate [String] Aggregation type ('count', 'sum', 'group_by').
  # @param field [String, nil] The field to aggregate on.
  # @param group_by [String, nil] The field to group by.
  # @return [Hash] Aggregation result.
  def perform_aggregation(results, aggregate, field: nil, group_by: nil)
    result = aggregation(results, aggregate, field:, group_by:)
    aggregate.to_s == "group_by" ? with_group_names(result, results.model, group_by) : result.merge(split_of(results, aggregate, field))
  end

  # A total or a count of records in several funds comes with its split by fund, and one of a single fund by call or distribution: "14 of 22 are
  # onboarded" was said without the fund where none is. The ledger is left out: a second grouping of it is a heavy query
  def split_of(results, aggregate, field)
    model = results.model
    return {} if model == AccountEntry || %w[count sum].exclude?(aggregate.to_s)

    SPLITS.each do |column, key|
      next unless model.column_names.include?(column)

      # One more than is shown: a longer split is a list to ask for, not a side note
      parts = results.unscope(:order).group("#{model.table_name}.#{column}").limit(MAX_SPLIT + 1).count.size
      next if parts < 2
      return {} if parts > MAX_SPLIT

      split = with_group_names(aggregation(results, "group_by", field: aggregate.to_s == "count" ? "id" : field, group_by: column), model, column)
      return split[:groups] ? { key => split[:groups].map { |group| split_row(group, split[:currency]) } } : {}
    end
    {}
  end
  private :split_of

  def split_row(group, currency)
    { name: group[:group_name] || group[:group], count: group[:count], total: group[:total_display] || group[:total], currency: (group[:currency] || currency if group[:total]) }.compact
  end
  private :split_row

  # Groups keyed by an id (capital_call_id 1300) also carry the record's name ("Call 4"), read through the user's own
  # scope: the model was left to guess which call "1300" was
  def with_group_names(result, model, group_by)
    link = model.reflect_on_all_associations(:belongs_to).find { |assoc| !assoc.polymorphic? && assoc.foreign_key.to_s == group_by.to_s }
    return result unless link && result.is_a?(Hash) && result[:groups].is_a?(Array)

    ids = result[:groups].filter_map { |group| group[:group] }.uniq
    names = Pundit.policy_scope(@user, link.klass).where(id: ids).to_h { |record| [record.id, record.try(:name).presence || record.to_s] }
    result.merge(groups: result[:groups].map { |group| { group: group[:group], group_name: names[group[:group]] }.compact.merge(group.except(:group)) })
  rescue Pundit::NotDefinedError
    result
  end
  private :with_group_names

  def aggregation(results, aggregate, field: nil, group_by: nil)
    Rails.logger.debug { "[FundAssistantDataManager] perform_aggregation: aggregate=#{aggregate}, field=#{field}, group_by=#{group_by}" }

    column_error = aggregation_column_error(results.model, aggregate, field, group_by)
    return column_error if column_error

    case aggregate
    when 'count'
      # Direct database count query: SELECT COUNT(*) FROM ...
      { count: results.count }
    when 'sum'
      return { error: "Field is required for sum aggregation" } if field.blank?

      sum_field, money = money_sum_column(results.model, field)

      money ? currency_aware_sum(results, sum_field) : { total: results.sum(sum_field) }
    when 'group_by'
      return { error: "Group by field is required" } if group_by.blank?
      return { error: "Field is required for group_by aggregation (e.g., sum or count of field)" } if field.blank?

      group_field = group_by.to_s
      sum_field = field.to_s

      # Handle mapping for joined tables (e.g., investor details)
      group_field = 'investors.category' if group_field == 'investor_category' && results.model.column_names.exclude?('investor_category')
      # Qualified, because the currency joins bring in tables with the same column names (fund_id, created_at)
      group_field = "#{results.model.table_name}.#{group_field}" if results.model.column_names.include?(group_field)

      # Unscope order to avoid SQL grouping errors
      base_relation = results.unscope(:order).group(group_field)

      if sum_field == 'id'
        # Grouped count query: SELECT group_field, COUNT(id) ... GROUP BY group_field
        grouped_data = base_relation.count
        formatted_data = grouped_data.map do |key, value|
          { group: key, count: value }
        end
        { groups: formatted_data }
      else
        sum_field, money = money_sum_column(results.model, sum_field)

        money ? currency_aware_group_by_sum(base_relation, results.model, sum_field) : { groups: flat_grouped_sum(base_relation, sum_field) }
      end
    else
      { error: "Unsupported aggregation type: #{aggregate}" }
    end
  end

  # @return [Array(String, Boolean)] the SQL to sum for `field` and whether it is money (cents): `<field>_cents` when
  #   that column exists, a DERIVED_MONEY_FIELDS expression, else the field as named
  def money_sum_column(model, field)
    name = field.to_s
    return ["#{name}_cents", true] if model.column_names.include?("#{name}_cents")
    return [Arel.sql(DERIVED_MONEY_FIELDS.dig(model.name, name)), true] if DERIVED_MONEY_FIELDS.dig(model.name, name)

    [name, false]
  end
  private :money_sum_column

  # Formats a plain (non-money, or currency-unresolved) grouped sum: SELECT group_field,
  # SUM(sum_field) ... GROUP BY group_field.
  def flat_grouped_sum(base_relation, sum_field)
    base_relation.sum(sum_field).map { |key, value| { group: key, total: value } }
  end
  private :flat_grouped_sum

  # Sums a money field with currency grouped in, for models listed in CURRENCY_GROUPING.
  # Returns a single { total:, currency: } when only one currency is present (the common
  # case -- most requests are already scoped to one fund/instrument), or a
  # { totals_by_currency: [...] } breakdown when more than one currency is present, instead
  # of silently adding cents across currencies into one misleading number. Models not in
  # CURRENCY_GROUPING keep the old flat (currency-mixing-prone) behavior, flagged with
  # `currency_unresolved: true` so the caller knows this particular total hasn't been
  # verified single-currency -- see CURRENCY_GROUPING's comment for which models these are
  # and why.
  # Money totals are summed in cents and returned in MAJOR units, with the figure formatted in its currency when it is known
  # (total_display: "₹3,35,32,16,819.93"). They used to be returned in cents, unlabelled: Fund 1's calls summed to "335321681993.94",
  # 100 times the real ₹335.3 crore, and Jarvis read such raw numbers aloud (docs/modules/ai/jarvis/jarvis_cfo_review.md, Dec 19, 2026).
  # Filters and sorts already take major units (RansackerAmounts); totals now speak the same units.
  def money_total(cents, currency = nil)
    major = (BigDecimal(cents.to_s) / 100).round(2).to_f
    return { total: major } if currency.blank?

    { total: major, total_display: Money.new(BigDecimal(cents.to_s).round, currency).format }
  rescue Money::Currency::UnknownCurrency
    { total: major }
  end
  private :money_total

  # @return [Array(Object, String), nil] the join needed and the SQL naming the currency `sum_field` is stored in,
  #   nil when the model's currency is not known
  def currency_source(model, sum_field)
    config = CURRENCY_GROUPING[model.name]
    return unless config
    return [config[:folio_join], FOLIO_CURRENCY_SQL] if config[:folio_join] && sum_field.to_s.match?(/\A(\w+_)?folio_/)
    return [config[:join], TRACKING_CURRENCY_SQL] if config[:join] == :fund && sum_field.to_s.start_with?('tracking_')

    [config[:join], config[:column]]
  end
  private :currency_source

  def currency_aware_sum(results, sum_field)
    source = currency_source(results.model, sum_field)
    return money_total(results.sum(sum_field)).merge(currency_unresolved: true) unless source

    join, column = source
    scoped = results.unscope(:order)
    scoped = scoped.joins(join) if join
    by_currency = scoped.group(Arel.sql(column)).sum(sum_field)

    if by_currency.empty?
      # No rows matched at all -- match the old flat behavior's shape ({ total: 0 }, no
      # currency key) rather than a `currency: nil` a naive consumer could interpolate into
      # something like "$0 null".
      { total: 0 }
    elsif by_currency.size == 1
      money_total(by_currency.values.first, by_currency.keys.first).merge(currency: by_currency.keys.first)
    else
      { totals_by_currency: by_currency.map { |currency, total| { currency: currency }.merge(money_total(total, currency)) },
        warning: "Multiple currencies present; returned as a per-currency breakdown instead of one total." }
    end
  end
  private :currency_aware_sum

  # Same idea as currency_aware_sum, but for the 'group_by' branch: compounds the caller's
  # GROUP BY with currency. When every group turns out to share one currency, the output
  # shape is unchanged from before (`{ group:, total: }`) so existing consumers aren't
  # broken by this fix; only when a group actually spans multiple currencies does each row
  # gain a `currency` key, since blending currencies within a single group's total would be
  # exactly the bug this fix exists to prevent.
  def currency_aware_group_by_sum(base_relation, model, sum_field)
    join, column = currency_source(model, sum_field)
    unless column
      groups = base_relation.sum(sum_field).map { |key, value| { group: key }.merge(money_total(value)) }
      return { groups: groups, currency_unresolved: true }
    end

    scoped = join ? base_relation.joins(join) : base_relation
    grouped_data = scoped.group(Arel.sql(column)).sum(sum_field)
    currencies_seen = grouped_data.keys.map { |(_group, currency)| currency }.uniq

    formatted_data = grouped_data.map do |(key, currency), value|
      currencies_seen.size > 1 ? { group: key, currency: currency }.merge(money_total(value, currency)) : { group: key }.merge(money_total(value, currency))
    end

    result = { groups: formatted_data }
    result[:currency] = currencies_seen.first if currencies_seen.size == 1
    result[:warning] = "Multiple currencies present within these groups; each group is broken out by currency." if currencies_seen.size > 1
    result
  end
  private :currency_aware_group_by_sum
end
# rubocop:enable Metrics/CyclomaticComplexity
