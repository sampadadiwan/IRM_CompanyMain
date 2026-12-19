# frozen_string_literal: true

# The pack for "compare revenue across my portfolio companies" (reviews design §3.6). Reads, as the user (McpToolBridge, so Pundit scopes and
# the KPI area gate apply):
#
#   list_portfolio_kpis   one standard KPI at a time (investor_kpi_mapping_standard_kpi_name), Actuals, the last 3 years, newest first;
#                         the same again with the budgets scope for the plan
#
# Companies name their KPIs their own way, so only the firm's STANDARD name is compared. Within one standard KPI the pack compares only what is
# comparable, and says who it left out and why:
#   - one period type (the one most companies report in; a yearly reporter is not set beside quarterly ones)
#   - one data type, denomination and currency (crores beside lakhs is never added or ranked; the stored figures are used, never converted again)
#   - the newest period: only a company that reported it is ranked. One that has not is "late", and one far behind is "stale"
# Growth is worked out here, never taken from the stored percentage_change (which reads 0% when there is no prior period).
#
# Rule ids are in "KPI business rules" of the reviews design.
class JarvisReviewPack::KpiComparison # rubocop:disable Style/ClassAndModuleChildren
  SECTIONS = ["Who is growing and who is shrinking", "Who has not reported", "Against plan and thresholds", "What could not be compared"].freeze
  DEFAULT_KPIS = ["Revenue", "EBITDA", "Gross margin"].freeze
  MAX_KPIS = 6
  # One period's length in days, for "how many periods behind" and for finding the same period last year
  PERIOD_DAYS = { "monthly" => 31, "quarterly" => 92, "half-yearly" => 183, "yearly" => 366, "year to date" => 366 }.freeze
  PERIOD_ORDER = PERIOD_DAYS.keys.freeze
  PERIOD_WORD = { "monthly" => "month", "quarterly" => "quarter", "half-yearly" => "half year", "yearly" => "year", "year to date" => "period" }.freeze
  # KpiReport#period is stored as "Month", "Quarter", "Half Year", "Year" or "YTD"
  PERIOD_NAMES = { "month" => "monthly", "monthly" => "monthly", "quarter" => "quarterly", "quarterly" => "quarterly", "half year" => "half-yearly",
                   "year" => "yearly", "yearly" => "yearly", "ytd" => "year to date" }.freeze
  # A company this many periods behind the newest report is "stale": high severity
  STALE_PERIODS = 2
  # A fall of at least this many percent (on the previous period or on a year ago) is "high"; any fall is "medium"
  SHARP_FALL = 20
  # An actual this far (percent) on the wrong side of its budget is off plan; twice as far is "high"
  OFF_PLAN = 10
  WINDOW_YEARS = 3
  READ_LIMIT = 500
  NAMED = 6

  # One reported figure. signature: [data_type, denomination, currency], the unit a figure is compared in
  Point = Struct.new(:company_id, :company, :as_of, :value, :period, :signature, :rag, :direction, :data_type, keyword_init: true)
  Measure = Struct.new(:point, :vs_previous, :vs_year, keyword_init: true)

  # @return [::Fund, nil]
  def self.visible_fund(user, id)
    number = Integer(id.to_s, exception: false)
    number && Pundit.policy_scope(user, ::Fund).find_by(id: number)
  end

  # @return [String, nil] nil only when a fund was named that the user cannot see
  def self.subject_for(user, id)
    return "KPI comparison across your portfolio companies" if id.to_i.zero?

    fund = visible_fund(user, id)
    fund && "KPI comparison across the portfolio companies of #{fund.name}"
  end

  # @param options [Hash] "kpis": the standard KPI names to compare (default Revenue, EBITDA, Gross margin where reported)
  def initialize(user:, id:, on_step: nil, options: {})
    @user = user
    @id = id.to_i.zero? ? nil : id
    @on_step = on_step
    @today = Time.zone.today
    @sheet = JarvisReviewPack::Sheet.new(@today)
    names = Array(options.to_h.stringify_keys["kpis"]).map { |name| name.to_s.squish }.compact_blank.uniq(&:downcase)
    @asked = names.any?
    @kpis = (@asked ? names : DEFAULT_KPIS).first(MAX_KPIS)
    @missing = []
  end

  # @return [JarvisReviewPack::Pack, nil]
  def build
    @fund = @id && self.class.visible_fund(@user, @id)
    return nil if @id && !@fund

    @tools = McpToolBridge.tools_for(user: @user, entity: @user.entity).index_by(&:name)
    return nil unless @tools["list_portfolio_kpis"]

    @companies = companies
    if @companies.empty?
      @sheet.flag("high", SECTIONS[3], "No portfolio companies were found#{" in #{@fund.name}" if @fund}, so there is nothing to compare.",
                  [@sheet.fact("Portfolio companies found", 0)])
    else
      @kpis.each { |kpi| compare(kpi) }
      none_found_flag
    end
    JarvisReviewPack::Pack.new(kind: "kpi_comparison", id: @id.to_i, subject: self.class.subject_for(@user, @id), as_of: @today, sections: SECTIONS,
                               facts: @sheet.facts, flags: @sheet.ordered_flags)
  end

  private

  def step(label) = @on_step&.call(label)

  # id => name, through the user's Pundit scope (the companies list_portfolio_companies gives them)
  def companies
    scope = Pundit.policy_scope(@user, Investor).portfolio_companies
    if @fund
      ids = Pundit.policy_scope(@user, PortfolioInvestment).where(fund_id: @fund.id).distinct.pluck(:portfolio_company_id)
      scope = scope.where(id: ids)
    end
    scope.pluck(:id, :investor_name).to_h
  end

  def read(**args)
    parsed = JSON.parse(@tools.fetch("list_portfolio_kpis").execute(**args).to_s)
    parsed.is_a?(Hash) && parsed["error"] ? nil : parsed
  rescue JSON::ParserError, KeyError
    nil
  end

  def query_for(kpi) = { investor_kpi_mapping_standard_kpi_name_eq: kpi, kpi_report_as_of_gteq: (@today - WINDOW_YEARS.years).iso8601 }

  # @return [Array(Array<Point>, Integer), nil] the points read and how many rows exist
  def points(kpi, scope)
    ids = @companies.keys
    counted = read(portfolio_company_ids: ids, scope: scope, query: query_for(kpi), aggregate: "count")
    listed = read(portfolio_company_ids: ids, scope: scope, query: query_for(kpi), sort: "kpi_report_as_of desc", limit: READ_LIMIT)
    return nil unless listed.is_a?(Array) && counted.is_a?(Hash)

    [listed.filter_map { |row| point_from(row) }, counted["count"].to_i]
  end

  def point_from(row)
    as_of = Date.iso8601(row["as_of_date"].to_s) rescue nil # rubocop:disable Style/RescueModifier
    return nil unless as_of && row["value"] && row["period"].present? && row["portfolio_company_id"]

    Point.new(company_id: row["portfolio_company_id"], company: row["portfolio_company"].to_s, as_of: as_of, value: row["value"].to_d,
              period: PERIOD_NAMES.fetch(row["period"].to_s.downcase.squish, row["period"].to_s.downcase), signature: [row["data_type"], row["denomination"], row["currency"]],
              rag: rag_of(row["rag_status"]), direction: row["rag_direction"], data_type: row["data_type"])
  end

  # The status is stored in a JSON column: "red", or a hash holding it
  def rag_of(status) = (status.is_a?(Hash) ? status["status"] : status).to_s.downcase.presence

  # ---- One standard KPI -------------------------------------------------------------------------------------------------------

  def compare(kpi)
    step("Reading #{kpi} for each company")
    result = points(kpi, "actuals")
    return @sheet.flag("high", SECTIONS[3], "#{kpi} could not be read, so it was not compared.", [@sheet.fact("#{kpi}: figures that could be read", 0)]) unless result

    rows, total = result
    return @missing << kpi if rows.empty?

    @kpi = kpi
    step("Comparing #{kpi}")
    left_out = settle(rows)
    return if @series.empty?

    @newest = @series.values.map { |list| list.last.as_of }.max
    @total_rows = total
    @read_rows = rows.size
    note_no_data(left_out)
    flags_for_kpi(left_out)
  end

  # Picks the one period type and unit the KPI is compared in, and the series of every company that matches.
  # @return [Array<Array>] [company id, why] for each company that does not match
  def settle(rows)
    by_company = rows.group_by(&:company_id)
    @period = by_company.values.flat_map { |list| list.map(&:period).uniq }.tally.max_by { |period, n| [n, -PERIOD_ORDER.index(period).to_i] }.first
    left_out = []
    series = {}
    by_company.each do |id, list|
      mine = list.select { |point| point.period == @period }
      mine.empty? ? left_out << [id, "reports #{@kpi} #{list.map(&:period).uniq.to_sentence}, not #{@period}"] : series[id] = mine.sort_by(&:as_of)
    end
    @signature = series.values.map { |list| list.last.signature }.tally.max_by { |signature, n| [n, signature.to_s] }&.first
    @currency = @signature&.last.presence
    # Only a company whose latest figure is in the pinned unit is compared, and only its history in that unit
    series.each do |id, list|
      left_out << [id, "reports #{@kpi} in #{unit_of(list.last.signature)}, not #{unit_of(@signature)}"] unless list.last.signature == @signature
    end
    @series = series.select { |_id, list| list.last.signature == @signature }.transform_values { |list| list.select { |point| point.signature == @signature } }
    left_out.reject { |id, _| @series.key?(id) }
  end

  def unit_of(signature)
    type, denomination, currency = signature
    [currency.presence, denomination.presence, ("percent" if type == "percentage"), ("plain numbers" if type == "numeric")].compact.join(" ").presence || "an unknown unit"
  end

  def unit_label = unit_of(@signature)

  def word = PERIOD_WORD.fetch(@period, "period")

  def period_days = PERIOD_DAYS.fetch(@period, 92)

  # How many whole periods a company's latest report is behind the newest one
  def periods_behind(point) = ((@newest - point.as_of).to_f / period_days).round

  # Companies in scope that have no figure at all for this KPI
  def note_no_data(left_out)
    reported = @series.keys + left_out.map(&:first)
    (@companies.keys - reported).each { |id| left_out << [id, "has no #{@kpi} figure in the period read"] }
  end

  def flags_for_kpi(left_out)
    note_capped
    current = @series.select { |_id, list| list.last.as_of == @newest }
    late = @series.reject { |_id, list| list.last.as_of == @newest }
    @measures = current.transform_values { |list| measure(list) }
    @latest_fact = @sheet.fact("#{@kpi}: newest #{word} reported", @newest.iso8601, unit: "date")
    @compared_fact = @sheet.fact("#{@kpi}: companies compared (reported the newest #{word})", @measures.size)
    @in_scope_fact = @sheet.fact("#{@kpi}: portfolio companies in scope", @companies.size)
    growth_flags
    late_flags(late)
    plan_flags(current)
    threshold_flags(current)
    left_out_flag(left_out)
  end

  def note_capped
    return unless @total_rows > @read_rows

    @sheet.flag("low", SECTIONS[3], "Only the newest #{@read_rows} of #{@total_rows} #{@kpi} figures were read; older history is not in this comparison.",
                [@sheet.fact("#{@kpi}: figures read", @read_rows), @sheet.fact("#{@kpi}: figures held", @total_rows)])
  end

  def measure(list)
    latest = list.last
    previous = list[-2]
    year = list.find { |point| (point.as_of - (latest.as_of << 12)).abs <= period_days / 3 }
    Measure.new(point: latest, vs_previous: change(latest, previous), vs_year: change(latest, year))
  end

  # Money or plain number: percent change. A percentage KPI: change in percentage points. nil when there is nothing to compare against
  # (or the base is zero, which has no percent change)
  def change(latest, base)
    return nil unless base
    return (latest.value - base.value).round(1).to_f if latest.data_type == "percentage"
    return nil if base.value.zero?

    ((latest.value - base.value) / base.value.abs * 100).round(1).to_f
  end

  def change_unit = @signature[0] == "percentage" ? "percentage points" : "percent"

  def name_of(id, point) = @companies[id] || point.company

  def value_fact(name, point, what = "latest") = @sheet.fact("#{name}: #{@kpi} #{what} (#{unit_label})", point.value.round(2).to_f, unit: "count", currency: @currency)

  # A change is a magnitude with its direction in words ("rise"/"fall", "up"/"down"): a figure in a sentence is checked as written, and a
  # minus sign is not a figure. A percentage KPI moves in points, so its facts say so.
  def change_fact(name, label, delta)
    @sheet.fact("#{name}: #{@kpi} #{delta.negative? ? 'fall' : 'rise'} #{label}#{' (percentage points)' if @signature[0] == 'percentage'}", delta.abs, unit: "percent")
  end

  def moved(delta) = "#{delta.negative? ? 'down' : 'up'} #{delta.abs} #{change_unit}"

  # Adds "and N others" when a list is longer than the names given
  def others(list, what, facts)
    return "" unless list.size > NAMED

    facts << @sheet.fact("#{@kpi}: #{what} (not named)", list.size - NAMED)
    " And #{list.size - NAMED} others."
  end

  # ---- Who is growing and who is shrinking ----------------------------------------------------------------------------------

  def growth_flags
    ranked = @measures.filter_map { |id, m| [name_of(id, m.point), m] if m.vs_previous }
    return no_history_flag if ranked.empty?

    ranked.sort_by! { |_name, m| -m.vs_previous }
    grew = ranked.select { |_name, m| m.vs_previous.positive? }
    fell = ranked.select { |_name, m| m.vs_previous.negative? }.reverse
    grew_flag(grew, ranked.size)
    fell_flag(fell, ranked.size)
    year_flag(@measures.filter_map { |id, m| [name_of(id, m.point), m] if m.vs_year })
  end

  def grew_flag(grew, of)
    return if grew.empty?

    facts = [@sheet.fact("#{@kpi}: companies that grew on the previous #{word}", grew.size), @sheet.fact("#{@kpi}: companies with a previous #{word} to compare", of), @latest_fact]
    text = "#{@kpi}: #{grew.size} of #{of} companies grew on the previous #{word}. Fastest:"
    text += grew.first(3).map do |name, m|
      facts << value_fact(name, m.point)
      facts << change_fact(name, "change on the previous #{word}", m.vs_previous)
      " #{name} #{moved(m.vs_previous)} (latest #{m.point.value.round(2).to_f})"
    end.join(";") + "."
    @sheet.flag("low", SECTIONS[0], text, facts)
  end

  def fell_flag(fell, of)
    return if fell.empty?

    facts = [@sheet.fact("#{@kpi}: companies that fell on the previous #{word}", fell.size), @sheet.fact("#{@kpi}: companies with a previous #{word} to compare", of), @latest_fact]
    text = "#{@kpi}: #{fell.size} of #{of} companies fell on the previous #{word}."
    text += fell.first(NAMED).map do |name, m|
      facts << value_fact(name, m.point)
      facts << change_fact(name, "change on the previous #{word}", m.vs_previous)
      " #{name} #{moved(m.vs_previous)} (latest #{m.point.value.round(2).to_f})"
    end.join(";") + "."
    text += others(fell, "other companies that fell", facts)
    @sheet.flag(fell.first.last.vs_previous <= -SHARP_FALL ? "high" : "medium", SECTIONS[0], text, facts)
  end

  # Against the same period last year, for the companies that have it
  def year_flag(list)
    return if list.empty?

    down = list.select { |_name, m| m.vs_year.negative? }.sort_by { |_name, m| m.vs_year }
    facts = [@sheet.fact("#{@kpi}: companies with the same #{word} last year to compare", list.size), @sheet.fact("#{@kpi}: companies lower than a year ago", down.size), @latest_fact]
    text = "#{@kpi}, against the same #{word} last year: #{down.size} of #{list.size} companies are lower."
    text += down.first(NAMED).map do |name, m|
      facts << change_fact(name, "change on the same #{word} last year", m.vs_year)
      " #{name} #{moved(m.vs_year)}"
    end.join(";").then { |names| names.empty? ? "" : "#{names}." }
    text += others(down, "other companies lower than a year ago", facts)
    best = list.max_by { |_name, m| m.vs_year }
    if best.last.vs_year.positive?
      facts << change_fact(best.first, "change on the same #{word} last year", best.last.vs_year)
      text += " Strongest on last year: #{best.first} (#{moved(best.last.vs_year)})."
    end
    severity = if down.empty?
                 "low"
               else
                 (down.first.last.vs_year <= -SHARP_FALL ? "high" : "medium")
               end
    @sheet.flag(severity, SECTIONS[0], text, facts)
  end

  def no_history_flag
    @sheet.flag("low", SECTIONS[3], "#{@kpi}: no company that reported the newest #{word} has an earlier #{word} in the same unit, so no growth can be worked out.",
                [@compared_fact, @latest_fact])
  end

  # ---- Who has not reported -------------------------------------------------------------------------------------------------

  def late_flags(late)
    return if late.empty?

    rows = late.map { |id, list| [name_of(id, list.last), list.last, periods_behind(list.last)] }.sort_by { |_name, _point, behind| -behind }
    facts = [@sheet.fact("#{@kpi}: companies that have not reported the newest #{word}", late.size), @latest_fact, @in_scope_fact]
    text = "#{late.size} of #{@companies.size} companies have not reported #{@kpi} for the newest #{word} (#{@newest.iso8601})."
    text += rows.first(NAMED).map do |name, point, behind|
      facts << @sheet.fact("#{name}: #{@kpi} last reported", point.as_of.iso8601, unit: "date")
      facts << @sheet.fact("#{name}: #{word}s behind", behind)
      " #{name} last reported #{point.as_of.iso8601}, #{behind} #{word.pluralize(behind)} behind"
    end.join(";") + "."
    text += others(rows, "other late companies", facts)
    @sheet.flag(rows.first[2] >= STALE_PERIODS ? "high" : "medium", SECTIONS[1], text, facts)
  end

  # ---- Against plan and thresholds ------------------------------------------------------------------------------------------

  # Budget against actual, only where both exist for the same company and date, in the same unit
  def plan_flags(current)
    step("Reading #{@kpi} budgets")
    budget_by = points(@kpi, "budgets")&.first.to_a.select { |p| p.period == @period && p.signature == @signature }.group_by(&:company_id)
    compared = 0
    off = []
    current.each do |id, list|
      latest = list.last
      plan = budget_by[id].to_a.find { |point| point.as_of == latest.as_of }
      next if plan.nil? || plan.value.zero?

      compared += 1
      variance = ((latest.value - plan.value) / plan.value.abs * 100).round(1).to_f
      adverse = latest.direction == "lower_is_better" ? variance : -variance
      off << [name_of(id, latest), latest, plan, variance] if adverse >= OFF_PLAN
    end
    return if compared.zero?

    facts = [@sheet.fact("#{@kpi}: companies with both a budget and an actual for the newest #{word}", compared), @latest_fact,
             @sheet.fact("Percent from budget that counts as off plan", OFF_PLAN, unit: "percent")]
    return @sheet.flag("low", SECTIONS[2], "#{@kpi}: all #{compared} companies with a budget for the newest #{word} are within #{OFF_PLAN} percent of it.", facts) if off.empty?

    off.sort_by! { |row| -row[3].abs }
    facts << @sheet.fact("#{@kpi}: companies off plan", off.size)
    text = "#{@kpi}: #{off.size} of #{compared} companies with a budget are more than #{OFF_PLAN} percent on the wrong side of it."
    text += off.first(NAMED).map do |name, actual, plan, variance|
      facts += [value_fact(name, actual, "actual"), value_fact(name, plan, "budget"), @sheet.fact("#{name}: #{@kpi} actual #{variance.negative? ? 'below' : 'above'} budget", variance.abs, unit: "percent")]
      " #{name} actual #{actual.value.round(2).to_f} against budget #{plan.value.round(2).to_f} (#{variance.abs} percent #{variance.negative? ? 'below' : 'above'})"
    end.join(";") + "."
    text += others(off, "other companies off plan", facts)
    @sheet.flag(off.first[3].abs >= OFF_PLAN * 2 ? "high" : "medium", SECTIONS[2], text, facts)
  end

  # The firm's own RAG rule on the newest figure: red is beyond its red threshold, amber in between
  def threshold_flags(current)
    %w[red amber].each do |colour|
      set = current.select { |_id, list| list.last.rag == colour }
      next if set.empty?

      facts = [@sheet.fact("#{@kpi}: companies with a #{colour} status", set.size), @compared_fact]
      text = "#{@kpi}: #{set.size} of #{current.size} companies are #{colour} on the firm's own threshold for the newest #{word}."
      text += set.first(NAMED).map do |id, list|
        name = name_of(id, list.last)
        facts << value_fact(name, list.last)
        " #{name} (#{list.last.value.round(2).to_f})"
      end.join(";") + "."
      text += others(set.to_a, "other #{colour} companies", facts)
      @sheet.flag(colour == "red" ? "high" : "low", SECTIONS[2], text, facts)
    end
  end

  # ---- What could not be compared -------------------------------------------------------------------------------------------

  def left_out_flag(left_out)
    return if left_out.empty?

    facts = [@sheet.fact("#{@kpi}: companies left out of the comparison", left_out.size), @in_scope_fact]
    text = "#{@kpi}: #{left_out.size} of #{@companies.size} companies were left out of the comparison."
    text += left_out.first(NAMED).map { |id, why| " #{@companies[id] || "Company #{id}"} #{why}" }.join(";") + "."
    text += others(left_out, "other companies left out", facts)
    @sheet.flag("low", SECTIONS[3], text, facts)
  end

  # KPIs nobody reports: said when the user named them, and always when nothing at all was found
  def none_found_flag
    return if @missing.empty? || (!@asked && @missing.size < @kpis.size)

    @sheet.flag("medium", SECTIONS[3], "No portfolio company has #{@missing.to_sentence} reported under that standard KPI name in the period read.",
                [@sheet.fact("Standard KPIs with no figures", @missing.size)])
  end
end
