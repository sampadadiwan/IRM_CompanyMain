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
  AGAIN = /\A(?:fs|quarterly|ytd|since inception)\b|\b(?:un)?apportioned\b/i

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
      if @words.blank? && fee_bill?(fund, name)
        next if left.zero?

        shared = 0.to_d
        cents = left
      end
      { id:, fund_id: fund, name:, kind:, day:, cents: cents.to_d, shared:, left: }
    end
  end

  def unshared = all.select { |bill| bill[:left].nonzero? }

  # A bill for the management fee itself: another with these words in its name ("Reinvestments: Investment Management Fee") is a bill like any other
  def fee_bill?(fund, name) = (@data.fee?(name) || @data.tax?(name)) && (@data.choice.counted?(fund, name) || @data.choice.plain?(fund, name))

  # Fund-level rows left out of the bills, by name: copies of a figure over a period, and a bill split up again in another step
  def left_out = bills && @left_out

  # Income somebody entered in the fund's own books, such as deposit interest, read as the bills are: [[fund id, name, cents, last day]]. What a run made of it and
  # copies of a figure over a period are left out
  def income
    @income ||= typed("%income%").reject { |row| row[2].to_s.match?(AGAIN) }.group_by { |row| row.values_at(1, 2) }.map { |(fund, name), rows| [fund, name, rows.sum { |row| row.last.to_d }, rows.last[4]] }
  end

  # [bill id, folio id, cents], of the bills listed
  def by_folio
    @by_folio ||= in_batches do |entries, some|
      kept = kept_copies(entries, some)
      entries.where(name: kept.values.map(&:first).uniq).group(:parent_id, :capital_commitment_id, :name, :reporting_date).sum(:amount_cents)
             .filter_map { |(bill, folio, *copy), cents| [bill, folio, cents.to_d] if kept[bill] == copy }
    end
  end

  private

  # Entries of the fund itself that a person made, of a type that says expense
  def bills
    @bills ||= begin
      again, own = typed("%expense%").partition { |row| row[2].to_s.match?(AGAIN) }
      @left_out = again.map(&:third).uniq
      own
    end
  end

  # @return [Array<Array>] id, fund id, name, entry type, day, cents
  def typed(kind)
    entries = ::AccountEntry.unscope(:order).where(fund_id: @data.funds.keys, generated: [false, nil], reporting_date: @dates, deleted_at: nil, capital_commitment_id: nil).not_cumulative.where("account_entries.entry_type LIKE ?", kind)
    entries = entries.where("LOWER(account_entries.name) LIKE ?", "%#{ActiveRecord::Base.sanitize_sql_like(@words)}%") if @words.present?
    entries.order(:reporting_date, :id).pluck(:id, :fund_id, :name, :entry_type, :reporting_date, :amount_cents)
  end

  # bill id => what its shares come to
  def shares = @shares ||= in_batches { |entries, some| copies(entries).then { |sums| kept_copies(entries, some).map { |bill, copy| [bill, sums[[bill, *copy]]] } } }.to_h

  # One bill may be shared out under more names than one ("Apportioned ...", then its own), and again at every run date: one set of shares is read
  # @return [Hash{Integer => Array(String, Date)}] bill id => the name and day read: the bill's own name and day first, else the latest
  def kept_copies(entries, some)
    own = some.to_h { |id, _, name, _, day, _| [id, [name.to_s, day]] }
    copies(entries).keys.group_by(&:first).to_h do |bill, keys|
      [bill, keys.map { |key| key.drop(1) }.max_by { |name, day| [name.to_s.casecmp?(own[bill].first) ? 1 : 0, day == own[bill].last ? 1 : 0, day] }]
    end
  end

  def copies(entries) = (@copies ||= {})[entries.to_sql] ||= entries.group(:parent_id, :name, :reporting_date).sum(:amount_cents)

  def in_batches
    bills.each_slice(BATCH).flat_map do |some|
      entries = ::AccountEntry.unscope(:order).where(parent_type: "AccountEntry", parent_id: some.map(&:first), fund_id: some.map(&:second).uniq, reporting_date: @dates, deleted_at: nil).not_cumulative.where.not(capital_commitment_id: nil)
      yield entries, some
    end
  end
end
