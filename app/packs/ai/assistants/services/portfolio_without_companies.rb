# frozen_string_literal: true

# A fund's return on its investments with some companies left out: "what would Fund I's return be without Kirana?"
# (compare_portfolio_holdings with leave_out_company_ids).
#
# Taking a company's IRR away from the fund's is meaningless, so the calculator's own list of money in and out is used: the whole fund's, plus
# the same money of the companies left out with its sign turned round. The calculator is the one behind the stored return before fees. Nothing
# is saved (RatioRebuild.read_only).
class PortfolioWithoutCompanies
  include FundMoneyReading

  # The calculator reads each holding of a fund: five funds is what a user waits for
  MAX_FUNDS = 5
  STORED = "Gross Portfolio IRR"
  BASIS = "On the investments only, before fees and carry: set it beside irr_percent here, never beside the fund's return to investors."
  COMPANY_FORMULAS = "The return without them cannot be worked out: this fund has a ratio formula that changes the money in and out of each company but not of the fund, " \
                     "so one cannot be taken from the other. The multiple without them still stands."
  FORMULAS = "The firm's own ratio formulas are still in the return without them."

  def initialize(user:, company_ids:, fund_ids: nil, as_of: nil)
    @user = user
    @company_ids = Array(company_ids).map(&:to_i).uniq
    @fund_id = Array(fund_ids).map(&:to_i).presence
    @as_of = as_of.presence
  end

  # @return [Array<Hash>, Hash] a row for each fund that holds one of them, or { error: }
  def call
    @as_of = Date.iso8601(@as_of) if @as_of
    check_funds
    raise Refused, "Those companies were not found in these funds." if holding_funds.empty?
    raise Refused, "They are held in #{holding_funds.size} funds: name at most #{MAX_FUNDS} in fund_ids." if holding_funds.size > MAX_FUNDS

    holding_funds.map { |fund_id| row(fund_id) }
  rescue Date::Error
    { error: "as_of is written YYYY-MM-DD." }
  rescue Refused, PortfolioHoldingFigures::TooMany => e
    { error: e.message }
  end

  private

  def figures = @figures ||= PortfolioHoldingFigures.new(user: @user, fund_ids: funds.keys)
  def left_out = @left_out ||= figures.holdings.values.select { |holding| @company_ids.include?(holding.company_id) }
  def holding_funds = @holding_funds ||= left_out.map(&:fund_id).uniq.sort_by { |id| funds[id].name }

  # The newest date with a stored return, so that both figures are for the same day
  def date_for(fund_id)
    @dates ||= FundPerformanceRatios.new(visible(::FundRatio)).dates(funds.keys)
    @as_of || @dates[fund_id]&.last || today
  end

  def row(fund_id)
    on = date_for(fund_id)
    gone = left_out.select { |holding| holding.fund_id == fund_id }
    whole, without = returns(fund_id, on, gone.map(&:company_id).uniq)
    positions = figures.at(on).select { |id, _| figures.holdings[id].fund_id == fund_id }
    { fund: funds[fund_id].name, left_out: gone.map(&:company).uniq.join(", "), as_of_date: on.iso8601, irr_percent: whole, irr_without_percent: without,
      moic: multiple(positions.values), moic_without: multiple(positions.except(*gone.map(&:id)).values),
      note: [BASIS, (@problem if without.nil?), (FORMULAS if formulas?(fund_id))].compact.join(" "), view_link: "/funds/#{fund_id}" }
  end

  # @return [Array(Float, Float)] the return on all the investments, and on those that are left
  def returns(fund_id, on, company_ids)
    RatioReview::RatioRebuild.read_only do
      fund = ::Fund.find(fund_id)
      calculator, = RatioReview::RatioRebuild.calculator(fund, nil, on)
      whole = calculator.gross_portfolio_irr(return_cash_flows: true)
      if company_formulas?(fund_id)
        @problem = COMPANY_FORMULAS
        next [whole[:xirr], nil]
      end

      # The same payments with the sign turned round: they cancel out in the sum
      turned = company_ids.flat_map { |id| calculator.get_company_cashflows_and_moic_data(fund.portfolio_investments.where(portfolio_company_id: id).before(on), id).first.to_a }
      money = XirrCashflow.new
      whole[:cash_flows].each { |flow| money << flow }
      turned.each { |flow| money << XirrTransaction.new(-flow.amount, date: flow.date, notes: flow.notes) }
      [whole[:xirr], rate(money)]
    end
  # What the calculator cannot do (no valuation, no exchange rate, no IRR service) is an answer, not an error page
  rescue StandardError => e
    Rails.logger.warn { "PortfolioWithoutCompanies: fund #{fund_id}: #{e.class}: #{e.message}" }
    @problem = "The return without them could not be worked out."
    [nil, nil]
  end

  def rate(money)
    # Nothing is left once the companies are out: a return of 0% would be wrong
    days = money.group_by(&:date).transform_values { |list| list.sum { |flow| flow.amount.to_d }.round }.values
    if days.none?(&:positive?) || days.none?(&:negative?)
      @problem = "Nothing that gives a return is left without them."
      return
    end

    found = XirrApi.new.xirr(money, "portfolio_without_companies")
    found && (found * 100).round(2)
  end

  # What came back and what is held, for each rupee put in (cost that moved between instruments is already counted once in `invested`)
  def multiple(positions)
    cost = positions.sum(&:invested)
    cost.positive? ? (positions.sum { |position| position.fmv + position.proceeds } / cost).to_f.round(2) : nil
  end

  # The calculator adds these to a company's money only, never to the fund's
  def company_formulas?(fund_id) = ::RatioFormula.exists?(fund_id:, ratio: "XIRR", level: "PortfolioCompany", action: %w[add_cashflow reduce_cashflow])
  def formulas?(fund_id) = ::RatioFormula.exists?(fund_id:, ratio: STORED)
end
