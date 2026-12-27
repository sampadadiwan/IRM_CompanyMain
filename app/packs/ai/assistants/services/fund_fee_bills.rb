# frozen_string_literal: true

# The fund's own bills and the investors' shares of each (fund_fees, views expenses, check and owed).
#
# A bill is in the ledger twice: once as the fund's entry (typed or uploaded, no folio), and once more as the shares an allocation run gave the
# folios, each naming the bill it came from. The two are never added: `left` is what of a bill no share was found for.
class FundFeeBills
  # Less than a unit of currency is rounding between the shares
  ROUNDING_CENTS = 100
  # Bills looked up in one query for their shares
  BATCH = 500

  # @param dates [Range<Date>]
  # @param words [String, nil] only bills with this in their name
  def initialize(data, dates, words: nil)
    @data = data
    @dates = dates
    @words = words&.downcase&.strip
  end

  # @return [Array<Hash>] id, fund_id, name, kind, day, cents, shared, left; by day
  def all
    @all ||= bills.filter_map do |id, fund, name, kind, day, cents|
      shared = shares.fetch(id, 0).to_d
      left = cents.to_d - shared
      left = 0.to_d if left.abs <= ROUNDING_CENTS
      # A management fee entered as a bill: what was shared of it is already read as the investors' fee entries, so only the rest is a bill here
      if @words.blank? && fee_bill?(name)
        next if left.zero?

        shared = 0.to_d
        cents = left
      end
      { id:, fund_id: fund, name:, kind:, day:, cents: cents.to_d, shared:, left: }
    end
  end

  def unshared = all.select { |bill| bill[:left].nonzero? }

  def fee_bill?(name) = @data.fee?(name) || @data.tax?(name)

  # [bill id, folio id, cents], of the bills listed
  def by_folio = @by_folio ||= in_batches { |entries| entries.group(:parent_id, :capital_commitment_id).sum(:amount_cents).map { |(bill, folio), cents| [bill, folio, cents.to_d] } }

  private

  # Entries of the fund itself that a person made, of a type that says expense
  def bills
    @bills ||= begin
      entries = ::AccountEntry.unscope(:order).where(fund_id: @data.funds.keys, generated: [false, nil], reporting_date: @dates, deleted_at: nil, capital_commitment_id: nil).not_cumulative.where("account_entries.entry_type LIKE ?", "%expense%")
      entries = entries.where("LOWER(account_entries.name) LIKE ?", "%#{ActiveRecord::Base.sanitize_sql_like(@words)}%") if @words.present?
      entries.order(:reporting_date, :id).pluck(:id, :fund_id, :name, :entry_type, :reporting_date, :amount_cents)
    end
  end

  # bill id => what its shares come to
  def shares = @shares ||= in_batches { |entries| entries.group(:parent_id).sum(:amount_cents).to_a }.to_h

  def in_batches
    bills.each_slice(BATCH).flat_map do |some|
      yield ::AccountEntry.unscope(:order).where(parent_type: "AccountEntry", parent_id: some.map(&:first), fund_id: some.map(&:second).uniq, reporting_date: @dates, deleted_at: nil).not_cumulative.where.not(capital_commitment_id: nil)
    end
  end
end
