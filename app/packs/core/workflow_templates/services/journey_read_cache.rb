# A memo for journey checks that lives for ONE read-only page request, and nowhere else.
#
# The capital call / distribution journey asks the same questions from several checks and the
# warnings panel in one render - "which commitments skip doc gen?" (plucks every commitment's
# json_fields), "have all notices been sent?", "why are investors not emailed?" - about 10-20 queries
# a page view that all return the same answer. Inside a GET nothing changes those answers, so
# WithJourneyPanel switches this cache on around GET actions and the checks wrap their reads in
# JourneyReadCache.memo.
#
# Off everywhere else (jobs, POSTs, Turbo broadcasts rendered in jobs): memo then just runs the
# block, so a job that sends notices and re-evaluates the journey always sees fresh answers.
#
#   JourneyReadCache.around { render page }                  # WithJourneyPanel, GET only
#   JourneyReadCache.memo(:cc_notices_all_sent, call.id) { ... }
module JourneyReadCache
  KEY = :journey_read_cache

  # Run the block with the cache on (re-entrant: an inner call reuses the outer cache)
  def self.around
    outer = ActiveSupport::IsolatedExecutionState[KEY]
    ActiveSupport::IsolatedExecutionState[KEY] = outer || {}
    yield
  ensure
    ActiveSupport::IsolatedExecutionState[KEY] = outer
  end

  # The cached value for key, computing it once; without an active cache, just the block's value
  def self.memo(*key)
    cache = ActiveSupport::IsolatedExecutionState[KEY]
    return yield unless cache

    # fetch + store, so false and nil answers are cached too
    cache.fetch(key) { cache[key] = yield }
  end
end
