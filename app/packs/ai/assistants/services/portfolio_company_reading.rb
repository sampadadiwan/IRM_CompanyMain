# frozen_string_literal: true

# What the lookups that read a company's trading AND our investment in it share: which companies are asked about, what we hold in each, and
# its KPIs. Subclasses: PortfolioAttention (companies_needing_attention), PortfolioValueTrading
# (compare_value_with_trading), PortfolioValueByResult (value_by_kpi_result) and PortfolioBoardRequests (board_requests).
#
# Nothing is worked out here that another class already works out: amounts and prices are PortfolioHoldingFigures', KPIs PortfolioKpiComparison's.
# Read only. Companies, investments, KPIs and reports each come through the user's own Pundit scope.
class PortfolioCompanyReading
  # Words the model can act on
  class Refused < StandardError; end

  # Companies' quarters may end some days apart and still be the same quarter
  SAME_PERIOD_DAYS = 45

  # "2026-09" is read by Ruby as 1 September: September's figures were then "not reported", and holdings were valued on the wrong day
  # @return [Date]
  # @raise [Date::Error] anything but a whole date
  def self.whole_date(text)
    raise Date::Error, "not a whole date" unless text.to_s.strip.match?(/\A\d{4}-\d{2}-\d{2}\z/)

    Date.iso8601(text.to_s.strip)
  end

  # @param fund_id [Integer, nil] only the companies this fund has invested in, and only its investments in them
  def initialize(user:, portfolio_company_ids: nil, fund_id: nil, sector: nil)
    @user = user
    @company_ids = Array(portfolio_company_ids).compact_blank.map(&:to_i).uniq
    @fund_id = fund_id.presence&.to_i
    @sector = sector.to_s.squish.presence
  end

  # @return [Array<Hash>, Hash] the rows, or { error: } in words the model can act on
  def call
    # Prices, ages and what we should worry about are the firm's own, as in compare_portfolio_holdings
    return { error: "This is for the firm's own team." } if @user.curr_role_investor?

    @today = Time.zone.today
    @figures = PriceResolver.with_cache { PortfolioHoldingFigures.new(user: @user, fund_ids: [@fund_id].compact) }
    @companies = companies
    raise Refused, "No such portfolio company or fund, or it is not one you can see." if @companies.empty?

    PriceResolver.with_cache { rows }
  rescue Refused, FxRateResolver::MissingRate => e
    { error: e.message }
  rescue PortfolioHoldingFigures::TooMany
    { error: "That is too many purchases and sales to read at once: pass fund_id for one fund." }
  end

  private

  # id => name. A company sold completely is left out: nothing about it needs doing. One we hold nothing in is kept, for its KPIs
  def companies
    scope = Pundit.policy_scope(@user, Investor).portfolio_companies
    scope = scope.where(id: @company_ids) if @company_ids.any?
    scope = scope.where(id: holdings_of.keys) if @fund_id
    if @sector
      found = scope.where("LOWER(investors.sector) = ?", @sector.downcase)
      raise Refused, "No company is in the sector \"#{@sector}\". The sectors are: #{scope.unscope(:order).distinct.pluck(:sector).compact_blank.sort.join(', ')}." if found.none?

      scope = found
    end
    scope.unscope(:order).order(:investor_name).pluck(:id, :investor_name).to_h.reject { |id, _name| holdings_of.key?(id) && positions_of(id).none? { |held| held.units.positive? } }
  end

  # company id => its holdings
  def holdings_of = @holdings_of ||= @figures.holdings.values.group_by(&:company_id)

  def positions_of(company_id) = holdings_of.fetch(company_id, []).filter_map { |holding| @figures.at(@today)[holding.id] }

  # The holdings of a company still held today
  def held(company_id) = holdings_of.fetch(company_id, []).select { |holding| @figures.at(@today)[holding.id]&.units&.positive? }

  # A firm that has only one of the two still gets it: with no KPI called "Revenue" the EBITDA losses went unsaid too (Dec 21, 2026)
  # @return [Hash{Array => Hash}] [company id, "Revenue"] => the row of compare_portfolio_kpis, under the name asked for whatever the firm calls it
  def kpi_rows(**)
    rows, others = kpi_read(@companies.keys, **)
    # A company that reports by month beside others that report by quarter is read by month, not called silent. One more read for each period
    # there is, however many companies
    others.group_by(&:last).each do |period, same|
      own, = kpi_read(same.map(&:first), period:, **)
      rows.merge!(own.select { |_key, row| row[:value] })
    end
    rows
  end

  # @return [Array(Hash, Hash)] the rows by company and name, and the companies that report in another period
  def kpi_read(ids, **)
    comparison = PortfolioKpiComparison.new(user: @user, kpis: %w[Revenue EBITDA], portfolio_company_ids: ids, skip_unknown: true, **)
    found = comparison.call
    raise Refused, "#{found[:error]} Or pass fund_id or sector." if found.is_a?(Hash)

    asked = comparison.labels.invert
    @kpis_there = (@kpis_there.to_a | comparison.labels.keys)
    [found.index_by { |row| [row[:portfolio_company_id], asked.fetch(row[:name], row[:name])] }, comparison.other_periods.to_h]
  end

  # Whether anybody reports a KPI of this name, under any of the names it goes by
  def kpi_there?(name) = @kpis_there.to_a.include?(name)

  def kpis_open? = Pundit.policy(@user, Kpi).index?

  # An older quarter standing in for the one the others have reported
  def behind_the_others?(row)
    # The quarter most companies are at, not the first one to send the next
    @newest ||= @budget.values.filter_map { |other| other[:as_of_date] if other[:value] }.tally.max_by { |date, n| [n, date] }.first
    (Date.iso8601(@newest) - Date.iso8601(row[:as_of_date])).to_i > SAME_PERIOD_DAYS
  end

  # company id => the newest date with figures nobody has approved yet. Every company in one query
  def unapproved_figures
    return {} unless kpis_open?

    Pundit.policy_scope(@user, Kpi).unapproved.actuals.where(portfolio_company_id: @companies.keys).unscope(:order)
          .joins(:kpi_report).group(:portfolio_company_id).maximum("kpi_reports.as_of")
  end

  def currencies(id) = holdings_of.fetch(id, []).map { |holding| @figures.currency(holding) }.uniq

  def day(date) = I18n.l(date.is_a?(String) ? Date.iso8601(date) : date)

  # 28.64, and a figure below 1 with its decimals (0.0264), so that it does not read as nothing
  def number(value) = value.to_d.round(value.to_d.abs < 1 ? 4 : 2).to_s("F").delete_suffix(".0").sub(/\A-?\d{5,}/) { |whole| ActiveSupport::NumberHelper.number_to_delimited(whole) }

  def major(cents) = (cents.to_d / 100).round(2).to_f

  def percent_change(before, after) = before.to_d.positive? ? ((after.to_d - before.to_d) / before.to_d * 100).round(1).to_f : nil
end
