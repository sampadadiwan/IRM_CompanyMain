# frozen_string_literal: true

# The pack for "write a note on the KPI performance for investors" (reviews design, "Note / summary skill", rules NOTE-*). Unlike a review it
# is not read by id: it is built from what Jarvis already looked up in THIS conversation (JarvisResultCache rows, JarvisDrawnScreens say which
# were put on screen), so it reads nothing new and every figure is one the user could already see. Everything is worked out here:
#
#   per lookup     only when every row was read: totals of ADDITIVE money columns (one currency, one fund, split by status), highest and lowest
#                  row of a column inside one currency (internal notes only, never named by a status or fund column)
#   KPI lookups    (columns as_of + value + a company column) grouped by company, metric, period type, unit and currency, budgets left out;
#                  each series' latest value against the period just before it (consecutive periods only), the row's own change when it has one
#
# An investor note is limited to investor-safe lookups about ONE fund and carries nothing internal: no chasing, no data-quality counts, no
# per-investor names or amounts.

class JarvisReviewPack::Note # rubocop:disable Style/ClassAndModuleChildren
  SECTIONS = { "internal" => ["Overview", "Performance", "Points to chase", "Notes on the data"].freeze,
               "investors" => %w[Overview Performance].freeze }.freeze
  AUDIENCES = SECTIONS.keys.freeze
  MAX_LOOKUPS = 8
  # KPI moves and late companies named one by one; the rest are counted ("6 of 14")
  NAMED = 6
  # A bad move of this many percent (or percentage points for a percentage metric) is worth a closer look (medium); smaller moves are low
  BAD_PERCENT = 10
  BAD_POINTS = 5
  # Both values below this (in the metric's own unit) are too small for a percentage to mean anything: they rank last
  MATERIAL = 1
  # How many numeric columns of one lookup get a total and a highest / lowest
  COLUMNS = 3
  COMPANY_COLUMNS = %w[portfolio_company company investee].freeze
  # Months between two consecutive reports of each period type
  PERIOD_MONTHS = { "monthly" => 1, "quarterly" => 3, "half_yearly" => 6, "yearly" => 12, "annual" => 12, "annually" => 12 }.freeze
  # Lookups an investor note may use: fund and company level answers, never lists of investors, remittances, KYC or documents
  INVESTOR_TOOLS = %w[list_portfolio_kpis list_valuations list_portfolio_holdings list_fund_navs list_fund_ratios].freeze
  FUND_COLUMNS = %w[fund fund_name fund_id].freeze
  STATUS_COLUMN = /status|state|approved|verified/i
  # Columns that are not a quantity to add (cumulative, snapshot, per unit, rates, committed) or a number to rank (year, folio, ids)
  NOT_ADDITIVE = /to_date|cumulative|balance|nav|price|per_|unit|rate|ratio|irr|moic|tvpi|dpi|rvpi|total_|percent|pct|commit|uncalled|year|quarter|folio/i
  NOT_A_FIGURE = /(\A|_)(id|year|quarter|month|folio|number|no|code|serial)\z|folio|year|quarter/i
  ADDITIVE = /amount|fee|paid|collected|due|payable|proceeds|expense|income|cost|called|distribut/i
  # A row's name must say who or what the row is: never its status, fund, currency, type or a date
  NOT_A_NAME = /status|state|fund|currency|type|kind|category|period|date|class/i
  DATE_COLUMNS = %w[valuation_date nav_date as_of_date as_of report_date reporting_date period_end date].freeze
  NONE_YET = "I write notes only from answers already looked up in this conversation. Ask me the questions first, then ask for the note."
  NONE_SAFE = "None of the answers so far can go in a note for investors. Ask about the portfolio companies' KPIs, valuations, holdings or fund figures for one fund, then ask again."
  # What a note must never say (beyond JarvisReviewNumbers::RECOMMENDATION): forecasts, promises and calls to act, in titles, paragraphs,
  # questions and next steps alike
  FORBIDDEN = /\b(?:will|won't|shall|expect(?:s|ed|ing|ation|ations)?|on track|set to|likely to|bound to|forecast(?:s|ed)?|project(?:s|ed|ion|ions)|guarantee[sd]?|should|ought to|exit(?:s|ing)?|trim(?:s|ming)?|double down|consider (?:selling|buying|exiting|trimming|reducing|increasing)|time to (?:sell|buy|exit|trim)|outperform(?:s|ed|ing)?|underperform(?:s|ed|ing)?|upside|downside)\b/i

  Row = Struct.new(:label, :number, :prefix, keyword_init: true)

  # @return [String, nil] the audience, nil when it is not one we write for
  def self.audience_of(value) = AUDIENCES.find { |audience| audience == value.to_s.downcase.strip }

  # @return [Boolean] true when text promises, forecasts or recommends
  def self.forbidden?(text) = FORBIDDEN.match?(text.to_s) || JarvisReviewNumbers::RECOMMENDATION.match?(text.to_s)

  # @return [String, nil] what to tell the model when no held lookup can go in a note for this audience, nil when one can
  def self.unusable_reason(session, audience)
    held = JarvisResultCache.entries(session)
    return NONE_YET if held.empty?
    return NONE_SAFE if audience == "investors" && held.none? { |_ref, entry| INVESTOR_TOOLS.include?(entry["tool"]) }

    nil
  end

  def initialize(user:, id: nil, on_step: nil, session: nil, about: nil, audience: "internal")
    @user = user
    @on_step = on_step
    @session = session
    @about = about.to_s.squish.truncate(120)
    @audience = self.class.audience_of(audience) || "internal"
    @today = Time.zone.today
    @sheet = JarvisReviewPack::Sheet.new(@today)
    @kpi_rows = []
    @figure_dates = {}
    @used = []
  end

  # @return [JarvisReviewPack::Pack, nil] nil when no held lookup can be used (it may have expired since the note was asked for)
  def build
    held = JarvisResultCache.entries(@session)
    return nil if held.empty?

    @drawn = drawn_refs
    entries = chosen(held)
    return nil if entries.empty?

    @labels = unique_labels(entries)
    @on_step&.call("Reading the answers held in this conversation")
    overview_flags(entries, held.size)
    @on_step&.call("Working out totals and changes")
    entries.each { |ref, entry| lookup_flags(ref, entry) }
    kpi_flags(@kpi_rows) if @kpi_rows.any?
    @on_step&.call("Checking the figures")
    JarvisReviewPack::Pack.new(kind: "note", id: nil, subject: "note on #{@about.presence || 'these answers'} for #{@audience}", as_of: @today, sections: SECTIONS.fetch(@audience),
                               facts: @sheet.facts, flags: @sheet.ordered_flags, audience: @audience, about: @about, data_as_of: data_as_of_line, used: @used)
  end

  private

  def internal? = @audience == "internal"

  # The same query asked twice counts once (the newest copy); an investor note keeps only investor-safe lookups about one fund; with a topic, only
  # the lookups whose name shares a word with it (else all of them); the newest MAX_LOOKUPS, the ones drawn on screen first
  def chosen(held)
    list = held.reverse.uniq { |_ref, entry| [entry["tool"], entry["args"].to_json] }.reverse
    list = one_fund(list.select { |_ref, entry| INVESTOR_TOOLS.include?(entry["tool"]) }) unless internal?
    words = @about.downcase.scan(/[a-z]{3,}/).map { |word| word.delete_suffix("s") }
    related = list.select { |_ref, entry| entry["tool"].to_s.split("_").map { |w| w.delete_suffix("s") }.intersect?(words) }
    (related.presence || list).last(MAX_LOOKUPS).sort_by.with_index { |(ref, _entry), index| [@drawn.include?(ref) ? 0 : 1, index] }
  end

  # The fund of the newest lookup that names exactly one; lookups naming another fund (or several) are left out. Lookups with no fund column stay.
  def one_fund(list)
    funds = list.map { |_ref, entry| fund_values(entry) }
    target = funds.rfind { |set| set.size == 1 }
    list.each_with_index.select { |_pair, index| funds[index].empty? || funds[index] == target }.map(&:first)
  end

  def fund_values(entry)
    column = Array(entry["columns"]).find { |name| FUND_COLUMNS.include?(name) }
    column ? Array(entry["rows"]).grep(Hash).filter_map { |row| row[column].to_s.strip.presence }.uniq : []
  end

  # The lookup refs behind the tables, charts and tiles drawn this conversation
  def drawn_refs
    JarvisDrawnScreens.in_order(@session).filter_map { |spec| JarvisDrawnScreens.screen(@session, spec["call_ref"])&.dig("call_ref") }.compact
  end

  # "Portfolio kpis"; two lookups of one tool read "Portfolio kpis (a)" and "Portfolio kpis (b)" so a fact never cites the wrong lookup
  def unique_labels(entries)
    names = entries.to_h { |ref, entry| [ref, label_of(entry)] }
    counts = Hash.new(0)
    names.transform_values { |name| names.values.count(name) > 1 ? "#{name} (#{('a'.ord + (counts[name] += 1) - 1).chr})" : name }
  end

  def label_of(entry) = entry["tool"].to_s.delete_prefix("list_").delete_prefix("get_").humanize

  # "Data as of" is the date of the figures themselves (a KPI period, a valuation or NAV date), never the day the answer was fetched
  def data_as_of_line
    dates = @figure_dates.compact
    return "The reporting date of the figures is not stated in the answers" if dates.empty?

    if dates.values.uniq.size == 1
      "Data as of #{I18n.l(dates.values.first, format: :long)}"
    else
      "Data as of #{dates.map { |name, date| "#{I18n.l(date, format: :long)} (#{name.downcase})" }.join(', ')}"
    end
  end

  def note_date(name, date)
    @figure_dates[name] = [@figure_dates[name], date].compact.max if date
  end

  def text_of(id) = JarvisReviewPack.display(@sheet.facts.find { |fact| fact[:id] == id }, date_format: :long)

  def chase_section = internal? ? "Points to chase" : "Performance"

  def notes_section = internal? ? "Notes on the data" : "Performance"

  def overview_flags(entries, held_count)
    return unless internal?

    names = entries.map { |ref, _entry| @labels[ref] }
    count = @sheet.fact("Answers this note is written from", entries.size)
    ids = [count]
    if held_count > entries.size
      ids << @sheet.fact("Answers held", held_count)
      names << "and #{held_count - entries.size} more not used"
    end
    ids << @sheet.fact("Answers drawn on screen", entries.count { |ref, _| @drawn.include?(ref) })
    @sheet.flag("low", "Overview", "Written from #{entries.size} of #{held_count} answers held: #{names.join(', ')}.", ids)
  end

  def lookup_flags(ref, entry)
    rows = Array(entry["rows"]).grep(Hash)
    complete = !entry["cut"] && entry["total"].to_i <= rows.size
    @used << { "label" => @labels[ref], "fetched_at" => entry["fetched_at"], "rows" => rows.size, "partial" => !complete }
    return if rows.empty?

    figure_dates_of(ref, entry, rows)
    return read_flags(@labels[ref], rows, entry) unless complete

    if kpi?(entry)
      collect_kpi_rows(entry, rows)
    else
      column_flags(@labels[ref], entry, rows)
    end
  end

  # A lookup the cache holds only in part: nothing is totalled, ranked or compared from it (a missing newest period would give a wrong "latest")
  def read_flags(label, rows, entry)
    return unless internal?

    read = @sheet.fact("Rows read: #{label}", rows.size)
    total = @sheet.fact("Rows found: #{label}", entry["total"].to_i)
    @sheet.flag("low", "Notes on the data", "Only #{rows.size} of #{entry['total'].to_i} #{label.downcase} rows were read, so no total, ranking or change was worked out from them.", [read, total])
  end

  def figure_dates_of(ref, entry, rows)
    column = Array(entry["columns"]).find { |name| DATE_COLUMNS.include?(name) }
    return unless column

    note_date(@labels[ref], rows.filter_map { |row| JarvisPeriodOrder.parse(row[column]) }.max) unless kpi?(entry)
  end

  # --- tables of rows: totals, highest and lowest -------------------------------------------------------------------------

  def column_flags(label, entry, rows)
    columns = Array(entry["columns"])
    numeric = numeric_columns(rows, columns)
    name_column = (columns - numeric).find { |column| column !~ NOT_A_NAME && rows.all? { |row| row[column].to_s !~ JarvisAnswerTable::ISO_DATE } }
    status_column = columns.find { |column| column.match?(STATUS_COLUMN) }
    funds = fund_values(entry).size
    numeric.first(COLUMNS).each do |column|
      read = rows.filter_map { |row| (amount = JarvisAnswerTable.amount_of(row[column])) && Row.new(label: row[name_column].to_s, number: amount[:number], prefix: amount[:prefix]) }
      blank_flag(label, column, rows.size - read.size, rows.size) if internal? && read.size < rows.size
      next if read.empty?

      total_flags(label, column, rows, status_column, funds) if column.match?(ADDITIVE) && column !~ NOT_ADDITIVE
      extremes_flag(column, read) if internal? && read.size > 1 && name_column
    end
  end

  # Columns whose every non-blank value is a number or an amount; ids, years, folios are not figures to total or rank
  def numeric_columns(rows, columns)
    columns.select do |column|
      values = rows.pluck(column).reject { |value| value.to_s.strip.empty? }
      values.any? && !column.match?(NOT_A_FIGURE) && values.all? { |value| JarvisAnswerTable.amount_of(value) }
    end
  end

  def blank_flag(label, column, blank, size)
    ids = [@sheet.fact("Rows with no #{column.humanize.downcase}: #{label}", blank), @sheet.fact("Rows read: #{label}", size)]
    @sheet.flag("medium", "Points to chase", "#{blank} of #{size} #{label.downcase} rows have no #{column.humanize.downcase}.", ids)
  end

  # Only money (a currency prefix) in an additive column is added up: one total per currency, split by status when the lookup has one (a
  # pending or cancelled row is not "collected"), never across funds (a feeder and its master would count twice)
  def total_flags(label, column, rows, status_column, funds)
    if funds > 1
      @sheet.flag("low", "Notes on the data", "The #{label.downcase} rows cover more than one fund, so #{column.humanize.downcase} was not added up.", [@sheet.fact("Funds in #{label}", funds)]) if internal?
      return
    end
    groups = rows.filter_map do |row|
      amount = JarvisAnswerTable.amount_of(row[column])
      currency = amount && amount[:prefix] && JarvisAnswerTable.currency_for(amount[:prefix])
      [[status_column ? row[status_column].to_s.strip.presence || "no status" : nil, currency], amount[:number]] if currency
    end.group_by(&:first).transform_values { |list| list.map(&:last) }
    return if groups.empty?

    ids = []
    parts = groups.sort_by { |(status, currency), _numbers| [status.to_s, currency] }.first(NAMED).map do |(status, currency), numbers|
      tail = [status, currency].compact.join(", ")
      id = @sheet.fact("Total #{column.humanize.downcase}, #{tail}: #{label}", numbers.sum.to_f, unit: "currency", currency: currency)
      count = @sheet.fact("Rows in #{column.humanize.downcase} total, #{tail}: #{label}", numbers.size)
      ids.push(id, count)
      "#{"#{status} " if status}#{text_of(id)} (#{numbers.size} #{numbers.size == 1 ? 'row' : 'rows'})"
    end
    cut = groups.size > NAMED ? " The first #{NAMED} of #{groups.size} groups are shown." : ""
    by = status_column ? " by #{status_column.humanize.downcase}" : ""
    @sheet.flag("low", "Performance", "Total #{column.humanize.downcase}#{by}, #{label.downcase}: #{parts.join('; ')}.#{cut}", ids)
  end

  # Highest and lowest only inside one currency, and only for an internal note: an investor note never names a row
  def extremes_flag(column, read)
    return unless read.map(&:prefix).uniq.size == 1 && read.all? { |row| row.label.present? }

    high = read.max_by(&:number)
    low = read.min_by(&:number)
    return if high.number == low.number

    currency = high.prefix && JarvisAnswerTable.currency_for(high.prefix)
    unit = currency ? "currency" : "number"
    highest = @sheet.fact("Highest #{column.humanize.downcase}, #{high.label}", high.number.to_f, unit: unit, currency: currency)
    lowest = @sheet.fact("Lowest #{column.humanize.downcase}, #{low.label}", low.number.to_f, unit: unit, currency: currency)
    @sheet.flag("low", "Performance", "#{high.label} has the highest #{column.humanize.downcase} (#{text_of(highest)}) and #{low.label} the lowest (#{text_of(lowest)}).", [highest, lowest])
  end

  # --- KPI rows: change against the previous period -----------------------------------------------------------------------

  def kpi?(entry)
    columns = Array(entry["columns"])
    columns.include?("as_of") && columns.include?("value") && columns.intersect?(COMPANY_COLUMNS)
  end

  Point = Struct.new(:date, :number, :shown, :percent_change, keyword_init: true)
  Series = Struct.new(:company, :metric, :period, :unit, :currency, :direction, :points, keyword_init: true)
  Move = Struct.new(:series, :previous, :latest, :percent, keyword_init: true) do
    def change = latest.number - previous.number
    def flip? = (previous.number * latest.number).negative?
    def percent_metric? = series.unit == "%"
  end

  # Actuals only, deduplicated across lookups (two overlapping filters read one series once), as plain hashes
  def collect_kpi_rows(entry, rows)
    return if entry["args"].to_s.match?(/budget/i)

    company_column = (rows.first.keys & COMPANY_COLUMNS).first
    rows.each do |row|
      next if row["tag_list"].to_s.match?(/budget/i)

      date = JarvisPeriodOrder.parse(row["as_of"])
      amount = JarvisAnswerTable.amount_of(row["value"])
      next unless date && amount

      @kpi_rows << { company: row[company_column].to_s, metric: row["name"].to_s, date: date, number: amount[:number], unit: row["unit"].to_s.strip, currency: row["currency"].to_s.strip,
                     period: row["period"].to_s.strip.downcase.tr(" -", "__"), display: row["display_value"].to_s.strip, direction: row["rag_direction"].to_s,
                     percent_change: JarvisAnswerTable.amount_of(row["percentage_change"])&.fetch(:number) }
    end
  end

  def kpi_flags(rows)
    series = kpi_series(rows)
    return if series.empty?

    newest = series.map { |one| one.points.last.date }.max
    note_date("KPIs", newest)
    kpi_overview(series, newest)
    moves, skipped = series.select { |one| one.points.size > 1 }.partition { |one| consecutive?(one) }
    move_flags(moves.map { |one| move_of(one) })
    skipped_flag(skipped, series)
    single_period_flag(series)
    behind_flags(series)
  end

  # One series per company, metric, period type, unit and currency (values in different units or periods are never compared); one value a date
  def kpi_series(rows)
    rows.uniq.group_by { |row| row.values_at(:company, :metric, :period, :unit, :currency) }.map do |(company, metric, period, unit, currency), group|
      points = group.group_by { |row| row[:date] }.map { |date, same| Point.new(date: date, number: same.last[:number], shown: same.last[:display], percent_change: same.last[:percent_change]) }
      Series.new(company: company, metric: metric, period: period, unit: unit, currency: currency, direction: group.last[:direction], points: points.sort_by(&:date))
    end
  end

  # The two latest periods are the report period just before each other (a gap of two years is not "the previous period")
  def consecutive?(series)
    months = PERIOD_MONTHS[series.period]
    previous, latest = series.points.last(2)
    months && (((latest.date.year * 12) + latest.date.month) - ((previous.date.year * 12) + previous.date.month)) == months
  end

  def kpi_overview(series, newest)
    companies = @sheet.fact("Companies with KPIs", series.map(&:company).uniq.size)
    metrics = @sheet.fact("Company metrics with KPIs", series.size)
    period = @sheet.fact("Newest KPI period", newest.iso8601, unit: "date")
    @sheet.flag("low", "Overview", "#{text_of(metrics)} company metrics across #{text_of(companies)} companies; the newest reported period is #{text_of(period)}.", [companies, metrics, period])
  end

  # The row's own change (percentage_change) when it has one that agrees with the two values, else worked out here; none across a sign flip,
  # none for a percentage metric (its change is in percentage points)
  def move_of(series)
    previous, latest = series.points.last(2)
    move = Move.new(series: series, previous: previous, latest: latest)
    return move if move.flip? || move.percent_metric? || previous.number.zero?

    computed = ((latest.number - previous.number) / previous.number.abs * 100).round(1)
    own = latest.percent_change
    move.percent = own && own.round(1).positive? == computed.positive? ? own.to_f.round(1) : computed.to_f
    move
  end

  def size_of(move)
    return 1000 if move.flip?

    move.percent_metric? ? move.change.abs : move.percent.to_f.abs
  end

  def bad?(move)
    case move.series.direction
    when "higher_is_better" then move.change.negative?
    when "lower_is_better" then move.change.positive?
    end
  end

  # The moves that matter first: worse-than-before (by the metric's own direction), material ones, then the biggest
  def move_flags(moves)
    return if moves.empty?

    ranked = moves.sort_by { |move| [bad?(move) ? 0 : 1, move.previous.number.abs < MATERIAL && move.latest.number.abs < MATERIAL ? 1 : 0, -size_of(move), move.series.company, move.series.metric] }
    ranked.first(NAMED).each { |move| move_flag(move) }
    return unless ranked.size > NAMED

    shown = @sheet.fact("KPI changes described", NAMED)
    found = @sheet.fact("KPI changes found", ranked.size)
    @sheet.flag("low", notes_section, "#{NAMED} of #{ranked.size} KPI changes are described, the ones that moved the wrong way and the largest first.", [shown, found])
  end

  # A value as the reader should see it: the row's own display_value, else the number with its unit and currency; below zero it is the
  # magnitude, written "minus" (a sentence has no sign to check). @return [Array(String, String)] fact id, text
  def value_fact(label, point, series)
    negative = point.number.negative?
    text = if !negative && point.shown.present? && JarvisReviewNumbers.figures(point.shown).any? then point.shown
           else unit_text(point.number.abs, series)
           end
    id = @sheet.fact(negative ? "#{label}, below zero by" : label, text, unit: "text")
    [id, negative ? "minus #{text}" : text]
  end

  def unit_text(number, series)
    figure = number.to_s("F")
    return "#{figure}%" if series.unit == "%"

    [series.currency.presence, figure, series.unit.presence_in([nil, "", "number"]) ? nil : series.unit].compact.join(" ")
  end

  def move_flag(move)
    series = move.series
    name = [series.metric, "at", series.company].join(" ").strip
    name += " (#{series.period.tr('_', ' ')})" if series.period.present?
    previous_id, previous_text = value_fact("#{name}, previous period", move.previous, series)
    latest_id, latest_text = value_fact("#{name}, latest", move.latest, series)
    dates = [@sheet.fact("#{name}, previous period date", move.previous.date.iso8601, unit: "date"), @sheet.fact("#{name}, latest period date", move.latest.date.iso8601, unit: "date")]
    ids = [previous_id, latest_id, *dates]
    from_to = "from #{previous_text} (#{text_of(dates.first)}) to #{latest_text} (#{text_of(dates.last)})"
    text = "#{name} #{movement_text(move, name, ids)} #{from_to}.#{' Whether this is better or worse is not stated for this metric.' if series.direction.blank? && move.change.nonzero?}"
    @sheet.flag(severity_of(move), "Performance", text.squish, ids)
  end

  # "rose 12.5% (by 2.0 crores)", "fell by 3.0 percentage points", "turned negative" (a percentage across a sign flip means nothing)
  def movement_text(move, name, ids)
    return "was unchanged" if move.change.zero?
    return "turned #{move.latest.number.negative? ? 'negative' : 'positive'}" if move.flip?

    dir = move.change.positive? ? "rise" : "fall"
    amount = move.percent_metric? ? "#{move.change.abs.to_s('F')} percentage points" : unit_text(move.change.abs, move.series)
    ids << (change_id = @sheet.fact("#{name}, #{dir}", amount, unit: "text"))
    text = "#{move.change.positive? ? 'rose' : 'fell'} by #{text_of(change_id)}"
    return text unless move.percent

    ids << (percent_id = @sheet.fact("#{name}, #{dir} in percent", move.percent.abs, unit: "percent"))
    "#{text} (#{text_of(percent_id)})"
  end

  # Medium only for a move the wrong way for this metric (its own rag_direction) and large; a metric with no direction is never called bad
  def severity_of(move)
    return "low" unless bad?(move)

    big = move.flip? || (move.percent_metric? ? move.change.abs >= BAD_POINTS : move.percent.nil? || move.percent.abs >= BAD_PERCENT)
    big ? "medium" : "low"
  end

  # Series whose two latest periods are not consecutive (or whose period type is not stated): no change is worked out, and an internal note says so
  def skipped_flag(skipped, series)
    return if skipped.empty? || !internal?

    ids = [@sheet.fact("Company metrics not compared", skipped.size), @sheet.fact("Company metrics with KPIs", series.size)]
    @sheet.flag("low", "Notes on the data", "#{text_of(ids.first)} of #{text_of(ids.last)} company metrics were not compared: their two latest periods are not consecutive, or the period type is not stated.", ids)
  end

  def single_period_flag(series)
    single = series.select { |one| one.points.size == 1 }
    return if single.empty? || !internal?

    ids = [@sheet.fact("Company metrics with one period only", single.size), @sheet.fact("Company metrics with KPIs", series.size)]
    # Same metric and company in two units or period types are two series: say which, so the list never repeats a name
    plain = ->(one) { "#{one.metric} at #{one.company}" }
    repeated = single.map(&plain).tally.select { |_name, count| count > 1 }.keys
    named = single.first(NAMED).map { |one| repeated.include?(plain.call(one)) ? "#{plain.call(one)} (#{[one.unit, one.period].compact_blank.join(', ')})" : plain.call(one) }.join(", ")
    named += " (#{NAMED} of #{single.size} named)" if single.size > NAMED
    @sheet.flag("low", "Notes on the data", "#{single.size} of #{series.size} company metrics have a single period, so no change can be shown. Named: #{named}.", ids)
  end

  # Companies whose latest period is older than the newest period any company reported in the SAME period type (monthly against monthly).
  # The newest period in the data is the yardstick, not a deadline; an internal note only.
  def behind_flags(series)
    return unless internal?

    behind = series.group_by(&:period).flat_map do |period, list|
      newest = list.map { |one| one.points.last.date }.max
      list.group_by(&:company).filter_map do |company, mine|
        latest = mine.map { |one| one.points.last.date }.max
        [company, period, latest, newest] if latest < newest
      end
    end.sort_by { |company, _period, date, _newest| [date, company] }
    return if behind.empty?

    count = @sheet.fact("Companies behind the newest period", behind.size)
    behind.first(NAMED).each do |company, period, date, newest|
      days = @sheet.fact("Days behind the newest period, #{company}", (newest - date).to_i, unit: "days")
      last = @sheet.fact("Latest period reported, #{company}", date.iso8601, unit: "date")
      kind = period.present? ? "#{period.tr('_', ' ')} " : ""
      @sheet.flag("medium", "Points to chase", "#{company} has not reported past #{text_of(last)}, #{text_of(days)} before the newest #{kind}period in the data.", [last, days])
    end
    return unless behind.size > NAMED

    @sheet.flag("low", "Points to chase", "#{NAMED} of #{text_of(count)} companies behind the newest period are named.", [@sheet.fact("Companies named", NAMED), count])
  end
end
