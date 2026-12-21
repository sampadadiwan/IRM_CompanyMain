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
  def initialize(mode, signature, companies, tolerance: 0, waiting: {})
    @tolerance = tolerance
    @waiting = waiting
    @mode = mode
    @signature = signature
    @companies = companies
  end

  # @param rows [Array<Hash>] rows still carrying :point and :base (PortfolioKpiComparison#row)
  # @return [Array<Hash>] { as_of:, value:, base:, point:, label:, note: } per period, oldest first; values in the reported unit
  def call(rows)
    found = by_period(rows.select { |row| row[:point] }).filter_map do |as_of, same|
      used = same.select { |row| row[:point].signature == @signature && !row[:point].doubtful }
      # One company is not a portfolio
      next if used.size < 2

      bases = used.map { |row| row[:base] }
      { as_of:, point: used.first[:point], value: worked_out(used.map { |row| row[:point].value }),
        # Set against the earlier period only when every company has both, or growth would come from who reported
        base: (worked_out(bases.map(&:value)) if bases.all? { |base| base && base.signature == @signature }),
        label: "#{@mode.capitalize} of #{used.size} companies", companies: used.size, note: [note(used, same), like_for_like(used)].compact.join(" ").presence }
    end
    found.many? ? one_label(found) : found
  end

  private

  # Over several periods it is one row of the table and one line of the chart, though seven companies reported in one quarter and five in another
  def one_label(found)
    found.each { |one| one.merge!(label: "#{@mode.capitalize} across companies", note: ["#{one[:companies]} companies.", one[:note]].compact.join(" ")) }
  end

  # A report dated 28 September is the September quarter like the ones dated the 30th: by exact date it was left out of the total
  # @return [Array<Array(Date, Array<Hash>)>] the commonest date of each period and its rows, one per company, oldest first
  def by_period(rows)
    groups = rows.sort_by { |row| row[:point].as_of }.slice_when { |first, second| (second[:point].as_of - first[:point].as_of).to_i > @tolerance }
    groups.map do |same|
      [same.map { |row| row[:point].as_of }.tally.max_by { |date, n| [n, date] }.first, same.reverse.uniq { |row| row[:portfolio_company_id] }.reverse]
    end
  end

  def worked_out(values)
    case @mode
    when "total" then values.sum
    when "average" then values.sum / values.size
    else
      sorted = values.sort
      middle = sorted.size / 2
      sorted.size.odd? ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
    end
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
     # Rupees and dollars add up to nothing, and the records do not say which these are
     ("No currency is recorded for these figures: this is right only if they are all in the same one." if used.first[:point].then { |point| point.data_type == "money" && point.currency.blank? })]
      .compact.join(" ").presence
  end

  def names(ids)
    shown = ids.first(MAX_NAMED).map { |id| @companies[id] }
    # "Aster Labs, Inc." brings its own full stop
    (ids.size > MAX_NAMED ? "#{shown.join(', ')} and #{ids.size - MAX_NAMED} more" : shown.to_sentence).delete_suffix(".")
  end
end
