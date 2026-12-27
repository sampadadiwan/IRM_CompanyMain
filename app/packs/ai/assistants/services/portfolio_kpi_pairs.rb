# frozen_string_literal: true

# One KPI against another across the portfolio companies, one row for each company with both figures: what a scatter chart is drawn from
# (compare_kpi_against_kpi). "Plot EBITDA margin against revenue growth for my companies."
#
# Why it exists (Dec 27, 2026): compare_portfolio_kpis returns a row for each KPI, so nothing could be plotted against anything but time, and
# a model pairing the rows itself could set June's margin against September's revenue.
#
# Both figures of a row are always of the same period. Which period is "latest" is chosen as it is there (PortfolioKpiComparison::LATEST). "<KPI> growth"
# is its change on the same period a year earlier. Every figure is PortfolioKpiComparison's: nothing is fetched or divided here.
class PortfolioKpiPairs
  GROWTH = /\A(?<kpi>.+?) growth\z/i
  # How far back a company's newest period with both figures is looked for, when each company is at its own date
  LOOK_BACK = 4
  PLAIN = "number"
  # Nothing is ranked here
  UNRANKED = /Not ranked: [^.]*\./

  # One axis: what was asked for, the KPI it is read from, whether it is that KPI's growth
  Axis = Struct.new(:asked, :kpi, :growth, keyword_init: true)

  def initialize(user:, x_kpi:, y_kpi:, latest: nil, **narrowed)
    @user = user
    @x, @y = [x_kpi, y_kpi].map { |name| axis(name.to_s.squish) }
    @latest = latest
    @narrowed = narrowed
  end

  # @return [Array<Hash>, Hash] the rows, or { error: } in words the model can act on
  def call
    return { error: "Name two KPIs, x_kpi and y_kpi." } if [@x, @y].any? { |one| one.kpi.blank? }
    return { error: "Name two different KPIs." } if @x.asked.casecmp?(@y.asked)

    comparison = PortfolioKpiComparison.new(user: @user, kpis: [@x.kpi, @y.kpi].uniq(&:downcase), latest: @latest, compare_with: ("year_ago" if @x.growth || @y.growth),
                                            periods: (LOOK_BACK if @latest == "each_company"), **@narrowed)
    found = comparison.call
    return found if found.is_a?(Hash) || found.empty?

    @labels = comparison.labels
    @apart = comparison.apart
    rows = found.group_by { |row| [row[:portfolio_company_id], row[:portfolio_company]] }.map { |(id, name), same| pair(id, name, same) }
    keep_one_unit(rows).sort_by { |row| [row[:on_chart] ? 0 : 1, -(row[:x_value] || 0), row[:portfolio_company]] }
  end

  private

  def axis(name)
    kpi = name[GROWTH, :kpi]
    Axis.new(asked: name, kpi: kpi || name, growth: kpi.present?)
  end

  def pair(id, name, rows)
    # The KPI's own spelling, which may differ from the question's
    across, up = [@x, @y].map { |one| rows.select { |row| row[:name].casecmp?(label(one)) } }
    dated = across.filter_map { |x| (y = up.find { |other| same_report?(x, other) }) && [x, y] }.select { |both| both.zip([@x, @y]).all? { |row, one| figure(row, one) } }
    x, y = dated.max_by { |both| both.first[:as_of_date] }
    return without(id, name, across.last, up.last) unless x

    { portfolio_company: name, portfolio_company_id: id, as_of: x[:as_of], as_of_date: x[:as_of_date], period: x[:period],
      x_kpi: title(@x), x_value: figure(x, @x), x_unit: unit(x, @x), y_kpi: title(@y), y_value: figure(y, @y), y_unit: unit(y, @y), on_chart: !@apart.key?(id),
      # The two figures in words, so that they can be said with their units
      reading: "#{said(x, @x)}, #{said(y, @y)}", note: [*[x, y].map { |row| row[:note].to_s.gsub(UNRANKED, "").squish }, ("Not on the chart: #{@apart[id]}." if @apart.key?(id))].compact_blank.uniq.join(" ").presence, view_link: ("/investors/#{id}" if id) }
  end

  # Both from one report: a margin for June is never set against September's revenue
  def same_report?(one, other) = one[:as_of_date] && one[:as_of_date] == other[:as_of_date] && one[:period] == other[:period]

  def figure(row, one)
    return if row[:unit_doubtful] || row[:value].nil?

    one.growth ? row[:change] : row[:value]
  end

  # A percentage KPI grows in points, everything else in percent
  def unit(row, one) = one.growth ? { "percentage points" => "points" }.fetch(row[:change_unit], "%") : [row[:currency], (row[:unit] unless row[:unit] == PLAIN)].compact_blank.join(" ")

  def label(one) = @labels.fetch(one.kpi) { @labels.find { |asked, _| asked.casecmp?(one.kpi) }&.last || one.kpi }

  def title(one) = one.growth ? "#{label(one)} growth on a year ago" : label(one)

  def said(row, one)
    words = unit(row, one)
    "#{title(one)} #{figure(row, one)}#{words == '%' ? '%' : " #{words}".rstrip}"
  end

  # Named with the reason, never dropped: why it is not on the chart is part of the answer
  def without(id, name, across, up)
    why = [[across, @x], [up, @y]].filter_map { |row, one| "#{title(one)}: #{(row && row[:note]) || 'no figure'}" unless row && figure(row, one) }
    why = ["Its two figures are not of the same period."] if why.empty?
    { portfolio_company: name, portfolio_company_id: id, as_of: nil, as_of_date: nil, period: nil, x_kpi: title(@x), x_value: nil, x_unit: nil, y_kpi: title(@y),
      y_value: nil, y_unit: nil, on_chart: false, reading: nil, note: why.uniq.join(" "), view_link: ("/investors/#{id}" if id) }
  end

  # Crores and millions of an unknown currency cannot share an axis: the unit most companies report in is drawn, the others are named
  def keep_one_unit(rows)
    both = rows.select { |row| row[:on_chart] }
    %i[x_unit y_unit].each do |column|
      main = both.pluck(column).tally.max_by { |unit, n| [n, unit] }&.first
      both.reject { |row| row[column] == main }.each do |row|
        row[:on_chart] = false
        row[:note] = [row[:note], "Not on the chart: #{row[column == :x_unit ? :x_kpi : :y_kpi]} is in #{row[column].presence || 'no unit'}, not #{main.presence || 'a plain number'}."].compact.join(" ")
      end
    end
    rows
  end
end
