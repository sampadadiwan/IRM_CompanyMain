# frozen_string_literal: true

# What Jarvis lets a user do, and how much: the global defaults, the ceilings CapHive cannot sell past, and each firm's
# own allowance (design D9). A firm's allowance lives in four nullable columns on entity_settings; blank = the default,
# so changing a default reaches every firm without a data migration.
#
#   sessions_per_day     — sessions one user may start in a day (default 100)
#   lookups_per_session  — lookups one session may make (default 150), snapshotted onto the session at start
#   lookups_per_minute   — lookups one user may make in a minute (default 30), snapshotted onto the session at start
#   retention_days       — how long turn and lookup records are kept (default 90)
#
# Counting the day's sessions reads jarvis_sessions (indexed on user_id, created_at). The per-minute counter in Redis
# and #lookup_allowed! arrive with the lookup runner (phase 2, task 2.3).
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (D9), lld.md (Method Contracts › JarvisLimits)
module JarvisLimits
  Allowance = Struct.new(:sessions_per_day, :lookups_per_session, :lookups_per_minute, :retention_days)

  DEFAULTS = { sessions_per_day: 100, lookups_per_session: 150, lookups_per_minute: 30, retention_days: 90 }.freeze
  # The ceilings protect the database (per minute) and keep PII retention bounded whatever CapHive sells
  CEILINGS = { sessions_per_day: 1.., lookups_per_session: 1.., lookups_per_minute: 1..120, retention_days: 30..3650 }.freeze

  # E24 — how many times one session may ask for a fresh Gemini token. Not a firm allowance: it only stops a looping
  # browser from minting tokens on Google's quota (each reconnect is a Google call made with the firm's key).
  RECONNECTS_PER_SESSION = 5
  RECONNECT_LIMIT_MESSAGE = "Jarvis has reconnected too many times in this session — start a new one."

  # Messages Jarvis speaks or the panel shows; %{n} is the firm's actual limit (E1, E22)
  DAILY_LIMIT_MESSAGE = "You've reached today's Jarvis limit of %<n>d sessions. Try again tomorrow."
  SESSION_LIMIT_MESSAGE = "I've hit this session's limit of %<n>d lookups — start a new one."
  MINUTE_LIMIT_MESSAGE = "I've hit the limit of %<n>d lookups a minute — try again in a moment."

  module_function

  # @param entity [Entity] its entity_setting is read as already loaded (no extra query when the caller preloaded it)
  # @return [Allowance] E19 — each value the firm's own, or the default when blank
  def for(entity)
    setting = entity.entity_setting
    Allowance.new(*DEFAULTS.map { |key, default| setting&.public_send(:"jarvis_#{key}") || default })
  end

  # @param user [User]
  # @return [Boolean] E1, E18, E22 — the user has started fewer sessions today than the firm's daily limit
  def session_allowed?(user)
    sessions_today(user) < self.for(user.entity).sessions_per_day
  end

  # @return [String] E1 — the daily-limit message with the firm's number in it
  def daily_limit_message(user)
    format(DAILY_LIMIT_MESSAGE, n: self.for(user.entity).sessions_per_day)
  end

  # E5, E6, E21 — may this session make one more lookup? Call once per NEW call_ref, with the session row locked
  # (JarvisToolRunner holds session.with_lock), so two parallel calls cannot both take the 150th slot. Counts the lookup
  # when it is allowed: lookups_count += 1 and one entry in the user's last-minute window.
  #
  # The limits are the session's own snapshots (D9), so no entity_settings read and a later change applies from the next
  # session. The minute window is a Redis sorted set of the user's lookup times (sliding 60 s, across their sessions);
  # a Redis outage leaves the per-session count as the only cap.
  #
  # @param session [JarvisSession] locked
  # @return [true, Array(Symbol, Integer)] true, or [:session_limit, n] / [:minute_limit, n] for the message
  def lookup_allowed!(session)
    return [:session_limit, session.lookup_limit] if session.lookups_count >= session.lookup_limit

    return [:minute_limit, session.minute_limit] unless minute_slot_taken?(session)

    session.update!(lookups_count: session.lookups_count + 1)
    true
  end

  # @return [String] the words Jarvis speaks for a refusal from #lookup_allowed!
  def lookup_refusal_message(reason, limit)
    format(reason == :session_limit ? SESSION_LIMIT_MESSAGE : MINUTE_LIMIT_MESSAGE, n: limit)
  end

  # @return [Boolean] false when the user already made minute_limit lookups in the last 60 seconds
  def minute_slot_taken?(session)
    key = "jarvis:lookups:#{session.user_id}"
    now = Time.current.to_f
    taken = redis.multi do |tx|
      tx.zremrangebyscore(key, 0, now - 60)
      tx.zcard(key)
    end.last
    return false if taken >= session.minute_limit

    redis.multi do |tx|
      tx.zadd(key, now, "#{now}-#{SecureRandom.hex(4)}")
      tx.expire(key, 120)
    end
    true
  rescue Redis::BaseError => e
    Rails.logger.warn("[JarvisLimits] could not count a lookup for user=#{session.user_id}: #{e.class} #{e.message}")
    true
  end

  # E24 — counts one reconnect and says whether it is still within the cap. Redis (key dies with the session's time);
  # a Redis outage lets the reconnect through, as the cap is a cost guard, not a security boundary.
  #
  # @param session [JarvisSession]
  # @return [Boolean]
  def reconnect_allowed?(session)
    key = "jarvis:reconnects:#{session.id}"
    count = redis.multi do |tx|
      tx.incr(key)
      tx.expire(key, [(session.expires_at - Time.current).ceil, 1].max)
    end.first
    count <= RECONNECTS_PER_SESSION
  rescue Redis::BaseError => e
    Rails.logger.warn("[JarvisLimits] could not count a reconnect for session=#{session.id}: #{e.class} #{e.message}")
    true
  end

  # Short timeouts and no reconnect retry: this runs inside a web request, so a dead Redis must cost milliseconds.
  # Not Rails.cache (Solid Cache evicts, :null_store in test), the same reason as SupportAssistantLimits.
  def redis
    @redis ||= Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/1"),
                         connect_timeout: 0.5, read_timeout: 0.5, write_timeout: 0.5, reconnect_attempts: 0)
  end

  # @return [Integer] sessions the user started today (the day boundary is Time.zone.today, as SupportAssistantLimits)
  def sessions_today(user)
    JarvisSession.where(user_id: user.id, created_at: Time.zone.today.all_day).count
  end
end
