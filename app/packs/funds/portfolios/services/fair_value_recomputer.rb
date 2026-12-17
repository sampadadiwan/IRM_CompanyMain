# PF-G3: recomputes the fair value of a set of portfolio investments, one at a time, and says how it went.
# Shared by the holding page's Recompute button (RecomputeHoldingFairValueJob), the nightly FairValueDueJob and
# RecomputeBuysForRatesJob. B4 review items 3 and 4:
#   - a PortfolioInvestmentUpdate that fails (a validation, a missing rate) is counted, never reported as done
#   - one investment that raises does not stop the rest (as TrackingCurrencyJob#convert_portfolio_investments)
#   - ActiveRecord::Deadlocked is NOT swallowed, so the job's retry_on (ApplicationJob) can run it again
class FairValueRecomputer
  Result = Struct.new(:recomputed, :failed, :first_error, keyword_init: true) do
    def failures? = failed.positive?
  end

  # scope: a PortfolioInvestment relation (held buys). Yields nothing; returns a Result.
  def self.call(scope, label: "FairValueRecomputer")
    result = Result.new(recomputed: 0, failed: 0, first_error: nil)
    FxRateResolver.with_cache do
      # Sold/transferred quantities per batch in two grouped queries; batches of 1,000 by id (H6)
      PortfolioInvestment.find_each_with_buy_quantities(scope) do |portfolio_investment|
        outcome = PortfolioInvestmentUpdate.call(portfolio_investment:)
        if outcome.success?
          result.recomputed += 1
        else
          note_failure(result, label, portfolio_investment, outcome[:errors].presence || portfolio_investment.errors.full_messages.to_sentence)
        end
      rescue ActiveRecord::Deadlocked
        raise
      rescue StandardError => e
        note_failure(result, label, portfolio_investment, e.message)
      end
    end
    result
  end

  # B4 review item 6: the held buys whose stored rate is one of these rates, or a derived rate built from one of
  # them as a leg. ExchangeRatePortfolioInvestmentJob only looks at the rate's own currency pair, so a buy priced
  # through a cross / reverse rate (stored as a derived row) is missed when only a leg changes or is deleted.
  # Scoped to the entity (portfolio_investments has no index on fmv_exchange_rate_id; entity_id narrows the scan).
  def self.buys_on_rates(entity_id, rate_ids)
    derived_ids = ExchangeRate.where(entity_id:, source: "derived").where(leg1_id: rate_ids).or(ExchangeRate.where(entity_id:, source: "derived", leg2_id: rate_ids)).ids
    PortfolioInvestment.where(entity_id:).buys.where("portfolio_investments.net_quantity > 0")
                       .where(fmv_exchange_rate_id: rate_ids + derived_ids)
  end

  def self.note_failure(result, label, portfolio_investment, message)
    result.failed += 1
    message = message.to_s.presence || "could not be saved"
    result.first_error ||= "PI #{portfolio_investment.id}: #{message}".truncate(200)
    Rails.logger.error "#{label}: PI #{portfolio_investment.id} not recomputed: #{message}"
  end
end
