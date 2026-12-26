class StockConversion < ApplicationRecord
  include ForInvestor
  include Trackable.new

  belongs_to :entity
  belongs_to :from_portfolio_investment,
             -> { unscope(where: :snapshot_date) },
             class_name: "PortfolioInvestment"
  belongs_to :fund
  attr_readonly :fund_id # never moves to another fund (funds_api_security_policy_plan.md, B)
  belongs_to :from_instrument, class_name: "InvestmentInstrument"
  belongs_to :to_instrument, class_name: "InvestmentInstrument"
  belongs_to :to_portfolio_investment,
             -> { unscope(where: :snapshot_date) },
             class_name: "PortfolioInvestment", optional: true

  # Form-only; nothing new is stored. The target company is always to_instrument.portfolio_company.
  # - to_portfolio_company_id: only drives which instruments the form offers.
  # - confirm_cross_company: the explicit "yes, ABC → XYZ" tick a merger needs, because moving
  #   cost to another company is easy to do by mistake and hard to spot afterwards.
  attr_accessor :to_portfolio_company_id, :confirm_cross_company

  delegate :to_s, to: :from_portfolio_investment

  validates :to_quantity, :from_quantity, :conversion_date, presence: true
  validate :from_quantity_and_intruments
  validate :instruments_belong_to_entity
  validate :to_instrument_not_a_loan, on: :create
  validate :cross_company_requirements, on: :create, if: :cross_company?

  scope :fund_id, ->(fund_id) { where(fund_id:) }
  scope :entity_id, ->(entity_id) { where(entity_id:) }
  scope :from_instrument_id, ->(from_instrument_id) { where(from_instrument_id:) }
  scope :to_instrument_id, ->(to_instrument_id) { where(to_instrument_id:) }
  scope :from_portfolio_investment_id, ->(from_portfolio_investment_id) { where(from_portfolio_investment_id:) }
  scope :to_portfolio_investment_id, ->(to_portfolio_investment_id) { where(to_portfolio_investment_id:) }

  # Conversions that moved a holding to a different portfolio company (mergers).
  # There is no target-company column: it is the to_instrument's company.
  scope :cross_company, lambda {
    joins(:from_portfolio_investment, :to_instrument)
      .where("investment_instruments.portfolio_company_id <> portfolio_investments.portfolio_company_id")
  }

  def from_quantity_and_intruments
    errors.add(:from_quantity, "cannot be greater than net quantity") if to_portfolio_investment.nil? && from_quantity > from_portfolio_investment.net_quantity
    errors.add(:from_instrument, "cannot be the same as to instrument") if from_instrument == to_instrument
  end

  # to_instrument_id comes straight from the form, and the policy only checks the conversion's
  # own entity/fund. Without this, a crafted id could point at another tenant's instrument.
  def instruments_belong_to_entity
    return if to_instrument.nil? || from_portfolio_investment.nil?

    errors.add(:to_instrument, "must belong to this entity") if to_instrument.entity_id != from_portfolio_investment.entity_id
  end

  # A loan's holding grows only when money is lent (X20 — debt-fund-management)
  def to_instrument_not_a_loan
    return if to_instrument_id.nil? || from_portfolio_investment.nil?

    errors.add(:base, LoanMadeRows::CONVERT_REFUSED) if Loan.exists?(fund_id: from_portfolio_investment.fund_id, investment_instrument_id: to_instrument_id)
  end

  # A merger: ABC's holding becomes an instrument of XYZ. It is not a sale/purchase - the ledger
  # and IRR already treat every conversion as a transfer of cost - but it moves the holding to
  # a different company, so it is confirmed explicitly and needs a price for XYZ.
  def cross_company?
    from_company_id = from_portfolio_investment&.portfolio_company_id
    to_company_id = to_instrument&.portfolio_company_id
    from_company_id.present? && to_company_id.present? && from_company_id != to_company_id
  end

  def from_portfolio_company
    from_portfolio_investment.portfolio_company
  end

  def to_portfolio_company
    to_instrument.portfolio_company
  end

  def fix_bad_transfers
    StockConversion.find_each do |sc|
      sc.from_portfolio_investment.transfer_quantity = 0
      sc.from_portfolio_investment.save

      sc.from_portfolio_investment.transfer_quantity += sc.from_quantity
      PortfolioInvestmentUpdate.call(portfolio_investment: sc.from_portfolio_investment)
    end
  end

  private

  def cross_company_requirements
    from_name = from_portfolio_company.investor_name
    to_name = to_portfolio_company.investor_name
    errors.add(:base, "Please confirm the transfer from #{from_name} to #{to_name}") unless ActiveModel::Type::Boolean.new.cast(confirm_cross_company)
    errors.add(:to_instrument, "must belong to a portfolio company") unless to_portfolio_company.category.to_s.casecmp?("portfolio company")
    return if conversion_date.blank?

    # Same lookup the holding's FMV uses (PortfolioComputations#latest_valuation_on). A plain
    # Valuation.exists? would accept a price the fund does not (e.g. market data on a
    # manual-only fund) and then every as-of / allocation / IRR run valuing XYZ would fail.
    price = PriceResolver.lookup(instrument: to_instrument, owner: to_portfolio_company, as_of: conversion_date, policy: SourcePolicy.for(fund))
    return if price&.valuation

    errors.add(:base, "#{to_name} has no valuation for #{to_instrument.name} on or before #{I18n.l(conversion_date)}. Add one before converting.")
  end
end
