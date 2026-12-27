# ② Records money lent: a LoanDraw, the holding purchase it makes (through the existing PortfolioInvestmentCreate, so
# counters, cost and returns behave as for any investment), then the rebuilt dues and position. All or nothing.
# No money is lent on a loan in default (decided for phase 4).
# Worked examples H8, E11, E12, E1–E4, H17, X5, X6, X8–X11, X13 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
class LoanDrawRecorder
  # Face value of one unit. Small, because holdings keep 2 decimals for units bought (E2). It can't change once a
  # loan has a draw
  UNIT_CENTS = Hash.new(100).merge("INR" => 10_000).freeze

  Result = Struct.new(:draw, :errors, keyword_init: true) do
    def ok? = errors.empty?
    def error = errors.to_sentence
  end

  def self.call(loan, drawn_on:, amount_cents:, client_token:, user:) = new(loan, drawn_on, amount_cents, client_token, user).call

  def initialize(loan, drawn_on, amount_cents, client_token, user)
    @loan = loan
    @drawn_on = drawn_on
    @amount_cents = amount_cents.to_d
    @client_token = client_token
    @user = user
    @errors = []
  end

  def call
    draw = nil
    @loan.with_lock do
      # E4: the second click finds the first one's draw
      draw = @loan.loan_draws.find_by(client_token: @client_token)
      next if draw

      @version = @loan.reload.active_version
      check
      raise ActiveRecord::Rollback if @errors.any?

      first = @loan.loan_draws.none?
      draw = @loan.loan_draws.create!(entity_id: @loan.entity_id, drawn_on: @drawn_on, amount_cents: @amount_cents, client_token: @client_token, user: @user)
      buy(draw)
      keep_last_price
      LoanDuesRebuilder.call(@loan, @version, from: first ? nil : @drawn_on)
      LoanPositionRefresher.call(@loan)
    end
    Result.new(draw: @errors.empty? ? draw : nil, errors: @errors)
  rescue ActiveRecord::RecordInvalid => e
    Result.new(errors: e.record.errors.full_messages)
  end

  private

  def check
    # X8
    return @errors << "Approve the terms before lending" if @version.nil?
    return @errors << "This loan is closed" if @loan.status == "closed"
    # New money only: @draw is set by LoanDrawCorrector, and an old draw typed wrongly can still be put right
    return @errors << "This loan is in default, so no more can be lent on it" if @loan.in_default? && @draw.nil?
    # Restructured, but not back to performing
    return @errors << "Interest isn't counted on this loan yet, so no more can be lent on it. Return it to performing first" if @loan.interest_stopped? && @draw.nil?
    return @errors << "Enter the date the money was lent" if @drawn_on.nil?
    return @errors << "Enter an amount more than zero" unless @amount_cents.positive?

    issue = LoanTerms.date(@version.terms["issue_on"])
    maturity = @version.maturity_on || LoanTerms.date(Array(@version.terms["lines"]).last&.dig("due_on"))
    # X9, X6, X10
    @errors << "The loan starts on #{I18n.l(issue)}" if issue && @drawn_on < issue
    @errors << "The loan ends on #{I18n.l(maturity)}" if maturity && @drawn_on >= maturity
    @errors << "The date can't be in the future" if @drawn_on > Time.zone.today
    closed = LoanReceiptPoster.period_refusal(@loan, @drawn_on)
    @errors << closed if closed
    left = left_to_lend
    if @version.uploaded? && @amount_cents != @loan.commitment_cents
      # X13: the list assumes the whole loan is lent
      @errors << "This loan uses a payment list, so record the full #{money(@loan.commitment_cents)}"
    elsif @amount_cents > left
      # X5
      @errors << "Only #{money(left)} is left to draw"
    end
  end

  def left_to_lend = @loan.undrawn_cents

  # The cost is what the fund paid: face value × issue price, in the loan's currency. The purchase converts it to the
  # fund's currency at that day's accepted rate, and refuses when there is none (H17, X11). ref_id tells two equal draws on one day apart (E3)
  def buy(draw)
    price = (LoanTerms.number(@version.terms.dig("principal", "issue_price_pct")) || 100) / 100
    purchase = PortfolioInvestment.new(
      entity_id: @loan.entity_id, fund_id: @loan.fund_id, portfolio_company_id: @loan.portfolio_company_id,
      portfolio_company_name: @loan.borrower_name, investment_instrument_id: @loan.investment_instrument_id,
      investment_date: @drawn_on, quantity: @amount_cents / UNIT_CENTS[@loan.currency],
      ex_expenses_base_amount_cents: (@amount_cents * price).round, ref_id: draw.id, notes: "Loan draw"
    )
    result = PortfolioInvestmentCreate.call(portfolio_investment: purchase)
    unless result.success?
      @errors.concat(Array(result[:errors]).presence || purchase.errors.full_messages.presence || ["The holding purchase could not be saved"])
      raise ActiveRecord::Rollback
    end
    draw.update!(portfolio_investment: purchase)
    @loan.update!(status: "active", aggregate_portfolio_investment_id: purchase.aggregate_portfolio_investment_id)
  end

  # E1: a purchase saves its cost as that day's price, and the latest price wins. When the fund had already valued the
  # loan, its last price is saved again for the day, so lending more doesn't undo the valuation (a manual price beats a
  # cost price of the same date)
  def keep_last_price
    prices = Valuation.where(investment_instrument_id: @loan.investment_instrument_id)
    last = prices.where(source: "manual", valuation_date: ..@drawn_on).order(valuation_date: :desc, id: :desc).first
    # Nothing to keep: never valued by a person, or already valued that day or later
    return if last.nil? || prices.exists?(source: "manual", valuation_date: @drawn_on..)

    Valuation.create!(owner: @loan.portfolio_company, entity_id: @loan.entity_id, investment_instrument_id: @loan.investment_instrument_id,
                      valuation_date: @drawn_on, per_share_value_cents: last.per_share_value_cents, source: "manual", provider: last.provider)
  end

  def money(cents) = FundLedgerFormat.money(cents, @loan.currency)
end
