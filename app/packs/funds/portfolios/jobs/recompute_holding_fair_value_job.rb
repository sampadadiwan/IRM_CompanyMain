# PF-G3: the holding page's "Recompute fair value" button. Recomputes only this holding's held buys
# with today's accepted price and rate; fund ratios are not recomputed (the expensive work stays off the
# request, and nothing else changes).
class RecomputeHoldingFairValueJob < ApplicationJob
  queue_as :default

  # B4 review item 9: a second press while a run is going does nothing. The claim lives in Redis (the same
  # SET NX EX pattern as IntegrationShowcasePrepareJob) and expires, so a crashed run cannot block the holding.
  CLAIM_TTL = 900
  # B4 review round 2, item 6: the claim holds a random token and is deleted only while it still holds ours, so a run
  # that outlived its TTL cannot delete the claim a newer run has taken since (compare-and-delete in Lua)
  RELEASE_SCRIPT = "if redis.call('GET', KEYS[1]) == ARGV[1] then return redis.call('DEL', KEYS[1]) else return 0 end".freeze

  def perform(aggregate_portfolio_investment_id, user_id = nil)
    holding = AggregatePortfolioInvestment.find_by(id: aggregate_portfolio_investment_id)
    return unless holding

    key = "recompute_holding_fair_value:#{holding.id}"
    token = SecureRandom.hex(16)
    claimed = Sidekiq.redis { |r| r.call("SET", key, token, "NX", "EX", CLAIM_TTL) } == "OK"
    unless claimed
      Rails.logger.info("RecomputeHoldingFairValueJob #{holding.id}: already running, skipped")
      # The user pressed the button and would otherwise hear nothing
      UserAlert.new(user_id:, message: "Fair value for #{holding} is already being recomputed.", level: "info").broadcast if user_id
      return
    end

    begin
      result = nil
      Chewy.strategy(:sidekiq) do
        # Held buys only: a sale has no fair value, and a fully sold buy has nothing to value
        held = holding.portfolio_investments.buys.where("portfolio_investments.net_quantity > 0")
        result = FairValueRecomputer.call(held, label: "RecomputeHoldingFairValueJob #{holding.id}")
      end
      notify(user_id, holding, result)
    ensure
      # Only the run whose token is still in the claim releases it
      Sidekiq.redis { |r| r.call("EVAL", RELEASE_SCRIPT, 1, key, token) }
    end
  rescue ActiveRecord::Deadlocked
    # Let ApplicationJob's retry_on run it again (the work is idempotent)
    raise
  rescue StandardError => e
    Rails.logger.error "RecomputeHoldingFairValueJob #{aggregate_portfolio_investment_id}: #{e.message}"
    UserAlert.new(user_id:, message: "Fair value could not be recomputed: #{e.message.truncate(200)}", level: "danger").broadcast if user_id
  end

  private

  # B4 review item 3: a failed save is reported as a failure, never as "recomputed"
  def notify(user_id, holding, result)
    return unless user_id

    if result.failures?
      UserAlert.new(user_id:, message: "Fair value for #{holding}: #{result.recomputed} recomputed, #{result.failed} could not be saved: #{result.first_error}",
                    level: "danger").broadcast
    else
      UserAlert.new(user_id:, message: "Fair value recomputed for #{holding} (#{result.recomputed} buys).", level: "success").broadcast
    end
  end
end
