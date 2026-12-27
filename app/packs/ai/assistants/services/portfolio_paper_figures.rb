# frozen_string_literal: true

# The KPI figures written in one paper, as full amounts with the period each is for. No model reads them: a table is found by its heading row
# ("KPI | This quarter | Prior quarter"), a column by its heading ("Q4 FY26"), and a figure by its unit ("Rs 6.05 Cr").
#
# What cannot be placed for certain is left out rather than guessed: a column of percentages or of a whole year, a month's column in a quarterly
# paper, a row whose cells do not match the headings. So a paper laid out another way gives no figures, and PortfolioPaperCheck says so.
class PortfolioPaperFigures
  # `rounding` is half of the last digit written: 6.05 crore may be anything from 6.045 to 6.055
  Figure = Struct.new(:name, :date, :amount, :rounding, :percent, :unit_said, :written, keyword_init: true)

  FIRST_HEADING = /\A(kpi|metric|line item|particulars|indicator)s?\z/i
  THIS_PERIOD = /\A(this|current|latest) (quarter|month|half[ -]year|period)\z/i
  LAST_PERIOD = /\A(prior|previous|last|preceding) (quarter|month|half[ -]year|period)\z/i
  QUARTER = /\AQ[1-4]\s*(FY|CY)?\s*'?\d{2,4}\z/i
  MONTH = /\A[A-Z][a-z]{2,8}[ '-]+\d{2,4}\z/
  AMOUNT = /\A(?<open>\()?(?<currency>rs\.?|inr|₹|us\$|usd|\$|€|eur|£|gbp)?\s*(?<number>-?\d[\d,]*(?:\.(?<decimals>\d+))?)\s*(?<unit>crores?|cr|millions?|mn|m|lakhs?|lacs?|l|thousands?|k|billions?|bn|%)?\.?\)?\z/i
  MULTIPLIERS = { "cr" => 10_000_000, "crore" => 10_000_000, "mn" => 1_000_000, "m" => 1_000_000, "million" => 1_000_000, "l" => 100_000, "lakh" => 100_000, "lac" => 100_000,
                  "k" => 1000, "thousand" => 1000, "bn" => 1_000_000_000, "billion" => 1_000_000_000 }.freeze
  # "Outlet Count: 93 (prior 92); Orders: 2,151,948 (prior 2,533,864)."
  IN_TEXT = %r{(?:\A|[;.]\s+)(?<name>[A-Z][A-Za-z&/ -]{2,40}):\s*(?<now>-?\d[\d,]*(?:\.\d+)?)\s*\(prior\s+(?<before>-?\d[\d,]*(?:\.\d+)?)\)}

  # @param paper [PortfolioPaperReader::Paper]
  # @param fiscal_start [Integer] the month the company's financial year starts in: "Q4 FY26" is another quarter for each
  def initialize(paper, fiscal_start:)
    @paper = paper
    @fiscal_start = fiscal_start
    @months = PortfolioPeriodGaps::MONTHS[paper.period]
  end

  # @return [Array<Figure>] one for each KPI and period, the first time it is written
  def call
    return [] unless @months && @paper.period_end

    @paper.pages.flat_map { |page| [*from_tables(page), *from_text(page)] }.uniq { |figure| [figure.name.downcase, figure.date] }
  end

  private

  def from_tables(page)
    dates = nil
    page.to_s.lines.flat_map do |line|
      name, *cells = line.strip.split(/\s{2,}/)
      next [] if name.nil? || cells.empty?

      if name.match?(FIRST_HEADING)
        dates = cells.map { |heading| date_of(heading.squish) }
        next []
      end
      # A row with a cell missing cannot be placed under its headings
      next [] unless dates && cells.size == dates.size

      cells.zip(dates).filter_map { |cell, date| figure(name, date, cell) if date }
    end
  end

  # The lines of a paragraph are joined first: a sentence is cut wherever the page ended
  def from_text(page)
    page.to_s.split(/\n\s*\n/).flat_map do |block|
      block.squish.to_enum(:scan, IN_TEXT).flat_map do
        match = Regexp.last_match
        [figure(match[:name], @paper.period_end, match[:now]), figure(match[:name], before_this, match[:before])].compact
      end
    end
  end

  # @return [Date, nil] nil for a heading that is not one period of the paper's own length
  def date_of(heading)
    return @paper.period_end if heading.match?(THIS_PERIOD)
    return before_this if heading.match?(LAST_PERIOD)
    return unless (@months == 3 && heading.match?(QUARTER)) || (@months == 1 && heading.match?(MONTH))

    KpiDateUtils.parse_period(heading, fiscal_year_start_month: @fiscal_start, raise_error: false)&.to_date
  end

  def before_this = (@paper.period_end << @months).end_of_month

  def figure(name, date, cell)
    match = AMOUNT.match(cell.strip)
    return unless match

    unit = match[:unit].to_s.downcase
    percent = unit == "%"
    # "crores" and "crore" are one unit; "k" and "l" have no plural
    times = percent ? BigDecimal("0.01") : MULTIPLIERS.fetch(unit.delete_suffix("s"), 1)
    number = match[:number].delete(",").to_d
    # An accountant's (1.14) is a loss
    number = -number if match[:open] && number.positive?
    Figure.new(name: name.squish, date:, amount: number * times, rounding: (BigDecimal(10)**-match[:decimals].to_s.length) / 2 * times, percent:,
               unit_said: unit.present? || match[:currency].present?, written: cell.squish)
  end
end
