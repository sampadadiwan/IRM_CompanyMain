# frozen_string_literal: true

# The one extra row "across the portfolio": the total, average or median of the companies' figures for a period (compare_portfolio_kpis,
# combine). Only figures in one unit and currency are combined, and the note names every company that is left out and why, so a total
# of five companies is never read as the total of thirteen.
class PortfolioKpiCombined
  MODES = %w[total average median].freeze
  MAX_NAMED = 4

  # @param mode [String]
  # @param signature [Array] the unit most companies report in (Point#signature)
  # @param companies [Hash{Integer => String}] everyone who was asked about
  # @param tolerance [Integer] days within which two period ends are the same period
  # @param waiting [Hash{Integer => Date}] company id => the newest period whose figure is in and not approved yet
  # @param any_date [Boolean] one figure for each company, each at its own date, combined into one row that says so
  # @param same_companies [Boolean] only companies with a usable figure in every period, so that a change is trading and never who reported
  # @param compared [Boolean] the figures are set against earlier ones
  def initialize(mode, signature, companies, tolerance: 0, waiting: {}, any_date: false, same_companies: false, compared: false)
    @any_date = any_date
    @same_companies = same_companies
    @compared = compared
    @tolerance = tolerance
    @waiting = waiting
    @mode = mode
    @signature = signature
    @companies = companies
  end

  # @param rows [Array<Hash>] rows still carrying :point and :base (PortfolioKpiComparison#row)
  # @return [Array<Hash>] { as_of:, value:, base:, point:, label:, note: } per period, oldest first; values in the reported unit
  def call(rows)
    groups = by_period(rows.select { |row| row[:point] })
    keep = in_every(groups) if @same_companies
    found = groups.filter_map do |as_of, same|
      used = same.select { |row| usable?(row[:point]) && (keep.nil? || keep.include?(row[:portfolio_company_id])) }
      # One company is not a portfolio
      next if used.size < 2

      bases = used.map { |row| row[:base] }
      { as_of:, point: used.first[:point], value: worked_out(used.map { |row| row[:point].value }),
        # Set against the earlier period only when every company has both, or growth would come from who reported
        base: (worked_out(bases.map(&:value)) if bases.all? { |base| base && base.signature == @signature }),
        label: "#{@mode.capitalize} of #{used.size} companies", companies: used.size, note: [other_middle(used), keep ? same_note(keep, groups) : note(used, same), dates_note(used), like_for_like(used)].compact.join(" ").presence }
    end
    # Said on the newest row, so that nobody subtracts one total from another
    found.last[:note] = [change_note(found), found.last[:note]].compact.join(" ") if keep && found.many?
    found.many? ? one_label(found) : found
  end

  private

  def usable?(point) = point.signature == @signature && !point.doubtful

  # The companies with a usable figure in every period shown; asked for one period against another, those that have both
  # @return [Array<Integer>]
  # @raise [PortfolioKpiComparison::Refused] when fewer than two have
  def in_every(groups)
    sets = groups.map do |_as_of, same|
      same.select { |row| usable?(row[:point]) && (groups.many? || !@compared || (row[:base] && usable?(row[:base]))) }.pluck(:portfolio_company_id)
    end
    keep = sets.reduce(:&).to_a
    return keep if keep.many?

    raise PortfolioKpiComparison::Refused, "Fewer than two companies have a figure in every one of these periods, so there is no like-for-like #{@mode}. Ask for fewer periods."
  end

  # From the first period shown to the last. In points for a percentage; nothing from a zero or a loss, where a percent would mislead
  def change_note(found)
    first, last = found.values_at(0, -1).pluck(:value)
    dates = "between #{I18n.l(found.first[:as_of])} and #{I18n.l(found.last[:as_of])}"
    return "#{(last - first).round(1).to_f} points #{dates}." if @signature&.first == "percentage"

    "#{((last - first) / first * 100).round(1).to_f}% #{dates}, from #{first.round(2).to_f} to #{last.round(2).to_f}." if first.positive? && !last.negative?
  end

  # Who is in it, and who was left out for missing a period. A company named here may well have a figure in this one
  def same_note(keep, groups)
    known = groups.flat_map(&:last).to_h { |row| [row[:portfolio_company_id], row[:portfolio_company]] }
    dropped = known.except(*keep).values
    never = @companies.keys - known.keys
    ["The same #{keep.size} companies in every period: #{known.values_at(*keep).to_sentence.delete_suffix('.')}.",
     ("Left out, no usable figure in at least one of the periods, or another unit: #{dropped.to_sentence.delete_suffix('.')}." if dropped.any?),
     ("Left out, no approved figure in any of them: #{names(never)}." if never.any?), currency_note(groups.first.last)].compact.join(" ")
  end

  # Figures of different quarters in one total have to say so
  def dates_note(used)
    first, last = used.map { |row| row[:point].as_of }.minmax
    "Each company's own latest figure, from #{I18n.l(first)} to #{I18n.l(last)}: not one period." if @any_date && last - first > @tolerance
  end

  # Over several periods it is one row of the table and one line of the chart, though seven companies reported in one quarter and five in another
  def one_label(found)
    found.each { |one| one.merge!(label: "#{@mode.capitalize} across companies", note: [("#{one[:companies]} companies." unless @same_companies), one[:note]].compact.join(" ")) }
  end

  # A report dated 28 September is the September quarter like the ones dated the 30th: by exact date it was left out of the total
  # @return [Array<Array(Date, Array<Hash>)>] the commonest date of each period and its rows, one per company, oldest first
  def by_period(rows)
    return [[rows.map { |row| row[:point].as_of }.max, rows]].select { |_as_of, same| same.any? } if @any_date

    groups = rows.sort_by { |row| row[:point].as_of }.slice_when { |first, second| (second[:point].as_of - first[:point].as_of).to_i > @tolerance }
    groups.map do |same|
      [same.map { |row| row[:point].as_of }.tally.max_by { |date, n| [n, date] }.first, same.reverse.uniq { |row| row[:portfolio_company_id] }.reverse]
    end
  end

  def worked_out(values)
    case @mode
    when "total" then values.sum
    when "average" then values.sum / values.size
    else middle_of(values)
    end
  end

  # One company far from the others pulls an average and not a median: with both, nobody takes the one for the typical company
  def other_middle(used)
    return if @mode == "total" || used.size < 3

    values = used.map { |row| row[:point].value }
    other = @mode == "average" ? "median" : "average"
    "The #{other} is #{(other == 'median' ? middle_of(values) : values.sum / values.size).round(2).to_f}."
  end

  def middle_of(values)
    sorted = values.sort
    middle = sorted.size / 2
    sorted.size.odd? ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
  end

  # Some companies have no earlier figure, so the totals cannot be set side by side; the ones that have both can
  def like_for_like(used)
    both = used.select { |row| row[:base] && row[:base].signature == @signature }
    return if @mode != "total" || both.size < 2 || both.size == used.size

    before, now = %i[base point].map { |key| both.sum { |row| row[key].value } }
    return unless before.positive?

    "The #{both.size} companies with both figures went from #{before.round(2).to_f} to #{now.round(2).to_f}, #{((now - before) / before * 100).round(1).to_f}%."
  end

  def note(used, same)
    ids = used.pluck(:portfolio_company_id)
    other_unit = same.pluck(:portfolio_company_id) - ids
    absent = @companies.keys - ids - other_unit
    # Asked "what is the total", who is about to be in it matters more than who never reports
    waiting = absent.select { |id| @waiting[id] && (@waiting[id] - used.first[:point].as_of).abs <= @tolerance }
    absent -= waiting
    [("Each company counts the same, whatever its size." unless @mode == "total"),
     ("Left out, another unit, currency or length of year, or a doubtful unit: #{names(other_unit)}." if other_unit.any?),
     ("Left out, the figure is in but not approved yet: #{names(waiting)}." if waiting.any?),
     ("Left out, no approved figure could be used for the period: #{names(absent)}." if absent.any?),
     currency_note(used)]
      .compact.join(" ").presence
  end

  # Rupees and dollars add up to nothing, and the records do not say which these are
  def currency_note(rows)
    point = rows.find { |row| usable?(row[:point]) }&.dig(:point)
    "No currency is recorded for these figures: this is right only if they are all in the same one." if point && point.data_type == "money" && point.currency.blank?
  end

  def names(ids)
    shown = ids.first(MAX_NAMED).map { |id| @companies[id] }
    # "Aster Labs, Inc." brings its own full stop
    (ids.size > MAX_NAMED ? "#{shown.join(', ')} and #{ids.size - MAX_NAMED} more" : shown.to_sentence).delete_suffix(".")
  end
end
