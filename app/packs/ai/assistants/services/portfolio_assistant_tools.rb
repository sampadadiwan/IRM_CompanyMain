# PortfolioAssistantTools
#
# Tools for the PortfolioAssistant.
#
module PortfolioAssistantTools
  # Tool to list portfolio companies.
  class ListPortfolioCompanies < RubyLLM::Tool
    def name = "list_portfolio_companies"

    description "List all portfolio companies with optional Ransack filtering, ordering, and limiting. " \
                "Construct a query hash using available attributes and predicates. " \
                "Attributes: investor_name, city, tag_list. " \
                "Predicates: _cont (contains), _eq (equals), _gt (greater than), _lt (less than), _gteq (>=), _lteq (<=). " \
                "Ordering & Limiting: ALWAYS pass `sort` and `limit` for efficiency. Examples: sort: 'investor_name asc', limit: 10."
    parameter :scope, type: :string, description: "Filter by a predefined scope. Available scopes: 'portfolio_companies', 'not_portfolio_companies', 'advisors', 'rms', 'without_investor_accesses'", required: false
    parameter :aggregate_field, type: :string, description: "Field to perform sum or group_by on", required: false
    parameter :group_by_field, type: :string, description: "Field to group results by", required: false
    parameter :query, type: :object, description: "Ransack query hash, e.g. { investor_name_cont: 'Venture', tag_list_cont: 'Tech' }", required: false
    parameter :sort, type: :string, description: "Optional sort string, e.g. 'investor_name asc'. (Maps to Ransack `s`)", required: false
    parameter :limit, type: :integer, description: "Optional limit on the number of records returned. Recommended for efficiency.", required: false
    parameter :aggregate, type: :string, description: "Perform an aggregation: 'count', 'sum', 'group_by'", required: false

    def initialize(assistant)
      super()
      @assistant = assistant
    end

    def execute(scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil, **_kwargs)
      q = (query || {}).with_indifferent_access
      q[:aggregate_field] ||= aggregate_field if aggregate_field.present?
      q[:group_by] ||= group_by_field if group_by_field.present?

      CutList.text(@assistant.list_portfolio_companies(scope: scope, query: q, sort: sort, limit: limit, aggregate: aggregate))
    end
  end

  # Tool to get a one-call high-level overview of a portfolio company: total invested,
  # current FMV, latest valuation, and TVPI/RVPI. Added so a single "summarize Company X"
  # question doesn't have to be answered by chaining GetPortfolioCompanyDetails +
  # ListValuations + two ListFundRatios calls.
  class GetPortfolioCompanySnapshot < RubyLLM::Tool
    def name = "get_portfolio_company_snapshot"

    description "Get a high-level financial snapshot for a specific portfolio company in one call: " \
                "FMV and invested per fund (each in that fund's own currency, never summed across funds), latest valuation, and TVPI/RVPI multiples. " \
                "Prefer this over separate detail/valuation/fund-ratio calls for a general company overview."
    parameter :portfolio_company_id, type: "integer", description: "The ID of the portfolio company", required: true

    def initialize(assistant)
      super()
      @assistant = assistant
    end

    def execute(portfolio_company_id:)
      @assistant.get_portfolio_company_snapshot(portfolio_company_id: portfolio_company_id).to_json
    end
  end

  # Tool to get details for a specific portfolio company.
  class GetPortfolioCompanyDetails < RubyLLM::Tool
    def name = "get_portfolio_company_details"

    description "Get detailed information about a specific portfolio company."
    parameter :portfolio_company_id, type: "integer", description: "The ID of the portfolio company", required: true

    def initialize(assistant)
      super()
      @assistant = assistant
    end

    def execute(portfolio_company_id:)
      @assistant.get_portfolio_company_details(portfolio_company_id: portfolio_company_id).to_json
    end
  end

  # Tool to list valuations for a portfolio company.
  class ListValuations < RubyLLM::Tool
    def name = "list_valuations"

    description "List valuations for a portfolio company. " \
                "Construct a query hash using available attributes and predicates. " \
                "Attributes: valuation_date, per_share_value_cents, currency, synthetic. " \
                "Predicates: _cont (contains), _eq (equals), _gt (greater than), _lt (less than), _gteq (>=), _lteq (<=). " \
                "Ordering & Limiting: ALWAYS pass `sort` and `limit` for efficiency, especially for 'top', 'latest', or 'largest' requests. Example: sort: 'valuation_date desc', limit: 10. (Maps to Ransack `s`)"
    parameter :portfolio_company_id, type: "integer", description: "The ID of the portfolio company", required: true
    parameter :scope, type: :string, description: "Filter by a predefined scope. Available scopes: 'with_synthetic'", required: false
    parameter :aggregate_field, type: :string, description: "Field to perform sum or group_by on", required: false
    parameter :group_by_field, type: :string, description: "Field to group results by", required: false
    parameter :query, type: :object, description: "Ransack query hash, e.g. { currency_eq: 'USD' }", required: false
    parameter :sort, type: :string, description: "Optional sort string, e.g. 'valuation_date desc'. (Maps to Ransack `s`) ", required: false
    parameter :limit, type: :integer, description: "Optional limit on the number of records returned. Recommended for efficiency.", required: false
    parameter :aggregate, type: :string, description: "Perform an aggregation: 'count', 'sum', 'group_by'", required: false

    def initialize(assistant)
      super()
      @assistant = assistant
    end

    def execute(portfolio_company_id:, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil, **_kwargs)
      q = (query || {}).with_indifferent_access
      q[:aggregate_field] ||= aggregate_field if aggregate_field.present?
      q[:group_by] ||= group_by_field if group_by_field.present?

      CutList.text(@assistant.list_valuations(portfolio_company_id: portfolio_company_id, scope: scope, query: q, sort: sort, limit: limit, aggregate: aggregate))
    end
  end

  # Tool to list portfolio investments.
  class ListPortfolioInvestments < RubyLLM::Tool
    def name = "list_portfolio_investments"

    description "List portfolio investments (buys and sells) for a portfolio company. " \
                "Construct a query hash using available attributes and predicates. " \
                "Attributes: investment_date, amount_cents, fmv_cents, gain_cents, quantity, notes, startup, proforma. " \
                "Predicates: _cont (contains), _eq (equals), _gt (greater than), _lt (less than), _gteq (>=), _lteq (<=). " \
                "Ordering & Limiting: ALWAYS pass `sort` and `limit` for efficiency, especially for 'top', 'latest', or 'largest' requests. Example: sort: 'investment_date desc', limit: 10. (Maps to Ransack `s`)"
    parameter :portfolio_company_id, type: "integer", description: "The ID of the portfolio company", required: true
    parameter :scope, type: :string, description: "Filter by a predefined scope. Available scopes: 'buys', 'sells', 'conversions', 'distributed', 'not_distributed', 'proforma', 'non_proforma'", required: false
    parameter :aggregate_field, type: :string, description: "Field to perform sum or group_by on", required: false
    parameter :group_by_field, type: :string, description: "Field to group results by", required: false
    parameter :query, type: :object, description: "Ransack query hash, e.g. { notes_cont: 'initial' }", required: false
    parameter :sort, type: :string, description: "Optional sort string, e.g. 'investment_date desc'. (Maps to Ransack `s`) ", required: false
    parameter :limit, type: :integer, description: "Optional limit on the number of records returned. Recommended for efficiency.", required: false
    parameter :aggregate, type: :string, description: "Perform an aggregation: 'count', 'sum', 'group_by'", required: false

    def initialize(assistant)
      super()
      @assistant = assistant
    end

    def execute(portfolio_company_id:, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil, **_kwargs)
      return { error: "At least one filter (portfolio_company_id, scope, or query) must be provided for list_portfolio_investments as the dataset is too large." }.to_json if portfolio_company_id.blank? && scope.blank? && (query.blank? || query.values.all?(&:blank?)) && aggregate.blank?

      q = (query || {}).with_indifferent_access
      q[:aggregate_field] ||= aggregate_field if aggregate_field.present?
      q[:group_by] ||= group_by_field if group_by_field.present?

      CutList.text(@assistant.list_portfolio_investments(portfolio_company_id: portfolio_company_id, scope: scope, query: q, sort: sort, limit: limit, aggregate: aggregate))
    end
  end

  # Tool to list KPIs for a portfolio company.
  class ListPortfolioKpis < RubyLLM::Tool
    def name = "list_portfolio_kpis"

    description "List KPIs for one or more portfolio companies. " \
                "Construct a query hash using available attributes and predicates. " \
                "Attributes: name, value, source. " \
                "Predicates: _cont (contains), _eq (equals), _gt (greater than), _lt (less than), _gteq (>=), _lteq (<=). " \
                "Ordering & Limiting: ALWAYS pass `sort` and `limit` for efficiency. Example: sort: 'name asc', limit: 10. " \
                "DEFAULTS TO THE LAST 12 MONTHS if no date filter is given. For multi-year/all-time requests, " \
                "pass query: { all_time_eq: 'true' } or an explicit kpi_report_as_of_gteq."
    parameter :portfolio_company_ids, type: "array", description: "The IDs of the portfolio companies", required: true
    parameter :scope, type: :string, description: "Filter by a predefined scope. Available scopes: 'actuals', 'budgets', 'ics', 'monthly', 'quarterly', 'yearly', 'ytd'", required: false
    parameter :aggregate_field, type: :string, description: "Field to perform sum or group_by on", required: false
    parameter :group_by_field, type: :string, description: "Field to group results by", required: false
    parameter :query, type: :object, description: "Ransack query hash, e.g. { name_cont: 'Revenue', kpi_report_as_of_gteq: '2023-01-01' }", required: false
    parameter :sort, type: :string, description: "Optional sort string, e.g. 'name asc'. (Maps to Ransack `s`)", required: false
    parameter :limit, type: :integer, description: "Optional limit on the number of records returned. Recommended for efficiency.", required: false
    parameter :aggregate, type: :string, description: "Perform an aggregation: 'count', 'sum', 'group_by'", required: false

    def initialize(assistant)
      super()
      @assistant = assistant
    end

    # NOTE: portfolio_company_ids is optional here — the LLM may legitimately call this
    # with only scope or query filters. Making it required caused ArgumentError before the
    # guard clause could return a clean error message back to the LLM.
    def execute(portfolio_company_ids: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil, **_kwargs)
      return { error: "At least one filter (portfolio_company_ids, scope, or query) must be provided for list_portfolio_kpis as the dataset is too large." }.to_json if portfolio_company_ids.blank? && scope.blank? && (query.blank? || query.values.all?(&:blank?)) && aggregate.blank?

      q = (query || {}).with_indifferent_access
      q[:aggregate_field] ||= aggregate_field if aggregate_field.present?
      q[:group_by] ||= group_by_field if group_by_field.present?

      CutList.text(@assistant.list_portfolio_kpis(portfolio_company_ids: portfolio_company_ids, scope: scope, query: q, sort: sort, limit: limit, aggregate: aggregate))
    end
  end

  # Tool to list fund ratios (performance metrics).
  class ListFundRatios < RubyLLM::Tool
    def name = "list_fund_ratios"

    description "List fund ratios (performance metrics), with optional Ransack filtering, ordering, and limiting. " \
                "Attributes: name, value, owner_type, owner_id, end_date, latest. " \
                "You can also filter by portfolio_company_id. " \
                "Ordering & Limiting: ALWAYS pass `sort` and `limit` for efficiency. Example: sort: 'end_date desc', limit: 10. (Maps to Ransack `s`)"
    parameter :portfolio_company_id, type: "integer", description: "The ID of the portfolio company", required: false
    parameter :aggregate_field, type: :string, description: "Field to perform sum or group_by on", required: false
    parameter :group_by_field, type: :string, description: "Field to group results by", required: false
    parameter :query, type: :object, description: "Ransack query hash, e.g. { name_eq: 'TVPI', latest_eq: true }", required: false
    parameter :sort, type: :string, description: "Optional sort string, e.g. 'end_date desc'. (Maps to Ransack `s`) ", required: false
    parameter :limit, type: :integer, description: "Optional limit on the number of records returned. Recommended for efficiency.", required: false
    parameter :aggregate, type: :string, description: "Perform an aggregation: 'count', 'sum', 'group_by'", required: false

    def initialize(assistant)
      super()
      @assistant = assistant
    end

    def execute(portfolio_company_id: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil, **_kwargs)
      return { error: "At least one filter (portfolio_company_id or query) must be provided for list_fund_ratios as the dataset is too large." }.to_json if portfolio_company_id.blank? && (query.blank? || query.values.all?(&:blank?)) && aggregate.blank?

      q = (query || {}).with_indifferent_access
      q[:aggregate_field] ||= aggregate_field if aggregate_field.present?
      q[:group_by] ||= group_by_field if group_by_field.present?

      CutList.text(@assistant.list_fund_ratios(portfolio_company_id: portfolio_company_id, query: q, sort: sort, limit: limit, aggregate: aggregate))
    end
  end

  # Tool to list documents.
  class ListDocuments < RubyLLM::Tool
    def name = "list_documents"

    description "List documents associated with a portfolio company. " \
                "Construct a query hash using available attributes and predicates. " \
                "Attributes: name, owner_tag, text, public_visibility, esign_status. " \
                "Predicates: _cont (contains), _eq (equals), _gt (greater than), _lt (less than), _gteq (>=), _lteq (<=). " \
                "Ordering & Limiting: ALWAYS pass `sort` and `limit` for efficiency, especially for 'top', 'latest', or 'largest' requests. Example: sort: 'created_at desc', limit: 10. (Maps to Ransack `s`)"
    parameter :portfolio_company_id, type: "integer", description: "The ID of the portfolio company", required: true
    parameter :scope, type: :string, description: "Filter by a predefined scope. Available scopes: 'approved', 'not_approved', 'template', 'not_template', 'sent_for_esign', 'not_sent_for_esign', 'signed', 'esign_status_completed', 'esign_status_failed', 'esign_status_requested'", required: false
    parameter :query, type: :object, description: "Ransack query hash, e.g. { name_cont: 'Agreement' }", required: false
    parameter :sort, type: :string, description: "Optional sort string, e.g. 'created_at desc'. (Maps to Ransack `s`) ", required: false
    parameter :limit, type: :integer, description: "Optional limit on the number of records returned. Recommended for efficiency.", required: false

    def initialize(assistant)
      super()
      @assistant = assistant
    end

    def execute(portfolio_company_id:, scope: nil, query: {}, sort: nil, limit: nil)
      CutList.text(@assistant.list_documents(portfolio_company_id: portfolio_company_id, scope: scope, query: query || {}, sort: sort, limit: limit))
    end
  end

  # Tool to get details for a specific document.
  class GetDocument < RubyLLM::Tool
    def name = "get_document"

    description "Get detailed information and full text content for a specific document by ID or name."
    parameter :document_id, type: "integer", description: "The ID of the document", required: false
    parameter :name, type: "string", description: "The name of the document (can be partial)", required: false

    def initialize(assistant)
      super()
      @assistant = assistant
    end

    def execute(document_id: nil, name: nil)
      @assistant.get_document(document_id: document_id, name: name).to_json
    end
  end

  # Tool to analyze one or more documents using RubyLLM.
  class AnalyzeDocument < RubyLLM::Tool
    def name = "analyze_document"

    description "Use this only to analyze documents and nothing else. Analyze one or more documents to answer specific questions or perform extraction. Requires document IDs or names and a natural language prompt."
    parameter :document_ids, type: "array", description: "List of document IDs to analyze", required: false
    parameter :document_names, type: "array", description: "List of document names (can be partial) to analyze", required: false
    parameter :prompt, type: "string", description: "Natural language instructions or question for the analysis", required: true

    def initialize(assistant)
      super()
      @assistant = assistant
    end

    def execute(prompt:, document_ids: [], document_names: [])
      @assistant.analyze_documents(prompt: prompt, document_ids: document_ids, document_names: document_names).to_json
    end
  end

  # Tool to get cap table for a portfolio company.
  class GetCapTable < RubyLLM::Tool
    def name = "get_cap_table"

    description "Get the cap table for a specific portfolio company. " \
                "Optionally filter by funding rounds and group by a specific field."
    parameter :portfolio_company_id, type: "integer", description: "The ID of the portfolio company", required: true
    parameter :funding_rounds, type: "array", description: "Optional list of funding rounds to filter by", required: false
    parameter :group_by_field, type: "string", description: "Field to group by (default: 'investor_name')", required: false

    def initialize(assistant)
      super()
      @assistant = assistant
    end

    def execute(portfolio_company_id:, funding_rounds: nil, group_by_field: :investor_name)
      @assistant.get_cap_table(
        portfolio_company_id: portfolio_company_id,
        funding_rounds: funding_rounds,
        group_by_field: group_by_field
      ).to_json
    end
  end

  # Tool to get investments in cap table across multiple portfolio companies.
  class GetInvestmentsInCapTable < RubyLLM::Tool
    def name = "get_investments_in_cap_table"

    description "Get detailed list of investments in cap table for one or more portfolio companies. " \
                "Construct a query hash using available attributes and predicates. " \
                "Attributes: investor_name, category, investment_type, funding_round, investment_date, quantity, amount_cents. " \
                "Predicates: _cont (contains), _eq (equals), _gt (greater than), _lt (less than), _gteq (>=), _lteq (<=). " \
                "Ordering & Limiting: ALWAYS pass `sort` and `limit` for efficiency. Examples: sort: 'investment_date desc', limit: 10."
    parameter :portfolio_company_ids, type: "array", description: "The IDs of the portfolio companies", required: true
    parameter :query, type: :object, description: "Ransack query hash", required: false
    parameter :sort, type: :string, description: "Optional sort string, e.g. 'investment_date desc'. (Maps to Ransack `s`)", required: false
    parameter :limit, type: :integer, description: "Optional limit on the number of records returned. Recommended for efficiency.", required: false

    def initialize(assistant)
      super()
      @assistant = assistant
    end

    def execute(portfolio_company_ids:, query: {}, sort: nil, limit: nil)
      CutList.text(@assistant.get_investments_in_cap_table(
        portfolio_company_ids: portfolio_company_ids,
        query: query || {},
        sort: sort,
        limit: limit
      ))
    end
  end

  # PlotChart for PortfolioAssistant.
  class PlotChart < BaseAssistantTools::PlotChart
    description "Generates an interactive Chart.js chart (HTML) from a dataset and a prompt describing the desired visualization. Use this when the user asks for a graph, plot, or chart."
    def name = "plot_chart"

    parameter :data, type: :string, description: "A JSON string of the data to be plotted.", required: true
    parameter :prompt, type: :string, description: "A natural language prompt describing what the chart should represent.", required: true
  end

  class PlotChartFromQuery < BaseAssistantTools::PlotChartFromQuery
    description "Generates an interactive Chart.js chart by fetching data directly from the database for portfolio companies. Use this for charts over large datasets (e.g. portfolio KPIs, valuations, investments across companies)."

    def name = "plot_chart_from_query"

    parameter :resource, type: :string, description: "The resource to fetch data from (e.g. 'portfolio_kpis', 'valuations', 'portfolio_investments').", required: true
    parameter :portfolio_company_ids, type: :array, description: "Required when resource is 'portfolio_kpis'. Array of portfolio company IDs.", required: false
    parameter :prompt, type: :string, description: "A natural language prompt describing what data to fetch and how to plot it.", required: true

    def execute(resource: nil, portfolio_company_ids: nil, query: {}, scope: nil, sort: nil, limit: nil, prompt: nil, **args)
      if resource == "portfolio_kpis"
        return "Error: portfolio_company_ids is required when resource is 'portfolio_kpis'." if portfolio_company_ids.blank?

        data_results = @assistant.data_manager.list_portfolio_kpis(
          portfolio_company_ids: portfolio_company_ids,
          query: query, scope: scope, sort: sort, limit: limit
        )

        return "No KPI data found for the given query." if data_results.blank?

        html = generate_chart_html(data_results.to_json, prompt)
        summary = "Successfully plotted KPI chart. Data points: #{data_results.size}. Sample: #{data_results.take(3).to_json}..."
        summary += " #{data_results.notice[:note]}" if data_results.is_a?(CutList)
        return "#{summary}\n\n#{html}"
      end

      super(resource: resource, query: query, scope: scope, sort: sort, limit: limit, prompt: prompt, **args)
    end
  end
end
