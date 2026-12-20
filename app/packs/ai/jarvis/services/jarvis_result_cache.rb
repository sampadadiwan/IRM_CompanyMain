# frozen_string_literal: true

# What a lookup returned, kept in Redis so Rails can draw the answer table, comparison, chart and tiles from it later (design
# D5, D12): the tool name and arguments, the column names, up to 500 rows of scalar values, the full row count and when it was
# fetched. Investor names and amounts sit here for the rest of the session (at most 15 minutes) and are never written to MySQL.
#
# Bounded three ways so Redis stays small (D12, R8): at most MAX_CACHED_ROWS rows an entry, at most MAX_ENTRY_BYTES an entry
# (rows are trimmed from the end and the entry marked `cut`), and at most MAX_ENTRIES entries a session (the 13th evicts the
# oldest, tracked in the list jarvis:results:<sid>). How many rows are SHOWN is a separate, smaller bound
# (JarvisAnswerTable::MAX_SHOWN_ROWS).
#
# Redis, not Rails.cache: Solid Cache can evict and test uses :null_store (the reason SupportAssistantLimits gives).
#
# @see openspec/changes/add-jarvis-console/lld.md (Redis keys, Method Contracts)
module JarvisResultCache
  MAX_CACHED_ROWS = 500
  MAX_ENTRY_BYTES = 262_144
  MAX_ENTRIES = 12

  module_function

  # @param session [JarvisSession]
  # @param call_ref [String]
  # @param data [Hash] tool:, args:, columns:, rows:, total:, fetched_at:, for_model:
  # @return [Boolean] false when Redis could not be written (the table later reads "unknown reference")
  def write(session, call_ref, data)
    ttl = [(session.expires_at - Time.current).ceil, 1].max
    payload = bounded(data)
    redis = JarvisLimits.redis
    # E111 — SET, then move the ref to the newest end of the list, in one transaction so two lookups cannot evict the same ref
    redis.multi do |tx|
      tx.set(key(session, call_ref), payload, ex: ttl)
      tx.lrem(list_key(session), 0, call_ref)
      tx.rpush(list_key(session), call_ref)
      tx.expire(list_key(session), ttl)
    end
    evict_oldest(session)
    true
  rescue Redis::BaseError => e
    Rails.logger.warn("[JarvisResultCache] write skipped session=#{session.id} call_ref=#{call_ref}: #{e.class} #{e.message}")
    false
  end

  # @return [Hash, nil] the stored entry (string keys), nil when unknown, expired, evicted or Redis is down
  def read(session, call_ref)
    raw = JarvisLimits.redis.get(key(session, call_ref))
    raw && JSON.parse(raw)
  rescue Redis::BaseError => e
    Rails.logger.warn("[JarvisResultCache] read failed session=#{session.id} call_ref=#{call_ref}: #{e.class} #{e.message}")
    nil
  end

  # @return [Array<Array(String, Hash)>] every lookup still held for the session, oldest first, as [call_ref, entry] (a note is written from these)
  def entries(session)
    JarvisLimits.redis.lrange(list_key(session), 0, -1).filter_map { |ref| (entry = read(session, ref)) && [ref, entry] }
  rescue Redis::BaseError
    []
  end

  # The key carries the session id, so one session can never read another's entry (X14)
  def key(session, call_ref)
    "jarvis:result:#{session.id}:#{call_ref}"
  end

  # The refs kept for the session, oldest first
  def list_key(session)
    "jarvis:results:#{session.id}"
  end

  # E112 — rows beyond the row cap, then rows that do not fit the byte cap (binary halving from the end), are dropped and the
  # entry says so with cut: true; `total` keeps the real row count
  def bounded(data)
    entry = data.deep_stringify_keys
    rows = entry["rows"].to_a
    keep = [rows.size, MAX_CACHED_ROWS].min
    json = entry.merge("rows" => rows.first(keep), "cut" => entry["truncated"] == true || keep < entry.fetch("total", rows.size).to_i).to_json
    return json if json.bytesize <= MAX_ENTRY_BYTES

    low = 0
    high = keep
    best = entry.merge("rows" => [], "cut" => true).to_json
    while low < high
      mid = (low + high + 1) / 2
      candidate = entry.merge("rows" => rows.first(mid), "cut" => true).to_json
      if candidate.bytesize <= MAX_ENTRY_BYTES
        best = candidate
        low = mid
      else
        high = mid - 1
      end
    end
    best
  end

  # The 13th entry drops the oldest: its key is deleted and it reads "unknown lookup reference" from then on
  def evict_oldest(session)
    redis = JarvisLimits.redis
    while redis.llen(list_key(session)) > MAX_ENTRIES
      oldest = redis.lpop(list_key(session))
      redis.del(key(session, oldest)) if oldest
    end
  end
end
