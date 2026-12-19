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
# What the CFO review changed (rule ids in "KPI business rules"): approved rows only; one point per company and date (duplicates flagged);
# the read window is the newest period plus 13 months, read per company when one read would be capped; "late" is against the newest date
# any company reported (never after today) with a tolerance, and against today with a grace period; companies that never reported are
# said so; a percentage KPI moves in points; a change across a sign flip has no percent; direction comes from the firm's rag_direction and
# is said to be unknown when it is not set; converted figures say how much of the change is exchange rate; unknown-currency figures are
# kept apart; auto-cumulated rows are not reported figures; a jump of 10 times or more inside one company is a possible keying error;
# companies that are no longer held are not compared.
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
  # A move of at least this many percent (or percentage points) on the wrong side is "high"; any such move is "medium"
  SHARP_FALL = 20
  # An actual this far (percent, or percentage points for a percentage KPI) from its budget is off plan; twice as far is "high"
  OFF_PLAN = 10
  OFF_PLAN_POINTS = 5
  # Days after a period ends that a report is still on time
  GRACE_DAYS = 45
  # The history read is the newest period plus this many months: enough for "the same period last year"
  WINDOW_MONTHS = 13
  READ_LIMIT = 500
  PER_COMPANY_LIMIT = 30
  MAX_COMPANY_READS = 60
  # A latest figure 10 times (or a tenth of) the one before it, inside one company, is more likely a keying error (lakhs for crores)
  JUMP = 10
  # A base smaller than this share of the median figure is too small to rank a growth rate on
  MATERIAL_SHARE = 0.01
  NAMED = 6

  # One reported figure. signature: [data_type, denomination, currency], the unit a figure is compared in
  Point = Struct.new(:id, :company_id, :company, :as_of, :value, :period, :signature, :rag, :direction, :data_type, :original_value, :original_currency,
                     :red, :green, :comparator, :doubtful, keyword_init: true)
  # value: percent (or percentage points); flip: :loss or :profit when the sign changed (no percent then); jump: a 10x move; small: base too small
  Change = Struct.new(:value, :flip, :jump, :small, :base, keyword_init: true)
  Measure = Struct.new(:point, :previous, :vs_previous, :vs_year, keyword_init: true)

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
      not_held_flag
      @kpis.each { |kpi| compare(kpi) }
      none_found_flag
    end
    JarvisReviewPack::Pack.new(kind: "kpi_comparison", id: @id.to_i, subject: self.class.subject_for(@user, @id), as_of: @today, sections: SECTIONS,
                               facts: @sheet.facts, flags: @sheet.ordered_flags)
  end

  private

  def step(label) = @on_step&.call(label)

  # id => name, through the user's Pundit scope (the companies list_portfolio_companies gives them). A company whose holdings are all
  # exited, written off or converted is not compared; one with no holding record at all is (nothing says it is gone).
  def companies
    scope = Pundit.policy_scope(@user, Investor).portfolio_companies
    if @fund
      ids = Pundit.policy_scope(@user, PortfolioInvestment).where(fund_id: @fund.id).distinct.pluck(:portfolio_company_id)
      scope = scope.where(id: ids)
    end
    all = scope.pluck(:id, :investor_name).to_h
    gone = no_longer_held(all.keys)
    @not_held = all.slice(*gone).values
    all.except(*gone)
  end

  def no_longer_held(ids)
    holdings = Pundit.policy_scope(@user, AggregatePortfolioInvestment).where(portfolio_company_id: ids)
    holdings = holdings.where(fund_id: @fund.id) if @fund
    holdings.group(:portfolio_company_id).pluck(:portfolio_company_id, Arel.sql("MAX(aggregate_portfolio_investments.quantity)"))
            .select { |_id, most| most.to_d <= 0 }.map(&:first)
  end

  def not_held_flag
    return if @not_held.blank?

    @sheet.flag("low", SECTIONS[3], "#{@not_held.size} portfolio #{'company'.pluralize(@not_held.size)} no longer held (exited, written off or converted) not compared: " \
                                    "#{@not_held.first(NAMED).to_sentence}.",
                [@sheet.fact("Portfolio companies no longer held, not compared", @not_held.size)])
  end

  def read(**args)
    parsed = JSON.parse(@tools.fetch("list_portfolio_kpis").execute(**args).to_s)
    parsed.is_a?(Hash) && parsed["error"] ? nil : parsed
  rescue JSON::ParserError, KeyError
    nil
  end

  # Approved figures only: one still waiting for review is not a reported figure
  def query_for(kpi, from: nil, to: nil)
    query = { investor_kpi_mapping_standard_kpi_name_eq: kpi, status_eq: "approved" }
    query[:kpi_report_as_of_gteq] = from.iso8601 if from
    query[:kpi_report_as_of_lteq] = to.iso8601 if to
    query
  end

  def date_of(row) = Date.iso8601(row["as_of_date"].to_s) rescue nil # rubocop:disable Style/RescueModifier

  # The newest approved date any company reported, never after today. :error when the read failed, nil when nobody reported
  def newest_reported(kpi)
    rows = read(portfolio_company_ids: @companies.keys, scope: "actuals", query: query_for(kpi, to: @today), sort: "kpi_report_as_of desc", limit: 1)
    return :error unless rows.is_a?(Array)

    rows.filter_map { |row| date_of(row) }.first
  end

  # Approved figures dated after today: a typo or a future plan, never the newest period
  def future_count(kpi)
    counted = read(portfolio_company_ids: @companies.keys, scope: "actuals", query: query_for(kpi).merge(kpi_report_as_of_gt: @today.iso8601), aggregate: "count")
    counted.is_a?(Hash) ? counted["count"].to_i : 0
  end

  # @return [Array(Array<Hash>, Integer), nil] the rows read and how many exist in the window
  def window_rows(kpi, newest)
    query = query_for(kpi, from: newest.advance(months: -WINDOW_MONTHS), to: newest)
    ids = @companies.keys
    counted = read(portfolio_company_ids: ids, scope: "actuals", query: query, aggregate: "count")
    return nil unless counted.is_a?(Hash)

    total = counted["count"].to_i
    return [[], 0] if total.zero?

    listed = read(portfolio_company_ids: ids, scope: "actuals", query: query, sort: "kpi_report_as_of desc", limit: READ_LIMIT)
    return nil unless listed.is_a?(Array)
    return [listed, total] if total <= READ_LIMIT

    # One read would cut the oldest rows (the year-ago comparison, and all of a late company): read each company on its own
    each = ids.first(MAX_COMPANY_READS).flat_map do |company_id|
      read(portfolio_company_ids: [company_id], scope: "actuals", query: query, sort: "kpi_report_as_of desc", limit: PER_COMPANY_LIMIT).to_a
    end
    [each, total]
  end

  # The last approved figure a company ever reported (before today), for those with nothing in the window
  def last_reported(kpi, company_id)
    rows = read(portfolio_company_ids: [company_id], scope: "actuals", query: query_for(kpi, to: @today), sort: "kpi_report_as_of desc", limit: 1)
    rows.is_a?(Array) ? [true, rows.filter_map { |row| date_of(row) }.first] : [false, nil]
  end

  def point_from(row)
    as_of = date_of(row)
    return nil unless as_of && row["value"] && row["period"].present? && row["portfolio_company_id"]

    Point.new(id: row["id"].to_i, company_id: row["portfolio_company_id"], company: row["portfolio_company"].to_s, as_of: as_of, value: row["value"].to_d,
              period: PERIOD_NAMES.fetch(row["period"].to_s.downcase.squish, row["period"].to_s.downcase), signature: [row["data_type"], row["denomination"], row["currency"]],
              rag: rag_of(row["rag_status"]), direction: row["rag_direction"], data_type: row["data_type"],
              original_value: row["original_value"]&.to_d, original_currency: row["original_currency"].presence,
              red: row["rag_red_threshold"]&.to_d, green: row["rag_green_threshold"]&.to_d, comparator: row["rag_comparator_tag"].presence,
              doubtful: row["unit_doubtful"] == true)
  end

  # The status is stored in a JSON column: "red", or a hash holding it
  def rag_of(status) = (status.is_a?(Hash) ? status["status"] : status).to_s.downcase.presence

  # Rows to points: approved only (the query asks for it; a row that says otherwise is dropped), auto-cumulated rows dropped (a quarter
  # built from one or two months is not a reported figure), and one point per company, date and period (the latest entered wins)
  def points_from(rows)
    @auto_dropped = 0
    @duplicates = []
    kept = rows.select { |row| row["status"].blank? || row["status"] == "approved" }.reject do |row|
      row["entry_source"] == Kpi::AUTO_CUMULATION_SOURCE && (@auto_dropped += 1)
    end
    kept.filter_map { |row| point_from(row) }.group_by { |point| [point.company_id, point.as_of, point.period] }.map do |_key, same|
      @duplicates << same if same.size > 1
      same.max_by(&:id)
    end
  end

  # ---- One standard KPI -------------------------------------------------------------------------------------------------------

  def compare(kpi)
    step("Reading #{kpi} for each company")
    newest = newest_reported(kpi)
    return @sheet.flag("high", SECTIONS[3], "#{kpi} could not be read, so it was not compared.", [@sheet.fact("#{kpi}: figures that could be read", 0)]) if newest == :error
    return @missing << kpi unless newest

    result = window_rows(kpi, newest)
    return @sheet.flag("high", SECTIONS[3], "#{kpi} could not be read, so it was not compared.", [@sheet.fact("#{kpi}: figures that could be read", 0)]) unless result

    rows, total = result
    @kpi = kpi
    step("Comparing #{kpi}")
    points = points_from(rows)
    left_out = settle(points)
    return if @series.empty?

    @newest = @series.values.map { |list| list.last.as_of }.max
    @total_rows = total
    @read_rows = rows.size
    find_unreported(left_out)
    flags_for_kpi(left_out, kpi)
  end

  # Picks the one period type and unit the KPI is compared in, and the series of every company that matches.
  # @return [Array<Array>] [company id, why] for each company that does not match
  def settle(rows)
    by_company = rows.group_by(&:company_id)
    @series = {}
    return [] if by_company.empty?

    @period = by_company.values.flat_map { |list| list.map(&:period).uniq }.tally.max_by { |period, n| [n, -PERIOD_ORDER.index(period).to_i] }.first
    left_out = []
    series = {}
    by_company.each do |id, list|
      mine = list.select { |point| point.period == @period }
      mine.empty? ? left_out << [id, "reports #{@kpi} #{list.map(&:period).uniq.to_sentence}, not #{@period}"] : series[id] = mine.sort_by(&:as_of)
    end
    return left_out if series.empty?

    # A money figure of unknown currency is never ranked beside a known one: pin the unit among those whose currency is known
    signatures = series.values.map { |list| list.last.signature }
    known = signatures.reject { |type, _denomination, currency| type == "money" && currency.blank? }
    @signature = (known.presence || signatures).tally.max_by { |signature, n| [n, signature.to_s] }.first
    @currency = @signature.last.presence
    series.each do |id, list|
      left_out << [id, "reports #{@kpi} in #{unit_of(list.last.signature)}, not #{unit_of(@signature)}"] unless list.last.signature == @signature
    end
    @series = series.select { |_id, list| list.last.signature == @signature }.transform_values { |list| list.select { |point| point.signature == @signature } }
    left_out.reject { |id, _| @series.key?(id) }
  end

  def unit_of(signature)
    type, denomination, currency = signature
    return "#{denomination.presence} of unknown currency".strip if type == "money" && currency.blank?

    [currency.presence, denomination.presence, ("percent" if type == "percentage"), ("plain numbers" if type == "numeric")].compact.join(" ").presence || "an unknown unit"
  end

  def unit_label = @signature.first == "money" && @currency.blank? ? "unknown currency, #{@signature[1]}" : unit_of(@signature)

  def word = PERIOD_WORD.fetch(@period, "period")

  def period_days = PERIOD_DAYS.fetch(@period, 92)

  # How many whole periods a report dated `date` is behind the newest one
  def periods_behind(date) = ((@newest - date).to_f / period_days).round

  # One period's length in days is divided by 3: a report dated a few days off the quarter end is still the newest period
  def tolerance = period_days / 3

  # Companies with nothing in the window: either they reported long ago (said with the date) or never reported an approved figure
  def find_unreported(left_out)
    @stale = {}
    @never = []
    @unread = []
    reported = @series.keys + left_out.map(&:first)
    (@companies.keys - reported).first(MAX_COMPANY_READS).each do |id|
      ok, date = last_reported(@kpi, id)
      if !ok then @unread << id
      elsif date then @stale[id] = date
      else @never << id
      end
    end
  end

  def flags_for_kpi(left_out, kpi)
    note_capped
    note_future(kpi)
    medians = @series.values.map { |list| list.last.value.abs }.sort
    @floor = medians[medians.size / 2].to_d * MATERIAL_SHARE
    @direction = @series.values.filter_map { |list| list.last.direction.presence }.uniq.then { |dirs| dirs.first if dirs.size == 1 }
    current = @series.select { |_id, list| list.last.as_of >= @newest - tolerance }
    late = @series.reject { |id, _list| current.key?(id) }
    @measures = current.transform_values { |list| measure(list) }
    @latest_fact = @sheet.fact("#{@kpi}: newest #{word} reported", @newest.iso8601, unit: "date")
    @compared_fact = @sheet.fact("#{@kpi}: companies compared (reported the newest #{word})", @measures.size)
    @in_scope_fact = @sheet.fact("#{@kpi}: portfolio companies in scope", @companies.size)
    growth_flags
    exception_flags
    fx_flag
    late_flags(late)
    overdue_flag
    unread_flag
    plan_flags(current)
    threshold_flags(current)
    quality_flags
    left_out_flag(left_out)
    unit_doubt_flag
  end

  # One data issue for the KPI: the companies whose figures are impossible in their recorded unit, so they can be corrected
  def unit_doubt_flag
    ids = @series.select { |_id, list| list.any?(&:doubtful) }.keys
    return if ids.empty?

    facts = [@sheet.fact("#{@kpi}: companies whose figures look wrong in their recorded unit", ids.size), @in_scope_fact]
    shown = ids.first(NAMED).map { |id| name_of(id, @series[id].last) }
    names = ids.size > NAMED ? shown.join(", ") : shown.to_sentence
    text = "#{@kpi}: #{ids.size} of #{@companies.size} companies have figures that are impossible in their recorded unit " \
           "(most likely entered in rupees under a KPI set to crores): #{names}."
    text += others(ids, "other companies with figures in the wrong unit", facts)
    @sheet.flag("high", SECTIONS[3], "#{text} Their figures are not quoted until the unit is corrected; their percent changes still hold.", facts)
  end

  # Only said when companies were actually cut: the per-company read normally keeps every company's newest rows
  def note_capped
    return unless @total_rows > @read_rows

    @sheet.flag("medium", SECTIONS[3], "Only #{@read_rows} of #{@total_rows} #{@kpi} figures in the window were read (the first #{MAX_COMPANY_READS} companies, the newest " \
                                       "#{PER_COMPANY_LIMIT} figures each); the rest are not in this comparison.",
                [@sheet.fact("#{@kpi}: figures read", @read_rows), @sheet.fact("#{@kpi}: figures held in the window", @total_rows)])
  end

  def note_future(kpi)
    future = future_count(kpi)
    return if future.zero?

    @sheet.flag("low", SECTIONS[3], "#{future} approved #{kpi} figures dated after today were ignored (a plan or a mistyped date); the newest period is the newest one on or before today.",
                [@sheet.fact("#{kpi}: approved figures dated after today", future)])
  end

  def measure(list)
    latest = list.last
    previous = list[-2]
    year = list.find { |point| (point.as_of - (latest.as_of << 12)).abs <= period_days / 3 }
    Measure.new(point: latest, previous: previous, vs_previous: change(latest, previous), vs_year: change(latest, year))
  end

  # Money or plain number: percent change. A percentage KPI: change in percentage points. nil when there is nothing to compare against.
  # No percent across a sign flip, from a zero or immaterial base, or across a jump of 10 times or more (those are said, not ranked).
  def change(latest, base)
    return nil unless base
    return Change.new(value: (latest.value - base.value).round(1).to_f, base: base) if latest.data_type == "percentage"
    return nil if base.value.zero?
    return Change.new(flip: latest.value.negative? ? :loss : :profit, base: base) if (latest.value * base.value).negative?
    return Change.new(small: true, base: base) if base.value.abs < @floor

    ratio = latest.value / base.value
    return Change.new(jump: true, base: base) if ratio >= JUMP || ratio <= 1.0 / JUMP

    Change.new(value: ((latest.value - base.value) / base.value.abs * 100).round(1).to_f, base: base)
  end

  def change_unit = @signature[0] == "percentage" ? "percentage points" : "percent"

  def name_of(id, point) = @companies[id] || point.company

  def num(value) = value.round(2).to_f

  # A figure impossible in its recorded unit (PortfolioAssistantDataManager#kpi_unit_doubtful?: rupees keyed under a KPI set to crores) is
  # never quoted (owner, Dec 19, 2026: "286,356,851.0 crores" in the review, and Jarvis said Kirana's revenue aloud ten times too big).
  # Its percent changes still stand, as both periods carry the same slip; unit_doubt_flag says once which companies to correct.
  def value_fact(name, point, what = "latest")
    return @sheet.fact("#{name}: #{@kpi} #{what}", "not quoted, its unit looks wrong in the records", unit: "text") if point.doubtful

    @sheet.fact("#{name}: #{@kpi} #{what} (#{unit_label})", num(point.value), unit: "number", currency: @currency)
  end

  def earlier_fact(name, base, label)
    return @sheet.fact("#{name}: #{@kpi} earlier figure", "not quoted, its unit looks wrong in the records", unit: "text") if base.doubtful

    @sheet.fact("#{name}: #{@kpi} earlier figure (#{label})", num(base.value.abs), unit: "number", currency: @currency)
  end

  # " (latest 12.5)", or nothing for a figure that is not quoted
  def latest_note(point) = point.doubtful ? "" : " (latest #{num(point.value)})"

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

  # Whether a move is bad depends on the firm's own rule for the KPI. :rise or :fall is the adverse side; nil when the rule is not set.
  def adverse_side
    { "higher_is_better" => :fall, "lower_is_better" => :rise }[@direction]
  end

  # low for a benign move, medium for an adverse one, high for a sharp adverse one. With no direction set nothing is judged adverse: a
  # fall is medium at most and a rise is low.
  def severity_for(side, magnitude)
    return side == :fall ? "medium" : "low" if adverse_side.nil?
    return "low" unless adverse_side == side

    magnitude >= SHARP_FALL ? "high" : "medium"
  end

  def direction_note
    return "" if adverse_side

    " Whether higher or lower is better is not set for #{@kpi} in the firm's rule, so these moves are not judged good or bad."
  end

  # ---- Who is growing and who is shrinking ----------------------------------------------------------------------------------

  def growth_flags
    ranked = @measures.filter_map { |id, m| [name_of(id, m.point), m] if m.vs_previous&.value }
    return no_history_flag if ranked.empty? && @measures.values.none?(&:vs_previous)

    ranked.sort_by! { |_name, m| -m.vs_previous.value }
    grew = ranked.select { |_name, m| m.vs_previous.value.positive? }
    fell = ranked.select { |_name, m| m.vs_previous.value.negative? }.reverse
    grew_flag(grew, ranked.size)
    fell_flag(fell, ranked.size)
    year_flag(@measures.filter_map { |id, m| [name_of(id, m.point), m] if m.vs_year&.value })
  end

  def grew_flag(grew, of)
    return if grew.empty?

    facts = [@sheet.fact("#{@kpi}: companies that grew on the previous #{word}", grew.size), @sheet.fact("#{@kpi}: companies with a previous #{word} to compare", of), @latest_fact]
    text = "#{@kpi}: #{grew.size} of #{of} companies grew on the previous #{word}. Fastest:"
    text += grew.first(3).map do |name, m|
      facts << value_fact(name, m.point)
      facts << change_fact(name, "change on the previous #{word}", m.vs_previous.value)
      " #{name} #{moved(m.vs_previous.value)}#{latest_note(m.point)}"
    end.join(";") + "."
    @sheet.flag(severity_for(:rise, grew.first.last.vs_previous.value), SECTIONS[0], text + direction_note, facts)
  end

  def fell_flag(fell, of)
    return if fell.empty?

    facts = [@sheet.fact("#{@kpi}: companies that fell on the previous #{word}", fell.size), @sheet.fact("#{@kpi}: companies with a previous #{word} to compare", of), @latest_fact]
    text = "#{@kpi}: #{fell.size} of #{of} companies fell on the previous #{word}."
    text += fell.first(NAMED).map do |name, m|
      facts << value_fact(name, m.point)
      facts << change_fact(name, "change on the previous #{word}", m.vs_previous.value)
      " #{name} #{moved(m.vs_previous.value)}#{latest_note(m.point)}"
    end.join(";") + "."
    text += others(fell, "other companies that fell", facts)
    @sheet.flag(severity_for(:fall, fell.first.last.vs_previous.value.abs), SECTIONS[0], text + direction_note, facts)
  end

  # Against the same period last year, for the companies that have it
  def year_flag(list)
    return if list.empty?

    down = list.select { |_name, m| m.vs_year.value.negative? }.sort_by { |_name, m| m.vs_year.value }
    facts = [@sheet.fact("#{@kpi}: companies with the same #{word} last year to compare", list.size), @sheet.fact("#{@kpi}: companies lower than a year ago", down.size), @latest_fact]
    text = "#{@kpi}, against the same #{word} last year: #{down.size} of #{list.size} companies are lower."
    text += down.first(NAMED).map do |name, m|
      facts << change_fact(name, "change on the same #{word} last year", m.vs_year.value)
      " #{name} #{moved(m.vs_year.value)}"
    end.join(";").then { |names| names.empty? ? "" : "#{names}." }
    text += others(down, "other companies lower than a year ago", facts)
    best = list.max_by { |_name, m| m.vs_year.value }
    if best.last.vs_year.value.positive?
      facts << change_fact(best.first, "change on the same #{word} last year", best.last.vs_year.value)
      text += " Strongest on last year: #{best.first} (#{moved(best.last.vs_year.value)})."
    end
    severity = down.empty? ? "low" : severity_for(:fall, down.first.last.vs_year.value.abs)
    @sheet.flag(severity, SECTIONS[0], text + direction_note, facts)
  end

  def no_history_flag
    @sheet.flag("low", SECTIONS[3], "#{@kpi}: no company that reported the newest #{word} has an earlier #{word} in the same unit, so no growth can be worked out.",
                [@compared_fact, @latest_fact])
  end

  # Moves that are not ranked: a change of sign (no percent), a jump of 10 times or more (a possible keying error), a base too small to mean anything
  def exception_flags
    [[:vs_previous, "previous #{word}"], [:vs_year, "same #{word} last year"]].each do |key, label|
      found = @measures.filter_map { |id, m| [name_of(id, m.point), m, m.public_send(key)] if m.public_send(key)&.flip || m.public_send(key)&.jump || m.public_send(key)&.small }
      flips = found.select { |_n, _m, c| c.flip }
      flip_flag(flips, label) if flips.any?
      jumps = found.select { |_n, _m, c| c.jump }
      jump_flag(jumps, label) if jumps.any?
      smalls = found.select { |_n, _m, c| c.small }
      small_flag(smalls, label) if smalls.any?
    end
  end

  def flip_flag(flips, label)
    facts = [@sheet.fact("#{@kpi}: companies whose sign changed against the #{label}", flips.size), @latest_fact]
    text = "#{@kpi}: #{flips.size} companies changed sign against the #{label}, so no percent is given."
    text += flips.first(NAMED).map do |name, m, c|
      facts << value_fact(name, m.point, "latest (absolute)")
      facts << earlier_fact(name, c.base, "absolute, #{unit_label}")
      figures = m.point.doubtful || c.base.doubtful ? "" : " (now #{num(m.point.value.abs)}, was #{num(c.base.value.abs)}, as magnitudes)"
      " #{name} turned to a #{c.flip == :loss ? 'loss' : 'profit'}#{figures}"
    end.join(";") + "."
    @sheet.flag(flips.any? { |_n, _m, c| c.flip == :loss } && adverse_side != :rise ? "medium" : "low", SECTIONS[0], text, facts)
  end

  def jump_flag(jumps, label)
    facts = [@sheet.fact("#{@kpi}: companies with a jump of #{JUMP} times or more against the #{label}", jumps.size), @sheet.fact("Jump that is flagged as a possible keying error, in times", JUMP)]
    text = "#{@kpi}: #{jumps.size} companies moved by #{JUMP} times or more against the #{label}, which is more likely a keying error (lakhs for crores) than real growth. They are not ranked."
    text += jumps.first(NAMED).map do |name, m, c|
      facts << value_fact(name, m.point)
      facts << earlier_fact(name, c.base, unit_label)
      m.point.doubtful || c.base.doubtful ? " #{name}" : " #{name} #{num(c.base.value)} to #{num(m.point.value)}"
    end.join(";") + "."
    @sheet.flag("medium", SECTIONS[0], text, facts)
  end

  def small_flag(smalls, label)
    facts = [@sheet.fact("#{@kpi}: companies with a base too small to rank against the #{label}", smalls.size)]
    @sheet.flag("low", SECTIONS[0], "#{@kpi}: #{smalls.size} companies had an earlier figure too small to give a meaningful growth rate against the #{label} (#{smalls.first(NAMED).map(&:first).to_sentence}); they are not ranked.", facts)
  end

  # Converted figures carry the exchange-rate move: show the change in the company's own currency beside the one in the firm's
  def fx_flag
    converted = @measures.select { |_id, m| m.point.original_value && m.vs_previous&.value }
    return if converted.empty?

    facts = [@sheet.fact("#{@kpi}: companies whose figures are converted from their own currency", converted.size)]
    parts = converted.first(NAMED).filter_map do |id, m|
      prior = m.previous
      name = name_of(id, m.point)
      if prior&.original_value && prior.original_currency == m.point.original_currency && !prior.original_value.zero? && (m.point.original_value * prior.original_value).positive?
        own = ((m.point.original_value - prior.original_value) / prior.original_value.abs * 100).round(1).to_f
        facts << change_fact(name, "change on the previous #{word} in #{@currency}", m.vs_previous.value)
        facts << change_fact(name, "change on the previous #{word} in #{m.point.original_currency}", own)
        " #{name} #{moved(m.vs_previous.value)} in #{@currency} but #{moved(own)} in its own currency #{m.point.original_currency}"
      else
        " #{name}: its own-currency figures are not available for both periods, so the exchange-rate share cannot be separated"
      end
    end
    @sheet.flag("low", SECTIONS[3], "#{@kpi}: #{converted.size} companies report in another currency and are converted at each period's rate, so their change includes exchange-rate movement.#{parts.join(';')}.", facts)
  end

  # ---- Who has not reported -------------------------------------------------------------------------------------------------

  def late_flags(late)
    rows = late.map { |id, list| [name_of(id, list.last), list.last.as_of, periods_behind(list.last.as_of)] }
    rows += @stale.map { |id, date| [@companies[id], date, periods_behind(date)] }
    never_flag
    return if rows.empty?

    rows.sort_by! { |_name, _date, behind| -behind }
    facts = [@sheet.fact("#{@kpi}: companies that have not reported the newest #{word}", rows.size), @latest_fact, @in_scope_fact]
    text = "#{rows.size} of #{@companies.size} companies have not reported #{@kpi} for the newest #{word} (#{@newest.iso8601})."
    text += rows.first(NAMED).map do |name, date, behind|
      facts << @sheet.fact("#{name}: #{@kpi} last reported", date.iso8601, unit: "date")
      facts << @sheet.fact("#{name}: #{word}s behind", behind)
      " #{name} last reported #{date.iso8601}, #{behind} #{word.pluralize(behind)} behind"
    end.join(";") + "."
    text += others(rows, "other late companies", facts)
    @sheet.flag(rows.first[2] >= STALE_PERIODS ? "high" : "medium", SECTIONS[1], text, facts)
  end

  # The worst case: nothing approved, ever
  def never_flag
    return if @never.empty?

    facts = [@sheet.fact("#{@kpi}: companies that have never reported an approved figure", @never.size), @in_scope_fact]
    names = @never.map { |id| @companies[id] }
    text = "#{@never.size} of #{@companies.size} companies have never reported an approved #{@kpi} figure: #{names.first(NAMED).to_sentence}."
    text += others(@never, "other companies that never reported", facts)
    @sheet.flag("high", SECTIONS[1], text, facts)
  end

  # Against today: when even the newest report is older than a period plus the grace days, nobody is current
  def overdue_flag
    days = (@today - @newest).to_i
    return unless days > period_days + GRACE_DAYS

    @sheet.flag("medium", SECTIONS[1], "The newest #{@kpi} #{word} anyone has reported ended #{days} days ago; the next one is overdue for every company (a #{GRACE_DAYS}-day grace period applies).",
                [@latest_fact, @sheet.fact("#{@kpi}: days since the newest #{word} ended", days, unit: "days"), @sheet.fact("Grace period for a report, in days", GRACE_DAYS, unit: "days")])
  end

  def unread_flag
    return if @unread.empty?

    @sheet.flag("medium", SECTIONS[3], "#{@kpi}: the history of #{@unread.size} companies could not be read, so whether they reported is unknown (#{@unread.first(NAMED).map { |id| @companies[id] }.to_sentence}).",
                [@sheet.fact("#{@kpi}: companies whose history could not be read", @unread.size)])
  end

  # ---- Against plan and thresholds -------------------------------------------------------------------------------------------

  # Budget against actual, only where both exist for the same company and date, in the same unit
  def plan_flags(current)
    step("Reading #{@kpi} budgets")
    result = budget_points
    return budget_unread_flag unless result

    budget_by, total, read_count = result
    compared = 0
    off = []
    current.each do |id, list|
      latest = list.last
      plan = budget_by[id].to_a.find { |point| point.as_of == latest.as_of }
      next if plan.nil? || plan.value.zero?

      compared += 1
      variance = variance_of(latest, plan)
      off << [name_of(id, latest), latest, plan, variance] if off_plan?(variance, latest)
    end
    missing = current.size - compared
    if compared.zero?
      return @sheet.flag("low", SECTIONS[2], "#{@kpi}: no company has an approved budget for the newest #{word} in the same unit, so nothing could be compared with plan.",
                         [@latest_fact, @compared_fact, @sheet.fact("#{@kpi}: budget figures read", read_count)])
    end

    facts = [@sheet.fact("#{@kpi}: companies with both a budget and an actual for the newest #{word}", compared), @latest_fact, @sheet.fact("#{@kpi}: companies without a budget for it", missing),
             @sheet.fact("#{@kpi}: budget figures read", read_count), @sheet.fact("#{@kpi}: budget figures held", total)]
    facts << @sheet.fact(percentage? ? "Points from budget that count as off plan" : "Percent from budget that counts as off plan", plan_limit, unit: "percent")
    if off.empty?
      return @sheet.flag("low", SECTIONS[2], "#{@kpi}: all #{compared} companies with a budget for the newest #{word} are within #{plan_limit} #{change_unit} of it " \
                                             "(#{missing} of #{current.size} companies have no budget for it, and #{read_count} of #{total} budget figures were read).", facts)
    end

    off.sort_by! { |row| -row[3].abs }
    facts << @sheet.fact("#{@kpi}: companies off plan", off.size)
    away = adverse_side ? "on the wrong side of it" : "away from it (higher or lower is better is not set, so either way counts)"
    text = "#{@kpi}: #{off.size} of #{compared} companies with a budget are more than #{plan_limit} #{change_unit} #{away}."
    text += off.first(NAMED).map do |name, actual, plan, variance|
      facts += [value_fact(name, actual, "actual"), value_fact(name, plan, "budget"), @sheet.fact("#{name}: #{@kpi} actual #{variance.negative? ? 'below' : 'above'} budget", variance.abs, unit: "percent")]
      figures = actual.doubtful || plan.doubtful ? "" : " actual #{num(actual.value)} against budget #{num(plan.value)}"
      " #{name}#{figures} (#{variance.abs} #{change_unit} #{variance.negative? ? 'below' : 'above'} budget)"
    end.join(";") + "."
    text += others(off, "other companies off plan", facts)
    severity = adverse_side && off.first[3].abs >= plan_limit * 2 ? "high" : "medium"
    @sheet.flag(severity, SECTIONS[2], text, facts)
  end

  def percentage? = @signature[0] == "percentage"

  def plan_limit = percentage? ? OFF_PLAN_POINTS : OFF_PLAN

  # Percent of budget; for a percentage KPI the difference in points (18 against a plan of 20 is 2 points, not 10 percent)
  def variance_of(actual, plan)
    return (actual.value - plan.value).round(1).to_f if percentage?

    ((actual.value - plan.value) / plan.value.abs * 100).round(1).to_f
  end

  def off_plan?(variance, latest)
    direction = latest.direction.presence || @direction
    adverse = { "lower_is_better" => variance, "higher_is_better" => -variance }.fetch(direction.to_s, variance.abs)
    adverse >= plan_limit
  end

  # The budgets for exactly the newest date: a few rows, so the full-year plans dated later never use up the read
  # @return [Array(Hash, Integer, Integer), nil] points by company, rows held, rows read; nil when the read failed
  def budget_points
    query = query_for(@kpi, from: @newest, to: @newest)
    ids = @companies.keys
    counted = read(portfolio_company_ids: ids, scope: "budgets", query: query, aggregate: "count")
    listed = read(portfolio_company_ids: ids, scope: "budgets", query: query, sort: "kpi_report_as_of desc", limit: READ_LIMIT)
    return nil unless counted.is_a?(Hash) && listed.is_a?(Array)

    actual_notes = [@auto_dropped, @duplicates] # the budget rows are not the actuals' data-quality notes
    kept = points_from(listed).select { |p| p.period == @period && p.signature == @signature }
    @auto_dropped, @duplicates = actual_notes
    [kept.group_by(&:company_id), counted["count"].to_i, listed.size]
  end

  def budget_unread_flag
    @sheet.flag("medium", SECTIONS[2], "#{@kpi}: the budgets could not be read, so this review cannot say whether any company is off plan.", [@sheet.fact("#{@kpi}: budget figures that could be read", 0)])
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
        point = list.last
        facts << value_fact(name, point)
        facts << @sheet.fact("#{name}: #{@kpi} red threshold", num(point.red), unit: "number") if point.red
        " #{name} (#{point.doubtful ? 'figure not quoted' : num(point.value)}#{rag_rule_text(point)})"
      end.join(";") + "."
      text += others(set.to_a, "other #{colour} companies", facts)
      @sheet.flag(colour == "red" ? "high" : "low", SECTIONS[2], text, facts)
    end
  end

  # What the status is judged against: the rule's red threshold and the comparator (the figure itself, its prior period, or a tagged report)
  def rag_rule_text(point)
    return "" unless point.red

    against = case point.comparator
              when nil then "the figure itself"
              when InvestorKpiMapping::PRIOR_PERIOD_COMPARATOR then "the prior period's figure, as a ratio"
              else "the #{point.comparator} figure, as a ratio"
              end
    "; red #{point.direction == 'lower_is_better' ? 'above' : 'below'} #{num(point.red)}, judged on #{against}"
  end

  # ---- What could not be compared -------------------------------------------------------------------------------------------

  # Rows that were set aside before comparing: auto-cumulated ones, and a date given twice for one company
  def quality_flags
    if @auto_dropped.positive?
      @sheet.flag("low", SECTIONS[3], "#{@auto_dropped} #{@kpi} rows were calculated by the system (a quarter or year built from the months) and were not treated as reported figures.",
                  [@sheet.fact("#{@kpi}: auto-calculated rows set aside", @auto_dropped)])
    end
    return if @duplicates.empty?

    facts = [@sheet.fact("#{@kpi}: company dates with more than one approved figure", @duplicates.size)]
    text = "#{@kpi}: #{@duplicates.size} company dates have more than one approved figure (two of a company's own KPIs mapped to #{@kpi}, for instance); the latest entered was used."
    text += @duplicates.first(NAMED).map { |same| " #{name_of(same.first.company_id, same.first)} #{same.first.as_of.iso8601}" }.join(";") + "."
    @sheet.flag("medium", SECTIONS[3], text, facts)
  end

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

    @sheet.flag("medium", SECTIONS[3], "No portfolio company has #{@missing.to_sentence} reported under that standard KPI name as an approved figure.",
                [@sheet.fact("Standard KPIs with no figures", @missing.size)])
  end
end
