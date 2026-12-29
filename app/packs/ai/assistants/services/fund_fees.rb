# frozen_string_literal: true

# A fund's fees, expenses and carry: what the terms say, what was charged, whether the two agree, what was spent, the carry built up, and what is
# still owed (the fund_fees lookup).
#
# Why it exists (Dec 27, 2026): "how much management fee did each investor pay", "are we charging Vridhi the reduced fee" and "have we paid the
# manager" each needed several lookups and a sum, and the ledger lookup adds running totals, the fund's own totals and the folios' entries together.
#
# Every amount is read from what the allocation runs, the uploads and the ledger stored. For the fund's staff only.
class FundFees
  VIEWS = { "terms" => FundFeeTerms, "charged" => FundFeeCharges, "check" => FundFeeChecks, "expenses" => FundFeeExpenses, "carry" => FundFeeCarry, "owed" => FundFeeDues }.freeze
  SPLITS = { "charged" => %w[investor fund quarter class], "expenses" => %w[head quarter investor], "carry" => %w[investor fund quarter] }.freeze
  # These are about a whole fund: an answer for one investor would be the fund's figure under their name
  WHOLE_FUND = %w[terms owed].freeze
  AS_OF_TODAY = %w[terms owed].freeze
  NAMED = %w[charged expenses].freeze
  MAX_ROWS = FundMoneyReading::MAX_ROWS

  # Staff who may read account entries: never an investor, an advisor or a relationship manager, who sees some investors only
  def self.for?(user)
    ComplianceAccess.employee?(user) && !user.has_cached_role?(:rm) && Pundit.policy(user, ::AccountEntry).index?
  end

  def initialize(user:, view:, fund_id: nil, investor_name: nil, folio_id: nil, period: nil, from_date: nil, to_date: nil, split_by: nil, name: nil)
    @user = user
    @view = view.to_s
    @fund_id = fund_id
    @asked = { period:, from: from_date, to: to_date }
    @split = split_by.presence
    @name = name.presence
    @data = FundFeeData.new(user:, fund_id:, investor_name:, folio_id:)
  end

  # @return [Array<Hash>, Hash] rows, or { error: }
  def call
    return { error: "view must be one of: #{VIEWS.keys.join(', ')}." } unless VIEWS.key?(@view)
    return { error: "view #{@view} is split by: #{SPLITS[@view]&.join(', ') || 'nothing'}." } if @split && SPLITS.fetch(@view, []).exclude?(@split)

    @data.check_funds
    check_asked
    check_investor
    even(VIEWS[@view].new(@data, period, split_by: @split || default_split, name: @name).call)
  rescue FundMoneyReading::Refused, FundFeePeriod::Bad => e
    { error: e.message }
  rescue Date::Error
    { error: "Dates are written YYYY-MM-DD." }
  end

  private

  # What a view would leave unread is refused: an answer that ignored it would be read as the answer to it
  def check_asked
    raise FundMoneyReading::Refused, "view #{@view} is as things stand today: leave out the dates." if AS_OF_TODAY.include?(@view) && @asked.values.any?(&:present?)
    raise FundMoneyReading::Refused, "name is for views #{NAMED.join(' and ')}." if @name && NAMED.exclude?(@view)
  end

  # Another firm's investor, a hidden one and a misspelt one read the same
  def check_investor
    return unless @data.narrowed?
    raise FundMoneyReading::Refused, "view #{@view} is about whole funds: leave out the investor." if WHOLE_FUND.include?(@view)
    raise FundMoneyReading::Refused, "No folio of that investor was found in the funds you can see." if @data.folios.empty?
  end

  def period
    FundFeePeriod.new(**@asked, default: default_period, year_of: @fund_id ? @data.visible(::Fund).find(@fund_id) : @user.entity.entity_setting)
  end

  # Fees are asked about by the quarter; a one-off fee, a bill and a balance by all there is
  def default_period = @name || %w[expenses carry owed terms].include?(@view) ? "since_start" : "last_quarter"

  def default_split
    return "head" if @view == "expenses"

    # One fund, one fee by name or one investor's: who. Several funds: which
    @fund_id || @name || @data.narrowed? ? "investor" : "fund"
  end

  # Every row with the same columns, and a list too long to read said to be cut (its totals are of all of it, and are kept)
  def even(rows)
    columns = rows.flat_map(&:keys).uniq
    rows = rows.map { |row| columns.index_with { |column| row[column] } }
    # Columns empty in every row say nothing
    empty = columns.select { |column| rows.all? { |row| row[column].nil? } }
    rows = rows.map { |row| row.except(*empty) }
    return rows if rows.size <= MAX_ROWS

    totals, own = rows.partition { |row| row[:row_type] == FundFeeView::TOTAL }
    CutList.new(own.first(MAX_ROWS - totals.size) + totals, total_count: own.size)
  end
end
