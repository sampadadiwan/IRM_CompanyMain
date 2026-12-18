# frozen_string_literal: true

# What a lookup returned, kept in Redis so Rails can draw the answer table from it later (design D5): the tool name and
# arguments, the column names, up to 50 rows of scalar values, the full row count and when it was fetched. Investor names
# and amounts sit here for the rest of the session (at most 15 minutes) and are never written to MySQL.
#
# Redis, not Rails.cache: Solid Cache can evict and test uses :null_store (the reason SupportAssistantLimits gives).
#
# @see openspec/changes/add-jarvis-voice-spike/lld.md (Schema Detail › Redis keys)
module JarvisResultCache
  MAX_ROWS = 50

  module_function

  # @param session [JarvisSession]
  # @param call_ref [String]
  # @param data [Hash] tool:, args:, columns:, rows:, total:, fetched_at:, for_model:
  # @return [Boolean] false when Redis could not be written (the table later reads "unknown reference")
  def write(session, call_ref, data)
    ttl = [(session.expires_at - Time.current).ceil, 1].max
    JarvisLimits.redis.set(key(session, call_ref), data.to_json, ex: ttl)
    true
  rescue Redis::BaseError => e
    Rails.logger.warn("[JarvisResultCache] write skipped session=#{session.id} call_ref=#{call_ref}: #{e.class} #{e.message}")
    false
  end

  # @return [Hash, nil] the stored entry (string keys), nil when unknown, expired or Redis is down
  def read(session, call_ref)
    raw = JarvisLimits.redis.get(key(session, call_ref))
    raw && JSON.parse(raw)
  rescue Redis::BaseError => e
    Rails.logger.warn("[JarvisResultCache] read failed session=#{session.id} call_ref=#{call_ref}: #{e.class} #{e.message}")
    nil
  end

  # The key carries the session id, so one session can never read another's entry (X14)
  def key(session, call_ref)
    "jarvis:result:#{session.id}:#{call_ref}"
  end
end
