# frozen_string_literal: true

# The pack for "write a note on the KPI performance for investors" (reviews design, "Note / summary skill", rules NOTE-*). Unlike a review it
# is not read by id: it is built from what Jarvis already looked up in THIS sitting (JarvisResultCache rows, JarvisDrawnScreens say which
# were put on screen), so it reads nothing new and every figure is one the user could already see. Everything is worked out here:
#
#   per lookup     rows read, "N of M" when the cache kept fewer than the tool found, totals of money columns (only when every row was read),
#                  highest and lowest row of a numeric column, rows with no value
#   KPI lookups    (columns as_of + value + a company column) each company and metric's latest value against the previous period: the change,
#                  the percentage, the two period dates; companies that have not reported the newest period; metrics with one period only
#
# An investor note leaves out what is internal (who to chase); it keeps what happened to the numbers.
class JarvisReviewPack::Note # rubocop:disable Style/ClassAndModuleChildren
  SECTIONS = { "internal" => ["Overview", "Performance", "Points to chase", "Notes on the data"].freeze,
               "investors" => ["Overview", "Performance", "Notes on the data"].freeze }.freeze
  AUDIENCES = SECTIONS.keys.freeze
  MAX_LOOKUPS = 8
  # KPI moves and late companies named one by one; the rest are counted ("6 of 14")
  NAMED = 6
  # A fall of this many percent is worth a closer look (medium); smaller moves are low
  FALL_PERCENT = 10
  # How many numeric columns of one lookup get a total and a highest / lowest
  COLUMNS = 3
  COMPANY_COLUMNS = %w[portfolio_company company investee].freeze
  NONE_YET = "I write notes only from answers in this sitting. Ask me the questions first, then ask for the note."

  Row = Struct.new(:label, :number, :prefix, keyword_init: true)

  # @return [String, nil] the audience, nil when it is not one we write for
  def self.audience_of(value) = AUDIENCES.find { |audience| audience == value.to_s.downcase.strip }

  def initialize(user:, id: nil, on_step: nil, session: nil, about: nil, audience: "internal")
    @user = user
    @on_step = on_step
    @session = session
    @about = about.to_s.squish.truncate(120)
    @audience = self.class.audience_of(audience) || "internal"
    @today = Time.zone.today
    @sheet = JarvisReviewPack::Sheet.new(@today)
  end

  # @return [JarvisReviewPack::Pack, nil] nil when the sitting holds no lookup (it may have expired since the note was asked for)
  def build
    held = JarvisResultCache.entries(@session)
    return nil if held.empty?

    @drawn = drawn_refs
    entries = chosen(held)
    @on_step&.call("Reading the answers from this sitting")
    overview_flags(entries, held.size)
    @on_step&.call("Working out totals and changes")
    entries.each { |ref, entry| lookup_flags(ref, entry) }
    @on_step&.call("Checking the figures")
    JarvisReviewPack::Pack.new(kind: "note", id: nil, subject: "note on #{@about.presence || 'this sitting'} for #{@audience}", as_of: data_date,
                               sections: SECTIONS.fetch(@audience), facts: @sheet.facts, flags: @sheet.ordered_flags, audience: @audience,
                               about: @about, data_as_of: data_as_of_line)
  end

  private

  # The lookups the user drew on screen come first; with a topic, only the lookups whose name shares a word with it (else all of them)
  def chosen(held)
    words = @about.downcase.scan(/[a-z]{3,}/).map { |word| word.delete_suffix("s") }
    related = held.select { |_ref, entry| entry["tool"].to_s.split("_").map { |w| w.delete_suffix("s") }.intersect?(words) }
    list = related.presence || held
    list.sort_by { |ref, _entry| @drawn.include?(ref) ? 0 : 1 }.first(MAX_LOOKUPS)
  end

  # The lookup refs behind the tables, charts and tiles drawn this sitting
  def drawn_refs
    JarvisDrawnScreens.in_order(@session).filter_map { |spec| JarvisDrawnScreens.screen(@session, spec["call_ref"])&.dig("call_ref") }.compact
  end

  def data_date
    @fetched.presence&.max || @today
  end

  def data_as_of_line
    line = "Data as of #{I18n.l(data_date, format: :long)}"
    line += "; latest KPI period #{I18n.l(@newest_period, format: :long)}" if @newest_period
    line
  end

  def text_of(id) = JarvisReviewPack.display(@sheet.facts.find { |fact| fact[:id] == id }, date_format: :long)

  def chase_section = @audience == "internal" ? "Points to chase" : "Notes on the data"

  def label_of(entry) = entry["tool"].to_s.delete_prefix("list_").delete_prefix("get_").humanize

  def overview_flags(entries, held_count)
    @fetched = entries.filter_map { |_ref, entry| Time.zone.parse(entry["fetched_at"].to_s)&.to_date }
    names = entries.map { |_ref, entry| label_of(entry) }.uniq
    count = @sheet.fact("Answers this note is written from", entries.size)
    ids = [count]
    if held_count > entries.size
      ids << @sheet.fact("Answers held in this sitting", held_count)
      names << "and #{held_count - entries.size} more not used"
    end
    ids << @sheet.fact("Answers drawn on screen", entries.count { |ref, _| @drawn.include?(ref) })
    @sheet.flag("low", "Overview", "Written from #{entries.size} of #{held_count} answers in this sitting: #{names.join(', ')}.", ids)
  end

  def lookup_flags(ref, entry)
    rows = Array(entry["rows"]).grep(Hash)
    return if rows.empty?

    label = label_of(entry)
    complete = !entry["cut"] && entry["total"].to_i <= rows.size
    read_flags(label, rows, entry) unless complete
    if kpi?(entry)
      kpi_flags(label, rows)
    else
      column_flags(ref, label, entry, rows, complete)
    end
  end

  def read_flags(label, rows, entry)
    read = @sheet.fact("Rows read: #{label}", rows.size)
    total = @sheet.fact("Rows found: #{label}", entry["total"].to_i)
    @sheet.flag("low", "Notes on the data", "Only #{rows.size} of #{entry['total'].to_i} #{label.downcase} rows were read, so no total or ranking covers all of them.", [read, total])
  end

  # --- tables of rows: totals, highest and lowest -------------------------------------------------------------------------

  def column_flags(_ref, label, entry, rows, complete)
    name_column = (entry["columns"] - numeric_columns(rows, entry["columns"])).find { |column| rows.all? { |row| row[column].to_s !~ JarvisAnswerTable::ISO_DATE } }
    numeric_columns(rows, entry["columns"]).first(COLUMNS).each do |column|
      read = rows.filter_map { |row| (amount = JarvisAnswerTable.amount_of(row[column])) && Row.new(label: row[name_column].to_s, number: amount[:number], prefix: amount[:prefix]) }
      blank = rows.size - read.size
      blank_flag(label, column, blank, rows.size) if blank.positive?
      next if read.empty?

      total_flag(label, column, read) if complete
      extremes_flag(label, column, read) if complete && read.size > 1 && name_column
    end
  end

  # Columns whose every non-blank value is a number or an amount; ids are not figures to a reader
  def numeric_columns(rows, columns)
    columns.select do |column|
      values = rows.pluck(column).reject { |value| value.to_s.strip.empty? }
      values.any? && !column.match?(/(\A|_)id\z/) && values.all? { |value| JarvisAnswerTable.amount_of(value) }
    end
  end

  def blank_flag(label, column, blank, size)
    ids = [@sheet.fact("Rows with no #{column.humanize.downcase}: #{label}", blank), @sheet.fact("Rows read: #{label}", size)]
    @sheet.flag("medium", chase_section, "#{blank} of #{size} #{label.downcase} rows have no #{column.humanize.downcase}.", ids)
  end

  # Only money (a currency prefix) is added up, and only in one currency
  def total_flag(label, column, read)
    prefixes = read.map(&:prefix).uniq
    return unless prefixes.size == 1 && prefixes.first && (currency = JarvisAnswerTable.currency_for(prefixes.first))

    id = @sheet.fact("Total #{column.humanize.downcase}: #{label}", read.sum(&:number).to_f, unit: "currency", currency: currency)
    @sheet.flag("low", "Performance", "Total #{column.humanize.downcase} across #{read.size} #{label.downcase} rows is #{text_of(id)}.", [id])
  end

  def extremes_flag(_label, column, read)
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

  Point = Struct.new(:date, :number, :prefix, keyword_init: true)
  Move = Struct.new(:company, :metric, :previous, :latest, :percent, keyword_init: true) do
    def change = latest.number - previous.number
  end

  def kpi_flags(label, rows)
    company_column = (rows.first.keys & COMPANY_COLUMNS).first
    series = kpi_series(rows, company_column)
    return if series.empty?

    newest = series.values.map { |points| points.last.date }.max
    @newest_period = [@newest_period, newest].compact.max
    kpi_overview(label, series, newest)
    moves = series.filter_map { |(company, metric), points| move_of(company, metric, points) if points.size > 1 }
    move_flags(moves)
    single_period_flag(series)
    behind_flags(series, newest)
  end

  # { [company, metric] => [Point oldest..newest] }; one value a period (the last one read), rows with no date or no number left out
  def kpi_series(rows, company_column)
    rows.group_by { |row| [row[company_column].to_s, row["name"].to_s] }.filter_map do |key, group|
      points = group.filter_map do |row|
        date = JarvisPeriodOrder.parse(row["as_of"])
        amount = JarvisAnswerTable.amount_of(row["value"])
        Point.new(date: date, number: amount[:number], prefix: amount[:prefix]) if date && amount
      end
      [key, points.index_by(&:date).values.sort_by(&:date)] if points.any?
    end.to_h
  end

  def kpi_overview(label, series, newest)
    companies = @sheet.fact("Companies with KPIs: #{label}", series.keys.map(&:first).uniq.size)
    metrics = @sheet.fact("Company metrics with KPIs: #{label}", series.size)
    period = @sheet.fact("Newest KPI period: #{label}", newest.iso8601, unit: "date")
    @sheet.flag("low", "Overview", "#{text_of(metrics)} company metrics across #{text_of(companies)} companies; the newest reported period is #{text_of(period)}.", [companies, metrics, period])
  end

  def move_of(company, metric, points)
    previous, latest = points.last(2)
    percent = previous.number.zero? ? nil : ((latest.number - previous.number) / previous.number.abs * 100).round(1)
    Move.new(company: company, metric: metric, previous: previous, latest: latest, percent: percent)
  end

  # The biggest moves first (by percentage, moves with no percentage after them); the rest are counted
  def move_flags(moves)
    return if moves.empty?

    ranked = moves.sort_by { |move| [move.percent ? -move.percent.abs : 1, -move.change.abs, move.company, move.metric] }
    ranked.first(NAMED).each { |move| move_flag(move) }
    return unless ranked.size > NAMED

    shown = @sheet.fact("KPI changes described", NAMED)
    found = @sheet.fact("KPI changes found", ranked.size)
    @sheet.flag("low", "Notes on the data", "#{NAMED} of #{ranked.size} KPI changes are described, the largest by percentage.", [shown, found])
  end

  def move_flag(move)
    currency = move.latest.prefix && JarvisAnswerTable.currency_for(move.latest.prefix)
    unit = currency ? "currency" : "number"
    name = "#{move.metric} at #{move.company}".strip
    latest = @sheet.fact("#{name}, latest", move.latest.number.to_f, unit: unit, currency: currency)
    previous = @sheet.fact("#{name}, previous period", move.previous.number.to_f, unit: unit, currency: currency)
    dates = [@sheet.fact("#{name}, previous period date", move.previous.date.iso8601, unit: "date"), @sheet.fact("#{name}, latest period date", move.latest.date.iso8601, unit: "date")]
    word = if move.change.positive? then "rose"
           elsif move.change.negative? then "fell"
           else "was unchanged"
           end
    ids = [previous, latest, *dates]
    text = "#{name} #{word}"
    if move.change.nonzero?
      ids << @sheet.fact("#{name}, #{move.change.positive? ? 'rise' : 'fall'}", move.change.abs.to_f, unit: unit, currency: currency)
      if move.percent
        ids << @sheet.fact("#{name}, #{move.change.positive? ? 'rise' : 'fall'} in percent", move.percent.abs.to_f, unit: "percent")
        text += " #{text_of(ids.last)}"
      end
    end
    text += " from #{text_of(previous)} (#{text_of(dates.first)}) to #{text_of(latest)} (#{text_of(dates.last)})."
    severity = move.percent && move.percent <= -FALL_PERCENT ? "medium" : "low"
    @sheet.flag(severity, "Performance", text, ids)
  end

  def single_period_flag(series)
    single = series.select { |_key, points| points.size == 1 }.keys
    return if single.empty?

    ids = [@sheet.fact("Company metrics with one period only", single.size), @sheet.fact("Company metrics with KPIs", series.size)]
    named = @audience == "internal" ? " Named: #{single.first(NAMED).map { |company, metric| "#{metric} at #{company}" }.join(', ')}." : ""
    @sheet.flag("low", chase_section, "#{single.size} of #{series.size} company metrics have a single period, so no change against a previous period can be shown.#{named}", ids)
  end

  # Companies whose latest period is older than the newest period any company reported
  def behind_flags(series, newest)
    latest_by_company = series.group_by { |(company, _metric), _points| company }.transform_values { |list| list.map { |_key, points| points.last.date }.max }
    behind = latest_by_company.select { |_company, date| date < newest }.sort_by { |company, date| [date, company] }
    return if behind.empty?

    count = @sheet.fact("Companies behind the newest period", behind.size)
    if @audience == "investors"
      @sheet.flag("low", "Notes on the data", "#{text_of(count)} of #{latest_by_company.size} companies have not yet reported the newest period.", [count, @sheet.fact("Companies with KPIs", latest_by_company.size)])
      return
    end

    behind.first(NAMED).each do |company, date|
      days = @sheet.fact("Days behind the newest period, #{company}", (newest - date).to_i, unit: "days")
      last = @sheet.fact("Latest period reported, #{company}", date.iso8601, unit: "date")
      @sheet.flag("medium", "Points to chase", "#{company} has not reported past #{text_of(last)}, #{text_of(days)} before the newest period in the data.", [last, days])
    end
    return unless behind.size > NAMED

    @sheet.flag("low", "Points to chase", "#{NAMED} of #{behind.size} companies behind the newest period are named.", [@sheet.fact("Companies named", NAMED), count])
  end
end
