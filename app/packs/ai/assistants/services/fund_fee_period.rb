# frozen_string_literal: true

# The dates a fund_fees question is about, and how they are said.
class FundFeePeriod
  class Bad < StandardError; end

  PERIODS = %w[last_quarter this_quarter this_financial_year last_financial_year since_start].freeze
  # Before any fund's first entry
  START = Date.new(1990, 1, 1)

  attr_reader :range

  # @param period [String, nil] one of PERIODS
  # @param from, to [String, nil] ISO days; given, they decide
  # @param default [String] used when nothing was given
  # @param fund [Fund, Entity] whose financial year it is
  def initialize(period:, from:, to:, default:, year_of:)
    raise Bad, "period must be one of: #{PERIODS.join(', ')}." if period.present? && PERIODS.exclude?(period)

    @today = Time.zone.today
    @year_of = year_of
    @named = from.blank? && to.blank? ? (period.presence || default) : nil
    @range = @named ? named(@named) : (day(from) || START)..(day(to) || @today)
    raise Bad, "from_date is after to_date." if @range.first > @range.last
  end

  def since_start? = @range.first <= START
  def one_quarter? = @range.first == @range.first.beginning_of_quarter && @range.last == @range.first.end_of_quarter

  # "July to September 2026", "since the start, up to 27/12/2026" or two dates
  def words
    return "since the start, up to #{I18n.l(@range.last)}" if since_start?

    one_quarter? ? self.class.quarter_words(@range.first) : "#{I18n.l(@range.first)} to #{I18n.l(@range.last)}"
  end

  def self.quarter_words(day) = "#{I18n.l(day.beginning_of_quarter, format: '%B')} to #{I18n.l(day.end_of_quarter, format: '%B %Y')}"

  private

  def day(text) = text.presence && Date.iso8601(text.to_s)

  def named(period)
    case period
    when "this_quarter" then @today.all_quarter
    when "last_quarter" then @today.prev_quarter.all_quarter
    when "this_financial_year" then year_from(year_start(@today))
    when "last_financial_year" then year_from(year_start(year_start(@today) - 1))
    else START..@today
    end
  end

  def year_start(on) = @year_of.start_of_financial_year_date(on).to_date
  def year_from(first) = first..(first.next_year - 1)
end
