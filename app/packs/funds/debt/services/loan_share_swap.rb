# ⑤ Swaps part of a loan's holding for shares in the borrower, and takes it back. The portfolio's own StockConverter and
# StockConverterReverse do the work, called exactly as they are, once per draw, in the order the fund sells.
#
# The shares always get a line (instrument) of their own, because a price belongs to a line: shares of the borrower the fund
# already holds must keep theirs (H-J). Each new purchase carries its draw's id, so two equal draws of one day are both
# accepted (E-K).
# The caller holds the loan's lock and works inside a transaction; anything that fails is raised as Refused.
# Worked examples H-E, H-J, E-J, E-K, E-N, E-O, X-I, X-P, X-R — openspec/changes/debt-fund-management/phase4-restructure.md
class LoanShareSwap
  NOTES = "Swapped for shares in a loan restructure".freeze

  class << self
    # X-P: why these shares can't have this name, or nil. An empty line left by a swap that was undone is used again (E-O)
    def name_problem(loan, name, currency)
      return "Enter a name for the shares" if name.blank?

      taken = InvestmentInstrument.where(portfolio_company_id: loan.portfolio_company_id).find_by("LOWER(name) = ?", name.downcase)
      "#{taken.name} already exists. Give these shares their own name, so its value doesn't change" if taken && !reusable?(taken, loan, currency)
    end

    def reusable?(line, loan, currency)
      line.currency == currency && LoanCreditDecision.exists?(share_instrument_id: line.id, loan_id: loan.id, status: "undone") &&
        PortfolioInvestment.include_proforma.where(investment_instrument_id: line.id).none?
    end

    # The conversions a restructure made. Nobody else can convert a loan's purchase, so the draws' purchases are enough
    def conversions(loans)
      StockConversion.where(from_portfolio_investment_id: LoanDraw.where(loan_id: loans).where.not(portfolio_investment_id: nil).select(:portfolio_investment_id))
    end
  end

  def initialize(loan)
    @loan = loan
  end

  # @param units [BigDecimal] units that leave the loan; all: every unit is swapped
  # @return [Hash] line: the InvestmentInstrument, notes: { purchase id => its notes before }
  def call(units:, all:, count:, name:, currency:, price_cents:, on:)
    lots = LoanHoldingSale.lots(@loan).to_a
    line = line_for(name, currency)
    draws = LoanDraw.where(portfolio_investment_id: lots.map(&:id)).pluck(:portfolio_investment_id, :id).to_h
    parts = split(lots, units, all)
    shares = share_out(parts.map(&:last), count)
    notes = parts.to_h { |lot, _| [lot.id.to_s, lot.notes] }
    parts.each_with_index do |(lot, taken), i|
      bought = convert(lot, taken, line, shares[i], on)
      # Before the next one: this is what tells two equal purchases of one day apart (E-K)
      bought.update_columns(ref_id: draws.fetch(lot.id, @loan.id))
    end
    price!(line, price_cents, on)
    { line:, notes: }
  end

  # X-I, X-R: why the swap can't be taken back, or nil
  def undo_refusal(line)
    return if line.nil?

    mine = self.class.conversions(@loan.id).where(to_instrument_id: line.id).to_a
    ids = mine.map(&:to_portfolio_investment_id)
    others = PortfolioInvestment.where(investment_instrument_id: line.id).where.not(id: ids)
    return "Some of the shares have been sold. Remove that sale first" if others.exists?(quantity: ...0)
    # Their value would go with the swap's prices
    return "More shares were bought on the line #{line.name} since. Taking the swap back would remove their value, so remove that purchase first" if others.exists?

    "The shares have been split, combined or converted since. Take that back first" if changed?(mine)
  end

  # @param notes [Hash] as `call` returned them
  def undo(line, notes)
    self.class.conversions(@loan.id).where(to_instrument_id: line.id).order(id: :desc).each do |conversion|
      from = conversion.from_portfolio_investment_id
      result = StockConverterReverse.call(stock_conversion: conversion)
      raise LoanCreditEffects::Refused, conversion.errors.full_messages.to_sentence.presence || "The swap could not be taken back" unless result.success?

      # The converter empties them
      PortfolioInvestment.where(id: from).update_all(notes: notes.to_h[from.to_s])
    end
    # Nobody holds the line now, so nothing is valued by these
    Valuation.where(entity_id: @loan.entity_id, investment_instrument_id: line.id).find_each(&:destroy!)
  end

  private

  def line_for(name, currency)
    InvestmentInstrument.where(portfolio_company_id: @loan.portfolio_company_id).find_by("LOWER(name) = ?", name.downcase) ||
      InvestmentInstrument.create!(entity_id: @loan.entity_id, portfolio_company: @loan.portfolio_company, name:, currency:, category: "Unlisted", sub_category: "Equity")
  end

  # [[purchase, units], …]: oldest first, or the same share of each, as AttributionService sells. A conversion keeps 2 decimals
  def split(lots, units, all)
    held = lots.sum(0.to_d) { |lot| lot.net_quantity.to_d }
    average = @loan.fund.portfolio_cost_type == "WTD_AVG"
    units = units.to_d.round(2)
    left = units
    lots.each_with_index.filter_map do |lot, i|
      has = lot.net_quantity.to_d.floor(2)
      taken = if all then has
              elsif average && i < lots.size - 1 then [(units * lot.net_quantity.to_d / held).round(2), has, left].min
              else [has, left].min
              end
      left -= taken
      [lot, taken] if taken.positive?
    end
  end

  # The shares over the purchases, by their units; the last takes what rounding leaves, so they add up. Whole shares when a
  # whole number was agreed and each purchase gets at least one
  def share_out(units, count)
    [(0 if count.frac.zero?), 2].compact.each do |digits|
      total = units.sum
      running = 0.to_d
      given = 0.to_d
      shares = units.each_with_index.map do |taken, i|
        running += taken
        upto = i == units.size - 1 ? count : (count * running / total).round(digits)
        (upto - given).tap { given = upto }
      end
      return shares if shares.all?(&:positive?)
    end
    raise LoanCreditEffects::Refused, "There are too few shares to share out over #{units.size} draws"
  end

  def convert(lot, units, line, shares, on)
    conversion = StockConversion.new(entity: @loan.entity, fund: @loan.fund, from_portfolio_investment: lot, from_instrument: @loan.investment_instrument, to_instrument: line,
                                     from_quantity: units, to_quantity: shares, conversion_date: on, notes: NOTES)
    result = StockConverter.call(stock_conversion: conversion)
    bought = conversion.to_portfolio_investment
    raise LoanCreditEffects::Refused, conversion.errors.full_messages.to_sentence.presence || "The shares could not be added to the fund's investments" unless result.success? && bought

    bought
  end

  # The price of one share on the day, as a person's own valuation: it wins over the cost price the converter saves
  def price!(line, price_cents, on)
    valuation = Valuation.find_or_initialize_by(owner: @loan.portfolio_company, entity_id: @loan.entity_id, investment_instrument_id: line.id, valuation_date: on, source: "manual")
    valuation.update!(per_share_value_cents: price_cents)
  end

  def changed?(conversions)
    bought = PortfolioInvestment.where(id: conversions.map(&:to_portfolio_investment_id)).index_by(&:id)
    conversions.any? do |conversion|
      lot = bought[conversion.to_portfolio_investment_id]
      lot.nil? || lot.quantity.to_d != conversion.to_quantity.to_d || lot.transfer_quantity.to_d.nonzero?
    end
  end
end
