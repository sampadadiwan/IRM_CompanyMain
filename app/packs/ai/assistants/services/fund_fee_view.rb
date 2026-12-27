# frozen_string_literal: true

# One view of fund_fees. A view gives rows with the same columns, the total last (row_type "total"), one for each currency: amounts in
# different currencies are never added.
class FundFeeView
  Refused = FundMoneyReading::Refused
  TOTAL = "total"
  NOT_KNOWN = "not known"
  MAX_UNKNOWN = 30
  FEE_NOT_KNOWN = "No entry is plainly the management fee, and which of the names like it is the charge is not known: never add them or pick one, ask the firm"

  include CallReview::Formatting

  # @param data [FundFeeData]
  # @param period [FundFeePeriod]
  # @param options [Hash] split_by, name
  def initialize(data, period, options = {})
    @data = data
    @period = period
    @options = options
  end

  private

  attr_reader :data, :period

  delegate :funds, :folios, :amount, :amount_or_nil, :today, to: :data

  def split = @options[:split_by]
  def words = @options[:name].presence
  def fund_name(id) = funds[id].name
  def currency(id) = funds[id].currency
  # "2%", "1.25%"
  def percent(number) = number && "#{number.to_d.round(4).to_s('F').sub(/\.?0+\z/, '')}%"

  # What is counted and what is not, where a fund has more names like it. Nothing is said of a fund with one name
  def names_note(counted, others)
    return if others.empty?

    left = others.size - FundFeeChoice::MAX_NAMES
    "Counted: #{counted.map(&:to_json).join(', ')}. Not counted, as they may be the same money again: #{others.first(FundFeeChoice::MAX_NAMES).map(&:to_json).join(', ')}#{" and #{left} more" if left.positive?}"
  end

  # A row for each name when it is not known which is the charge: what is stored on its last day, and no total
  # @param by_fund [Hash{Integer => Array<String>}]
  def unknown_rows(by_fund, note, **)
    data.last_figures(by_fund, period.range, **).sort_by { |fund, name, *| [fund_name(fund), name] }.first(MAX_UNKNOWN).each_with_index.map do |(fund, name, day, cents, days), index|
      { row_type: NOT_KNOWN, fund: fund_name(fund), recorded_as: name, amount_recorded: amount(cents, fund), as_at: day, note: sentence((note if index.zero?), ("Stored on #{days} days: this is the last one" if days > 1)) }
    end
  end

  def sentence(*parts) = parts.flatten.compact.uniq.join(". ").presence
end
