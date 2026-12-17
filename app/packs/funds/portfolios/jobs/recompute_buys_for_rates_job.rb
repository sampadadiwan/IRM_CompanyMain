# PF-G3 (B4 review item 6): recomputes the held buys that were valued with a rate that has since been deleted
# (ExchangeRate after_destroy_commit) or changed. Covers buys priced through a derived rate whose leg is that
# rate, which the pair-based ExchangeRatePortfolioInvestmentJob cannot see. Runs on :low.
#
# B4 review round 2, item 5: deleting a rate upload destroys its rates one by one (~1,570 for a year of daily
# rates). Each destroy only calls `RecomputeBuysForRatesJob.enqueue_for`, which adds the rate id to a per-entity
# Redis set and enqueues ONE job per entity, a minute later, guarded by SET NX. The job drains the set, so the
# whole upload is recomputed once.
class RecomputeBuysForRatesJob < ApplicationJob
  queue_as :low

  DELAY = 1.minute
  # The ids set outlives a lost job for a day; the guard outlives the delay with room for a slow queue
  IDS_TTL = 1.day.to_i
  GUARD_TTL = 10.minutes.to_i
  DRAIN_BATCH = 5_000

  def self.ids_key(entity_id) = "recompute_buys_for_rates:ids:#{entity_id}"
  def self.guard_key(entity_id) = "recompute_buys_for_rates:queued:#{entity_id}"

  # Called from ExchangeRate#after_destroy_commit
  def self.enqueue_for(entity_id, rate_id)
    first = Sidekiq.redis do |r|
      r.call("SADD", ids_key(entity_id), rate_id)
      r.call("EXPIRE", ids_key(entity_id), IDS_TTL)
      # Only the destroy that wins the guard enqueues; the others just added their id
      r.call("SET", guard_key(entity_id), "1", "NX", "EX", GUARD_TTL) == "OK"
    end
    return unless first

    begin
      set(wait: DELAY).perform_later(entity_id)
    rescue StandardError
      # Nothing was queued: free the guard so the next destroy can enqueue; the ids stay in the set
      Sidekiq.redis { |r| r.call("DEL", guard_key(entity_id)) }
      raise
    end
  end

  # rate_ids: kept so a job enqueued before this change (entity, [ids]) still works; it joins the set and drains it
  def perform(entity_id, rate_ids = nil)
    # Released first: a rate destroyed from here on starts the next job
    Sidekiq.redis do |r|
      r.call("SADD", self.class.ids_key(entity_id), *Array(rate_ids)) if rate_ids.present?
      r.call("DEL", self.class.guard_key(entity_id))
    end
    # Read, not popped: the ids leave the set only once they have been recomputed, so a failure loses none
    ids = read_ids(entity_id)
    return if ids.empty?

    recompute(entity_id, ids)
    # Ids added by destroys during the recompute are not in `ids`, so they stay for the next job
    Sidekiq.redis { |r| ids.each_slice(DRAIN_BATCH) { |slice| r.call("SREM", self.class.ids_key(entity_id), *slice) } }
    nil
  end

  private

  def read_ids(entity_id)
    Sidekiq.redis { |r| Array(r.call("SMEMBERS", self.class.ids_key(entity_id))).map(&:to_i) }
  end

  def recompute(entity_id, ids)
    result = nil
    Chewy.strategy(:sidekiq) do
      result = FairValueRecomputer.call(FairValueRecomputer.buys_on_rates(entity_id, ids),
                                        label: "RecomputeBuysForRatesJob entity #{entity_id}")
    end
    # No user to tell: a deleted rate has no one to answer to. When every rate of a pair is gone the buys cannot be
    # priced; the log is the record.
    if result.failures?
      Rails.logger.error "RecomputeBuysForRatesJob entity #{entity_id}: #{result.failed} buys not recomputed after " \
                         "#{ids.size} rate(s) were deleted (#{ids.first(10).join(', ')}), first: #{result.first_error}"
    end
  end
end
