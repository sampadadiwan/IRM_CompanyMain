# frozen_string_literal: true

# The fund's own figure for a whole period beside the entries that were counted for it (fund_fees): "Quarterly Management Fees" for a quarter, "YTD ..."
# from the start of the financial year, "Since Inception ..." for everything.
#
# Such a figure is made again at every run date, so only the one of the last day is read and it is never added to anything.
class FundFeeOwnFigure
  # Rounding of the folios' own amounts
  ROUNDING = BigDecimal("0.0001")
  Found = Struct.new(:name, :day, :own_cents, :counted_cents, :tax_cents) do
    def agrees? = same?(counted_cents)
    # Some funds keep the figure of the period with its GST in it: the same charge, not a difference to look into
    def agrees_with_tax? = tax_cents.positive? && same?(counted_cents + tax_cents)
    def same?(cents) = (own_cents - cents).abs <= [100, own_cents.abs * ROUNDING].max
  end

  # @param data [FundFeeData]
  # @param period [FundFeePeriod]
  def initialize(data, period)
    @data = data
    @period = period
  end

  # @return [Found, nil] nil when the fund keeps no such figure for these dates
  def of(fund) = (@of ||= {}).fetch(fund) { @of[fund] = look(fund) }

  # @return [String, nil]
  def words(fund)
    found = of(fund)
    return unless found

    own = "The fund's own #{found.name.to_json} of #{@data.date(found.day)} is #{@data.amount(found.own_cents, fund)}"
    return "#{own}, the same as what was counted" if found.agrees?
    return "#{own}, the same as what was counted with its tax" if found.agrees_with_tax?

    "They DO NOT agree: #{own[0].downcase}#{own[1..]}, and what was counted up to then is #{@data.amount(found.counted_cents, fund)}. Give both figures"
  end

  private

  def range = @period.range

  def look(fund)
    prefix = prefix_for(fund)
    fees = @data.choice.of(fund).fees
    # One name counted: a figure of one class is not the figure of all
    return unless prefix && fees.one?

    name = @data.names.fetch(fund, []).find { |known| known.match?(/\A#{prefix}\s/i) && same?(known.sub(/\A#{prefix}\s+/i, ""), fees.first) }
    day = name && @data.folio_entries([name], range).where(fund_id: fund).maximum(:reporting_date)
    Found.new(name, day.to_date, sum(fund, [name], day..day), sum(fund, fees, range.first..day), sum(fund, @data.choice.of(fund).taxes, range.first..day)) if day
  end

  def prefix_for(fund)
    return "Since Inception" if @period.since_start?
    return "Quarterly" if @period.one_quarter?

    # The first month of the year is the fund's own setting, which FundInfo (id, name, currency) does not hold. The fund is one the
    # person may see: @data.funds is the list their access gave
    "YTD" if range.first == ::Fund.find(@data.funds.fetch(fund).id).start_of_financial_year_date(range.last).to_date
  end

  # "Management Fee" and "Management Fees" are one name
  def same?(one, other) = [one, other].map { |name| name.downcase.squish.gsub(/\bfees\b/, "fee") }.uniq.one?

  def sum(fund, names, dates) = names.empty? ? 0.to_d : @data.grouped(@data.folio_entries(names, dates).where(fund_id: fund)).sum(0.to_d, &:last)
end
