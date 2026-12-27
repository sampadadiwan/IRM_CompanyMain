# frozen_string_literal: true

# One view of fund_fees. A view gives rows with the same columns, the total last (row_type "total"), one for each currency: amounts in
# different currencies are never added.
class FundFeeView
  Refused = FundMoneyReading::Refused
  TOTAL = "total"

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
  def sentence(*parts) = parts.flatten.compact.uniq.join(". ").presence
end
