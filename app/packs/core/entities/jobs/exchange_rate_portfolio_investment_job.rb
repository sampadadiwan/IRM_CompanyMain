class ExchangeRatePortfolioInvestmentJob < ApplicationJob
  queue_as :serial

  def perform(id)
    Chewy.strategy(:sidekiq) do
      @exchange_rate = ExchangeRate.find(id)
      portfolio_investments = self.class.portfolio_investments_for(@exchange_rate)

      count = portfolio_investments.count

      # Update the portfolio_investments - this will recompute the FMV based on latest exchange rate
      FxRateResolver.with_cache do
        # Each batch's sold/transferred quantities in two grouped queries, not two SUMs per investment
        PortfolioInvestment.find_each_with_buy_quantities(portfolio_investments) do |portfolio_investment|
          PortfolioInvestmentUpdate.call(portfolio_investment:)
        end
      end

      Rails.logger.debug { "Updated #{count} portfolio_investments due to exchange_rate change" }
    end
    nil
  end

  # The portfolio_investments this rate can change: same entity, instrument currency = rate.from, fund
  # currency = rate.to, in a fund that accepts the rate (E29 / E72). B4 review item 5: FairValueDueJob reuses
  # this on :low, with held_only so a sale or a fully sold buy is not walked.
  def self.portfolio_investments_for(rate, held_only: false)
    scope = rate.entity.portfolio_investments
                .joins(:investment_instrument, :fund)
                .where(investment_instruments: { currency: rate.from }).where(funds: { currency: rate.to })
    scope = scope.buys.where("portfolio_investments.net_quantity > 0") if held_only
    scope.where(fund_id: accepting_fund_ids(rate))
  end

  # Funds of the entity that would use this rate: a fund's own rate → that fund (while it uses its
  # own rates); otherwise every fund whose policy accepts the rate's source.
  def self.accepting_fund_ids(rate)
    funds = Fund.where(entity_id: rate.entity_id)
    if rate.owner_type == "Fund"
      funds.where(id: rate.owner_id).select { |f| f.features.use_own_fx_rates? }.map(&:id)
    else
      funds.select { |f| SourcePolicy.for(f).rate_sources.include?(rate.source) }.map(&:id)
    end
  end
end
