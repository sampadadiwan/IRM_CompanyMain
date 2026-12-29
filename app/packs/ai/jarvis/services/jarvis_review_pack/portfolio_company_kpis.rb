# frozen_string_literal: true

# What the company review says about each KPI as a figure (latest value and period end, the previous one, the change) and how the
# valuation moves sit against revenue and EBITDA. Every number is worked out here in Ruby and cited as a fact; nothing is left to the writer.
# Used by JarvisReviewPack::PortfolioCompany (needs @sheet, @today and helpers of PortfolioReading).
module JarvisReviewPack::PortfolioCompanyKpis # rubocop:disable Style/ClassAndModuleChildren
  # Which way is better when the firm's own rule (rag_direction) is not set, by the standard or reported name
  HIGHER_IS_BETTER = ["revenue", "sales", "income", "gmv", "arr", "mrr", "ebitda", "pat", "profit", "net profit", "gross margin", "ebitda margin",
                      "margin", "cash", "customers", "users", "aum"].freeze
  LOWER_IS_BETTER = ["burn", "cash burn", "debt", "churn", "cac", "dso", "loss"].freeze
  # A move this far (percent, or percentage points for a percent KPI) the wrong way is worth a question (medium); smaller is low
  # Now setting(:kpi_wrong_way_percent), from the firm's review template; the default is in config/jarvis_review_settings.yml
  WRONG_WAY_POINTS = 5
  # KPIs stated as figures when nothing is wrong with them
  KPI_FIGURES = 10
  # Revenue and EBITDA are what a valuation should follow
  VALUATION_DRIVERS = %w[revenue sales ebitda].freeze
  # Both sides moved this much (percent) before a valuation and a KPI are called opposed or in step
  CROSS_CHECK_PERCENT = 10

  # Headline KPIs first in the table
  HEADLINE = %w[revenue sales ebitda pat net profit].freeze
  REVENUE_NAMES = %w[revenue sales].freeze
  EBITDA_NAMES = %w[ebitda].freeze
  KPI_TABLE_ROWS = 20
  TREND_PERIODS = 8
  # A "year before" report may be dated a few days off the exact anniversary
  YEAR_TOLERANCE_DAYS = 20

  private

  def kpi_section = JarvisReviewPack::PortfolioCompany::SECTIONS[3]

  def valuation_section = JarvisReviewPack::PortfolioCompany::SECTIONS[1]

  def kpi_direction(row)
    set = row["rag_direction"].presence
    return set if set

    [row["standard_kpi_name"], row["name"]].compact_blank.each do |name|
      key = name.to_s.strip.downcase
      return "higher_is_better" if HIGHER_IS_BETTER.include?(key)
      return "lower_is_better" if LOWER_IS_BETTER.include?(key)
    end
    nil
  end

  def kpi_key(row) = (row["standard_kpi_name"].presence || row["name"]).to_s.strip.downcase

  # "900 lakhs", "40%", "12 INR crores" as the company reported it; a number we derived is formatted the same way
  def kpi_text(row, display)
    unit = row["unit"].to_s
    unit = "" if unit == "number" # a plain count reads "2,362,485 orders", not "2362485 number"
    display = grouped_number(display) if display.to_s.match?(/\A-?\d+(\.\d+)?\z/)
    text = unit == "%" ? "#{display.to_s.delete_suffix('%')}%" : [display, unit.presence].compact.join(" ")
    row["data_type"] == "money" && row["currency"].present? ? "#{text} #{row['currency']}" : text
  end

  def plain_number(number) = number.to_d.round(2).to_s("F").delete_suffix(".0").sub(/(\.\d)0\z/, '\1')

  # The same KPI in the newest earlier report: a real previous period with a date. Without one, the change the screen stores is all there is.
  def previous_kpi(row, dated, as_of)
    older = dated.select { |date, r| date < as_of && r["name"] == row["name"] && r["unit"] == row["unit"] && r["currency"] == row["currency"] }
    date, before = older.max_by(&:first)
    return nil unless before

    { date: date, value: before["value"].to_d, text: kpi_text(before, before["display_value"].presence || plain_number(before["value"])) }
  end

  # @return [Hash, nil] value, prior value, how it moved; nil when there is nothing to compare with
  def kpi_movement(row, dated, as_of)
    value = row["value"].to_d
    prior = previous_kpi(row, dated, as_of)
    if prior
      before = prior[:value]
    else
      stored = row["percentage_change"].to_s.delete("%").to_d
      return nil if stored.zero? || stored == -100

      before = value / (1 + (stored / 100))
      prior = { date: nil, value: before, text: kpi_text(row, plain_number(before)) }
    end
    return nil if before.zero?

    { prior: prior, flip: !before.zero? && !value.zero? && (before.negative? != value.negative?),
      percent: ((value - before) / before.abs * 100).round(1).to_f, points: (value - before).to_f.round(1) }
  end

  # A move the firm's own rule calls good is "Going well", not just a statement
  def kpi_move_key(row, move, severity)
    improved = move && severity == "info" && kpi_improved?(row, move)
    "#{improved ? 'kpi_improved' : 'kpi_move'}:#{kpi_key(row)}"
  end

  def kpi_improved?(row, move)
    direction = kpi_direction(row)
    return false if direction.blank? || move[:flip]

    delta = row["data_type"] == "percentage" ? move[:points] : move[:percent]
    delta.to_f.nonzero? && !worse?(direction, delta)
  end

  def kpi_figure_flags(latest, dated)
    @kpi_moves = {}
    latest.each_with_index do |row, index|
      as_of = day(row["as_of"])
      next unless as_of

      move = kpi_movement(row, dated, as_of)
      kpi_figure_flag(row, as_of, move, index < KPI_FIGURES)
    end
  end

  # A figure impossible in its recorded unit (unit_doubtful, see PortfolioAssistantDataManager#kpi_unit_doubtful?) is never quoted; its percent
  # change still stands (both periods carry the same slip) and unit_doubt_flag names it once as a data issue
  def kpi_figure_flag(row, as_of, move, stated)
    name = row["name"]
    now = row["unit_doubtful"] ? nil : kpi_text(row, row["display_value"].presence || plain_number(row["value"]))
    return unless stated || move
    return if row["unit_doubtful"] && !move

    severity, text, extra = move ? kpi_wording(row, move, kpi_direction(row), now, as_of) : ["info", "#{name} is #{now} as of #{I18n.l(as_of, format: :long)}; there is no earlier period to compare it with.", []]
    @kpi_moves[kpi_key(row)] = { name: name, percent: move[:percent], flip: move[:flip] } if move
    return if severity == "info" && !stated

    facts = [@sheet.fact("#{name}: date of the latest report", as_of.iso8601, unit: "date")]
    facts.unshift(@sheet.fact("#{name}: value in the latest report", now, unit: "text")) if now
    facts += kpi_prior_facts(name, move) if move && now
    flag_for(kpi_move_key(row, move, severity), severity, kpi_section, text, facts + extra.map { |label, value, unit| @sheet.fact(label, value, unit: unit) })
  end

  def kpi_prior_facts(name, move)
    prior = move[:prior]
    facts = [@sheet.fact("#{name}: value in the previous period", prior[:text], unit: "text")]
    facts << @sheet.fact("#{name}: date of the previous period", prior[:date].iso8601, unit: "date") if prior[:date]
    facts
  end

  # @return [Array(String, String, Array)] severity, the sentence, and the change as [label, value, unit] triples for the facts
  def kpi_wording(row, move, direction, now, as_of)
    name = row["name"]
    percentage = row["data_type"] == "percentage" && !move[:flip]
    size = percentage ? move[:points].abs : move[:percent]&.abs
    delta = if percentage
              move[:points]
            else
              move[:percent] || (move[:flip] ? move[:points] : 0)
            end
    head = now ? "#{name} is #{now} as of #{I18n.l(as_of, format: :long)}" : "#{name} as of #{I18n.l(as_of, format: :long)} (figure not quoted)"
    tail = if now.nil? then ""
           elsif move[:prior][:date] then " (#{move[:prior][:text]} on #{I18n.l(move[:prior][:date], format: :long)})"
           else " (it was #{move[:prior][:text]})"
           end
    change, extra = kpi_change_words(name, move, percentage, size, direction)
    severity = kpi_move_severity(direction, delta, size, percentage, move[:flip])
    # Only a move that is raised as a point says the firm's rule is missing; on a plain statement it is noise
    note = direction.blank? && severity != "info" ? " (whether higher or lower is better is not set)" : ""
    [severity, "#{head}, #{change} on the previous period#{tail}#{note}.", extra]
  end

  def kpi_change_words(name, move, percentage, size, direction)
    return ["unchanged", []] if size.to_d.zero? && !move[:flip]

    if move[:flip]
      loss = move[:points].negative?
      word = if direction == "higher_is_better"
               loss ? "a loss" : "a profit"
             else
               (loss ? "negative" : "positive")
             end
      return ["turned to #{word}", []]
    end
    up = (percentage ? move[:points] : move[:percent]).positive?
    return ["#{up ? 'up' : 'down'} #{size} percentage points", [["#{name}: change on the previous period in percentage points", size, "count"]]] if percentage

    ["#{up ? 'up' : 'down'} #{size}%", [["#{name}: change on the previous period", size, "percent"]]]
  end

  # In the better direction: a plain statement. The wrong way by the margin: a question; less than that: noted. No direction: today's rule, a fifth.
  def kpi_move_severity(direction, delta, size, percentage, flip)
    return (size.to_d.abs >= JarvisReviewPack::PortfolioCompany::MOVE_PERCENT || flip ? "low" : "info") if direction.blank?
    return "info" unless worse?(direction, delta)

    if flip || size.to_d >= (percentage ? WRONG_WAY_POINTS : setting(:kpi_wrong_way_percent))
      "medium"
    else
      "low"
    end
  end

  # One data issue for the latest report: the KPIs whose figures are impossible in their recorded unit
  def unit_doubt_flag(latest)
    doubtful = latest.select { |row| row["unit_doubtful"] }
    return if doubtful.empty?

    facts = [@sheet.fact("KPIs in the latest report that look wrong in their recorded unit", doubtful.size), @sheet.fact("KPIs in the latest report", latest.size)]
    names, extra = names_text(doubtful.pluck("name").uniq)
    flag_for("kpi_unit_doubtful", "high", kpi_section, "#{doubtful.size} of #{latest.size} KPIs in the latest report are impossible in their recorded unit (most likely entered " \
                                                       "in rupees under a KPI set to crores, or as 45 for 45%): #{names}. Their figures are not quoted until the unit is corrected; their changes " \
                                                       "between periods still hold.", facts + extra)
  end

  # ---- Valuation against the KPIs ---------------------------------------------------------------------------------------------------

  # A valuation that went one way while revenue or EBITDA went the other is a question; one that moved with them is a plain statement.
  def valuation_cross_checks
    return if @valuation_moves.blank? || @kpi_moves.blank?

    drivers = @kpi_moves.values_at(*VALUATION_DRIVERS).compact.select { |m| m[:percent] && !m[:flip] }
    @valuation_moves.each do |move|
      against = drivers.find { |m| m[:percent].abs >= CROSS_CHECK_PERCENT && m[:percent].negative? != move[:change].negative? }
      with = drivers.find { |m| m[:percent].abs >= CROSS_CHECK_PERCENT && m[:percent].negative? == move[:change].negative? }
      cross_check_flag(move, against, true) if against
      cross_check_flag(move, with, false) if with && !against
    end
  end

  def cross_check_flag(move, kpi, opposed)
    verb = move[:change].negative? ? "down" : "up"
    kpi_verb = kpi[:percent].negative? ? "fell" : "rose"
    facts = [@sheet.fact("#{move[:instrument]}: change in value per share since the previous valuation", move[:change].abs, unit: "percent"),
             @sheet.fact("#{kpi[:name]}: change on the previous period", kpi[:percent].abs, unit: "percent")]
    if opposed
      flag_for("valuation_vs_kpi", "medium", valuation_section, "Valuation #{verb} #{move[:change].abs}% while #{kpi[:name]} #{kpi_verb} #{kpi[:percent].abs}% — ask what the valuation rests on.", facts)
    else
      flag_for("valuation_with_kpi", "info", valuation_section, "Valuation #{verb} #{move[:change].abs}% and #{kpi[:name]} #{kpi_verb} #{kpi[:percent].abs}%: the two move the same way.", facts)
    end
  end

  # ---- The KPI layout: table and trends, from the rows the KPI read already returned (no extra tool call) ---------------------------

  def kpi_tiles
    return unless @kpi_dated

    layout = @sheet.layout
    revenue = actual_latest.find { |r| REVENUE_NAMES.include?(kpi_key(r)) }
    layout.tile("Latest revenue", revenue_tile_value(revenue), sub: revenue_tile_sub(revenue), tone: revenue && revenue["unit_doubtful"] ? "warn" : "neutral") if revenue
    overdue = @kpi_age > JarvisReviewPack::PortfolioCompany::KPI_OVERDUE_BY_PERIOD.fetch(@kpi_dated.first.last["period"].to_s, JarvisReviewPack::PortfolioCompany::KPI_OVERDUE_DAYS)
    layout.tile("Last KPI report", JarvisReviewFormat.date(@kpi_latest_date), sub: "#{@kpi_age} days ago", tone: overdue ? "warn" : "good")
    date = valuation_date
    layout.tile("Last valuation", JarvisReviewFormat.date(date), sub: "#{(@today - date).to_i} days ago", tone: date < stale_cutoff ? "warn" : "neutral") if date
  end

  # A figure impossible in its unit is never printed, in any tile or table
  def revenue_tile_value(row) = row["unit_doubtful"] ? "—" : kpi_text(row, row["display_value"].presence || plain_number(row["value"]))

  def revenue_tile_sub(row)
    return "unit looks wrong in the records" if row["unit_doubtful"]

    change = year_change_text(row)
    change == "–" ? nil : "#{change} on the year before"
  end

  def actual_rows = @kpi_dated.reject { |_, r| r["tag_list"].to_s.include?("Budget") }

  # One row per KPI at the newest actual date (the later entry wins if a date was entered twice)
  def actual_latest
    @actual_latest ||= begin
      rows = actual_rows
      newest = rows.map(&:first).max
      rows.select { |date, _| date == newest }.map(&:last).group_by { |r| r["name"] }.values.map { |list| list.max_by { |r| r["id"].to_i } }
    end
  end

  def kpi_year_before(row)
    as_of = day(row["as_of"])
    target = as_of << 12
    candidates = actual_rows.select { |date, r| r["name"] == row["name"] && r["unit"] == row["unit"] && (date - target).abs <= YEAR_TOLERANCE_DAYS }
    candidates.min_by { |date, r| [(date - target).abs, -r["id"].to_i] }&.last
  end

  # When the year before was not read (the KPI read covers 12 months), the change is on the previous report, and the comment says so
  def kpi_previous_report(row)
    as_of = day(row["as_of"])
    actual_rows.select { |date, r| date < as_of && r["name"] == row["name"] && r["unit"] == row["unit"] }.max_by { |date, r| [date, r["id"].to_i] }&.last
  end

  def kpi_budget(row)
    as_of = day(row["as_of"])
    @kpi_dated.find { |date, r| date == as_of && r["name"] == row["name"] && r["tag_list"].to_s.include?("Budget") }&.last
  end

  # "+12.4%", "-3.0 pts", "Turned to a loss": the change of a figure on an earlier one; "–" when there is nothing to compare with
  def layout_change(row, base)
    return "–" unless base

    value = row["value"].to_d
    was = base["value"].to_d
    return JarvisReviewFormat.points(value - was) if row["data_type"] == "percentage"
    return "–" if was.zero?
    return value.negative? ? "Turned to a loss" : "Turned to a profit" if !value.zero? && value.negative? != was.negative?

    JarvisReviewFormat.percent((value - was) / was.abs * 100, signed: true)
  end

  def year_change_text(row) = layout_change(row, kpi_year_before(row))

  def kpi_table
    return unless @kpi_dated

    rows = sorted_kpi_rows
    lines = rows.first(KPI_TABLE_ROWS).map { |row| kpi_table_row(row) }
    @sheet.layout.table("KPIs, report to #{JarvisReviewFormat.date(@kpi_latest_date)}",
                        ["KPI", { label: "Latest", num: true }, { label: "Year before", num: true }, { label: "Change", num: true }, { label: "vs budget", num: true }, "Comment"],
                        lines, total: rows.size)
  end

  def sorted_kpi_rows
    actual_latest.sort_by { |r| [HEADLINE.index(kpi_key(r)) || 99, r["name"].to_s] }
  end

  def kpi_table_row(row)
    before = kpi_year_before(row)
    earlier = before || kpi_previous_report(row)
    doubtful = row["unit_doubtful"]
    red = row["rag_status"].to_s.casecmp?("red")
    { cells: [row["name"], kpi_figure_text(row), before ? kpi_figure_text(before) : "–", layout_change(row, earlier), budget_text(row), kpi_comment(row, earlier, red, year: !before.nil?)],
      tone: kpi_row_tone(red, doubtful) }.compact
  end

  def kpi_row_tone(red, doubtful)
    return "bad" if red

    doubtful ? "warn" : nil
  end

  def kpi_figure_text(row) = row["unit_doubtful"] ? "—" : kpi_text(row, row["display_value"].presence || plain_number(row["value"]))

  def budget_text(row)
    plan = kpi_budget(row)
    return "–" unless plan && !plan["value"].to_d.zero?

    layout_change(row, plan)
  end

  def kpi_comment(row, before, red, year: true)
    notes = []
    notes << "Unit looks wrong — not quoted" if row["unit_doubtful"]
    notes << year_phrase(row, before, year ? "year on year" : "on the previous report") if before
    notes << "Red on the firm's own rule" if red
    notes.compact.join("; ")
  end

  def year_phrase(row, before, against)
    change = layout_change(row, before)
    return change if change.start_with?("Turned")
    return nil if change == "–"

    unit = row["data_type"] == "percentage" ? "pts" : "%"
    amount = change.delete("+-").delete_suffix(" pts").delete_suffix("%")
    "#{change.start_with?('-') ? 'Down' : 'Up'} #{amount}#{unit == '%' ? '%' : ' pts'} #{against}"
  end

  # What the trends plot: how revenue moved on the previous period and EBITDA margin. Both are ratios, so a figure in the wrong unit
  # never shows up as a number
  def kpi_trends
    return unless @kpi_dated

    revenue = trend_series(REVENUE_NAMES)
    ebitda = trend_series(EBITDA_NAMES)
    growth = revenue.each_cons(2).filter_map { |(_, was), (date, now)| [JarvisReviewFormat.date(date), (now - was) / was.abs * 100] unless was.zero? }
    @sheet.layout.trend("Revenue, change on the previous period", growth, suffix: "%")
    margin = revenue.filter_map { |date, value| (other = ebitda.to_h[date]) && !value.zero? && [JarvisReviewFormat.date(date), other / value * 100] }
    @sheet.layout.trend("EBITDA margin", margin, suffix: "%", note: "EBITDA divided by revenue")
  end

  # [[date, value]] oldest first, one per date, for a KPI of the first matching name, in one unit. The values are full amounts: revenue
  # may be reported in crores and EBITDA in lakhs, and the margin divides one by the other
  def trend_series(names)
    rows = actual_rows.select { |_, r| names.include?(kpi_key(r)) }
    unit = rows.max_by(&:first)&.last&.values_at("unit", "currency")
    scale = KpiWorkbookReader::DENOMINATION_MULTIPLIERS.fetch(unit&.first.to_s, 1)
    rows.select { |_, r| r.values_at("unit", "currency") == unit }.group_by(&:first).map { |date, list| [date, list.map(&:last).max_by { |r| r["id"].to_i }["value"].to_d * scale] }
        .sort_by(&:first).last(TREND_PERIODS)
  end
end
