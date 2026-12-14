# Service for listing and filtering Account Entries.
#
# This service encapsulates the logic for Ransack search, Pundit scoping,
# custom filters, time series generation, and pivot tables used in the
# AccountEntriesController index action.
#
# It ensures that a policy scope is always applied to the query:
# 1. If a block is given, it yields the relation to the block (allowing controllers to use `policy_scope` helper).
# 2. If no block is given, it uses `Pundit.policy_scope!` directly.
class AccountEntryList < BaseList
  Result = Struct.new(:q, :account_entries, :fund, :fund_defaulted, :data_frame, :adhoc_json, :template, :time_series, :pivot, :row_limit_exceeded, :error, :redirect_url, keyword_init: true)

  # A request narrowed by one of these already returns a small slice of the ledger, whichever
  # fund it is in, so it is not given a default fund (e.g. an import's entries, one folio).
  NARROWING_ATTRIBUTES = %w[capital_commitment_id investor_id import_upload_id folio_id parent_id].freeze

  REPORTING_DATE_LOWER_BOUND_PREDICATES = %w[gt gteq].freeze
  REPORTING_DATE_UPPER_BOUND_PREDICATES = %w[lt lteq].freeze

  # Shown when a request asks for every fund at once (fund_id= present but blank). Listing all
  # funds made MySQL de-duplicate the whole ledger in an on-disk temp table, which filled the
  # data box disk on 2026-12-10 (prod IN). A listing always names one fund now.
  FUND_REQUIRED_MESSAGE = "Choose a fund to list account entries.".freeze

  # The only ransack predicates that pin a narrowing attribute to given values (see
  # #narrowing_condition_given?). not_eq, present, gt … leave the request spanning every fund.
  NARROWING_PREDICATES = %w[eq in].freeze

  # Columns the JSON feed never renders (see #json_feed_columns). explanation is the formula
  # working shown on one entry's page, ~1 KB a row.
  JSON_FEED_SKIPPED_COLUMNS = %w[explanation].freeze

  # @param current_user [User] The user performing the action.
  # @param params [Hash] The parameters for filtering and search.
  # @param request_referer [String] Optional referer URL for redirects on error.
  # @yield [relation] Optional block for applying policy scope.
  def self.call(current_user, params, request_referer = nil, &)
    new(current_user, params, request_referer).call(&)
  end

  # Row count for ModelDownload's export cap: the same number as records.count, counted without the
  # SELECT DISTINCT subquery (see AccountEntrySearch.count)
  def self.count_records(account_entries)
    AccountEntrySearch.count(account_entries)
  end

  def initialize(current_user, params, request_referer)
    @request_referer = request_referer
    super(current_user, params)
  end

  def call(&)
    # AEF-X1..X4, D3 — refuse a blank fund ("All Funds") before any account_entries query runs, and
    # before ensure_default_fund, which steps aside as soon as the fund_id key is present
    if (error = fund_required_error)
      return Result.new(error: error, redirect_url: fund_required_redirect_url)
    end

    ensure_default_filters
    @fund_defaulted = false
    ensure_default_fund
    @q = AccountEntry.ransack(@params[:q])

    @account_entries = apply_policy_scope(@q.result, &)
    @account_entries = @account_entries.preload(:fund, :investor, :investor_kyc, capital_commitment: :investor_kyc)
    # AEF-T1 — the same MySQL statement ceiling as the Period Report, on every query a web request
    # builds from this scope (list page, JSON feed, pivot plucks, grouped data frame), so one heavy
    # request is stopped by the database instead of holding a Puma worker for minutes. No-op on SQLite.
    # Not for an Excel export (MySQL-only, so checked on the prod dump, not in Cucumber): that runs in ModelDownloadJob, off the web workers, and
    # reading 50,000 full rows of a large fund takes ~20 s cold (fund 321 on the prod dump), so a
    # 15 s ceiling would fail exports that work today. Exports keep running without it, as before.
    @account_entries = AccountEntryReport.with_statement_timeout(@account_entries) unless excel_export?

    sort_by_id_then_existing
    filter_index

    @fund = Fund.find(@params[:fund_id]) if @params[:fund_id].present?

    Result.new(build_result_attributes)
  end

  # Public: AccountEntriesController#trigger_model_download asks the same question before it
  # queues an export, so the user hears about it at once rather than from a failed job.
  # Reads only the request; runs no query.
  def fund_required_error
    # No fund_id key at all (menu link, fresh load, a commitment/import/folio link): unchanged,
    # ensure_default_fund picks the fund or the narrowing filter bounds the request
    # (account_entries_default_fund.feature)
    return nil unless @params.key?(:fund_id)
    # A fund was picked (account_entries_default_fund.feature)
    return nil if @params[:fund_id].present?

    # AEF-X1..X4, D1..D3 — fund_id= is blank: "All Funds", an old bookmark, or the export/JSON of such a page
    FUND_REQUIRED_MESSAGE
  end

  private

  # Every account_entries column except `explanation`, table-qualified (the policy scope joins funds,
  # whose column names overlap). Read from the model, so a column added later is included.
  def json_feed_columns
    (AccountEntry.column_names - JSON_FEED_SKIPPED_COLUMNS).map { |column| "account_entries.#{column}" }
  end

  # ModelDownloadJob is handed the controller's params of the .xlsx request, so they carry format=xlsx.
  # The controller itself never calls this service for xlsx (it queues the job and returns).
  def excel_export?
    @params[:format].to_s == "xlsx"
  end

  # Where a refused request goes: the user's own filters minus fund_id. With no fund_id key,
  # ensure_default_fund opens the user's first fund ("Showing account entries of fund X"), which
  # is cheap and cannot be refused again, so this never loops. Not the referer: that is often
  # the very URL just refused (see AccountEntryReportsController#handle_report_timeout).
  def fund_required_redirect_url
    # The controller hands in ActionController::Parameters; ModelDownload a plain indifferent hash
    given = @params.respond_to?(:to_unsafe_h) ? @params.to_unsafe_h : @params.to_h
    kept = given.except("fund_id", "page", "controller", "action", "format")
    Rails.application.routes.url_helpers.account_entries_path(params: kept)
  end

  # Open on the user's first fund (the entity's own fund ordering) instead of every fund of the
  # entity: with all funds the database sorts and de-duplicates the whole ledger. Only applies
  # when the request names no fund and is not already narrowed by another filter (see
  # NARROWING_ATTRIBUTES); any fund (or funds) the user picks is left exactly as given.
  #
  # A present fund_id key means a fund was picked; a blank one ("All Funds", an old bookmark) has
  # already been refused by #fund_required_error. A fresh page load has no fund_id key at all.
  #
  # Written into params[:fund_id], exactly as if the user had picked the fund in the top
  # "Fund Name" filter, so that filter shows the fund's name and the links built from the
  # params ("Delete Results", paging, New Account Entry) carry it. The page tells the user
  # which fund is shown (fund_defaulted).
  def ensure_default_fund
    # fund_id is in the URL: a fund was picked (a blank one never gets this far).
    return if @params.key?(:fund_id)
    return if NARROWING_ATTRIBUTES.any? { |name| @params[name].present? }

    # No fund_id in the URL (menu link, bookmark, fresh load), but a fund or narrowing
    # condition in q that really pins the request to a small slice (see #narrowing_condition_given?).
    return if narrowing_condition_given?

    # Nothing narrows the request: open on the first fund the user can access.
    default_fund = Pundit.policy_scope!(@current_user, Fund).ordered.order("funds.id").first
    return unless default_fund

    @params[:fund_id] = default_fund.id
    @fund_defaulted = true
  end

  # Does q pin the request to given funds, folios, commitments, investors, imports or parents?
  # Only a condition that does counts — anything else would skip the default fund and list
  # every fund (the All Funds read that filled the database disk on 2026-12-10):
  #   AEF-N1 — only eq/in pin values: folio_id_not_eq, investor_id_present, fund_id_not_in … do not
  #   AEF-N2 — every attribute must be a narrowing one: folio_id_or_name_eq can match any fund by name
  #   AEF-N3 — OR-ed top-level conditions (q[m]=or) narrow nothing: one of them is enough to match
  # Conditions inside nested groupings (q[g]) are not in .conditions, so they never count (fails closed).
  def narrowing_condition_given?
    search = AccountEntry.ransack(@params[:q])
    # AEF-N3
    return false if search.base.combinator.to_s == "or"

    wanted = ['fund_id'] + NARROWING_ATTRIBUTES
    search.conditions.any? do |condition|
      names = condition.attributes.map(&:name)
      # AEF-N2 — every attribute is a narrowing one; AEF-N1 — the predicate pins values
      names.any? && (names - wanted).empty? && NARROWING_PREDICATES.include?(condition.predicate_name)
    end
  end

  # Force a reporting_date lower bound for perf, unless the user already gave one.
  #
  # Ransack accepts params[:q] in two shapes: a simple hash ("reporting_date_gt" => ...)
  # or an "advanced search" condition tree from the search builder UI.
  def ensure_default_filters
    @params[:q] ||= {}

    reporting_date_conditions = AccountEntry.ransack(@params[:q]).conditions.select do |condition|
      condition.attributes.map(&:name).include?('reporting_date')
    end

    # A gt/gteq ("greater than") condition already bounds the query on the left —
    # nothing to do. An eq ("equals") condition pins to a single date, which bounds
    # it too. An lt/lteq ("less than") condition alone does NOT bound the left side,
    # so it doesn't count as already-constrained.
    already_has_lower_bound = reporting_date_conditions.any? { |c| REPORTING_DATE_LOWER_BOUND_PREDICATES.include?(c.predicate_name) || c.predicate_name == 'eq' }
    return if already_has_lower_bound

    # No lower bound: default one in. If the user gave an upper bound, anchor to the
    # start of *that* year (e.g. "before 2026-06-15" -> default "on/after 2026-01-01").
    # Otherwise just use the start of the current year.
    upper_bound = reporting_date_conditions.find { |c| REPORTING_DATE_UPPER_BOUND_PREDICATES.include?(c.predicate_name) }
    year = reporting_date_condition_year(upper_bound) || Time.zone.today.year
    # ISO: ransack parses this back with Date._parse, which is locale-blind and reads
    # slashed dates as dd/mm/yyyy. Jan 1 is symmetric so it never misparsed, but the
    # localized form was still wrong in kind -- see the reporting_date link in RunFormulas.
    @params[:q][:reporting_date_gt] = Date.new(year, 1, 1).to_fs(:db)
  end

  def reporting_date_condition_year(condition)
    return nil unless condition

    Date.parse(condition.values.first&.value.to_s).year
  rescue ArgumentError, TypeError
    nil
  end

  def build_result_attributes
    result_attrs = { q: @q, fund: @fund, fund_defaulted: @fund_defaulted, account_entries: @account_entries }

    if @params[:group_fields].present?
      build_data_frame_result(result_attrs)
    elsif @params[:time_series].present?
      build_time_series_result(result_attrs)
    elsif @params[:pivot] == "true"
      pivot = build_pivot_table
      result_attrs[:pivot] = pivot
      result_attrs[:row_limit_exceeded] = pivot.row_limit_exceeded
    else
      result_attrs[:account_entries] = AccountEntrySearch.perform(@account_entries, @current_user, @params)
      # AEF-F1 — the JSON feed (ag grid, all=true, and the JSON API) renders every column but
      # `explanation` (_account_entry.json.jbuilder), which averages ~1 KB a row on prod — most of
      # the row. Leave it out of the SELECT; the JSON is unchanged. Only for JSON: the HTML and
      # Excel lists choose their columns from user settings and are left as they were.
      result_attrs[:account_entries] = result_attrs[:account_entries].select(json_feed_columns) if @params[:format].to_s == "json"
      result_attrs[:template] = "index"
    end
    result_attrs
  end

  def build_data_frame_result(result_attrs)
    data_frame = AccountEntryDf.new.df(@account_entries, @current_user, @params)
    result_attrs[:data_frame] = data_frame
    result_attrs[:adhoc_json] = data_frame.to_a.to_json
    # M10 — a grouped list may pick one of its own folder's views (index_group, …) by bare name only; a
    # path ("/", "../") falls back to the default view, so the request never names a template elsewhere
    result_attrs[:template] = @params[:template].to_s.match?(/\A[a-z0-9_]+\z/) ? @params[:template].to_s : "index"
  end

  def build_time_series_result(result_attrs)
    error = check_time_series_params
    if error
      result_attrs[:error] = error
      result_attrs[:redirect_url] = @request_referer || Rails.application.routes.url_helpers.account_entries_path(params: @params.to_unsafe_h)
    else
      result_attrs[:time_series] = AccountEntryTimeSeries.new(@account_entries).call
    end
  end

  def build_pivot_table
    group_by_param = @params[:group_by] || 'entry_type'
    show_breakdown = @params[:show_breakdown] == "true"
    AccountEntryPivot.new(
      @account_entries,
      group_by: group_by_param,
      show_breakdown: show_breakdown,
      page: @params[:page],
      per_page: @params[:per_page] || 20
    ).call
  end

  def filter_index
    # Step 1: Apply basic equality filters
    @account_entries = filter_params(
      @account_entries,
      :capital_commitment_id,
      :investor_id,
      :import_upload_id,
      :fund_id,
      :entry_type,
      :folio_id,
      :unit_type,
      :cumulative,
      :parent_id,
      :parent_type
    )

    # Step 2: Special case - only fund-level accounts (no capital commitment)
    @account_entries = @account_entries.where(capital_commitment_id: nil) if @params[:fund_accounts_only].present?

    # Step 3: Apply reporting_date range filter (start and/or end)
    filter_range(
      :reporting_date,
      start_date: @params[:reporting_date_start],
      end_date: @params[:reporting_date_end]
    )
  end

  def filter_range(column, start_date:, end_date:)
    return unless start_date.present? || end_date.present?

    @account_entries = if start_date.present? && end_date.present?
                         @account_entries.where(column => start_date..end_date)
                       elsif start_date.present?
                         @account_entries.where("#{column} >= ?", start_date)
                       else # end_date.present?
                         @account_entries.where("#{column} <= ?", end_date)
                       end
  end

  def check_time_series_params
    time_series_error = []

    if @params[:fund_id].blank?
      @params[:fund_id] = @current_user.entity.funds.first&.id
      time_series_error << "Please select a fund."
    end
    # Ensure that folio_id is not nil in the ransack params
    unless @q.conditions.any? { |c| c.attributes.map(&:name).include?('folio_id') }
      # Add a condition to the ransack query where folio_id is XYX
      @params[:q] ||= {}
      @params[:q][:folio_id_eq] = "Please Enter Folio ID"
      # Redirect to the current path with notice
      time_series_error << "Please select a folio."
    end

    unless @q.conditions.any? { |c| c.attributes.map(&:name).include?('reporting_date') }
      # Add a condition to the ransack query where folio_id is XYX
      @params[:q] ||= {}
      @params[:q][:reporting_date] = Time.zone.today
      # Redirect to the current path with notice
      time_series_error << "Please select a reporting date."
    end

    time_series_error.presence&.join(" ")
  end

  def sort_by_id_then_existing
    # Pull whatever ORDER BY ransack already applied
    existing_orders = @account_entries.order_values
    # e.g. [#<Arel::Nodes::Ascending ...>, #<Arel::Nodes::Descending ...>, ...]
    # or sometimes [] / [nil] / [""]

    # Clean obvious junk like nil/"" so we don't pass them back
    clean_orders = existing_orders.reject { |frag| frag.respond_to?(:blank?) ? frag.blank? : frag.nil? }

    if clean_orders.present?
      # Does the primary sort already include id? (either as symbol or SQL/Arel)
      includes_id =
        clean_orders.any? do |frag|
          frag.to_s.match?(/\baccount_entries\.id\b/i) || frag == :id || frag == "id"
        end

      @account_entries = if includes_id
                           # We already have id in the sort, so just reapply ransack's order
                           @account_entries.reorder(clean_orders)
                         else
                           # Reapply ransack's full order first, then add id as a stable tiebreaker
                           @account_entries.reorder(clean_orders).order("account_entries.id ASC")
                         end
    else
      # Ransack gave us no order at all → default to id
      @account_entries = @account_entries.reorder(nil).order("account_entries.id ASC")
    end
  end
end
