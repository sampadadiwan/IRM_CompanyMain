# frozen_string_literal: true

# The Support Assistant's per-user limits, shared by the web window (SupportAgentChatsController) and WhatsApp
# (WhatsappChatDispatcher), so both channels refuse the same questions with the same words (security fixes F4, F5).
#
#   too_long?            — E9, E56: a question over 2,000 characters
#   daily_limit_reached? — E40, E55, X70: 50 questions per user per assistant per day, web and WhatsApp together
#   count_question       — records one accepted question in a counter that deleting a conversation cannot lower
#
# Where the day's count lives (X70): Redis, key support_assistant:questions:<user_id>:<agent_id>:<YYYY-MM-DD>,
# expiring after 48 hours. Not Rails.cache: that is Solid Cache in production and staging (a table that evicts
# old entries when it fills, which would hand questions back) and :null_store in test. Today's saved questions
# are counted as well and the larger number wins, so a Redis outage or a lost key still leaves the cap at the
# questions saved today — the cap as it was before this fix, never no cap.
#
# Callers check and count under the user's row lock (User#with_lock), so two questions sent at once cannot both
# pass at 49.
#
# @see docs/security/support_assistant_security_fixes.md (F4, F5)
module SupportAssistantLimits
  MAX_QUESTION_LENGTH = 2_000
  DAILY_QUESTION_LIMIT = 50
  TOO_LONG = "Question is too long (2,000 characters at most)"
  DAILY_LIMIT_REACHED = "You've reached today's limit of 50 questions. Please try again tomorrow or contact support."
  COUNTER_TTL = 48.hours

  module_function

  # @param message [String]
  # @return [Boolean] E9, E56 — more than MAX_QUESTION_LENGTH characters
  def too_long?(message)
    message.to_s.length > MAX_QUESTION_LENGTH
  end

  # @param entity [Entity, nil]
  # @return [Integer] the firm's own cap (entity_settings.support_questions_per_day, set by CapHive super admins) or the default 50
  def daily_limit(entity)
    entity&.entity_setting&.support_questions_per_day || DAILY_QUESTION_LIMIT
  end

  # @return [String] the refusal with the firm's number in it (the default words are DAILY_LIMIT_REACHED)
  def daily_limit_message(entity)
    "You've reached today's limit of #{daily_limit(entity)} questions. Please try again tomorrow or contact support."
  end

  # @param user [User]
  # @param agent [SupportAgent]
  # @return [Boolean] E40, E55, X70 — today's questions have reached the firm's cap (50 unless a super admin set another)
  def daily_limit_reached?(user, agent)
    questions_today(user, agent) >= daily_limit(agent.entity)
  end

  # Hands one question back: a deep dive cancelled before any model call started cost the firm nothing (owner decision 2026-12-18)
  #
  # @return [void]
  def uncount_question(user, agent)
    key = counter_key(user, agent)
    redis.decr(key) if redis.get(key).to_i.positive?
  rescue Redis::BaseError => e
    Rails.logger.warn("[SupportAssistantLimits] could not hand back a question for user=#{user.id}: #{e.class} #{e.message}")
  end

  # @return [Integer] the larger of the counter and the questions saved today (see the header)
  def questions_today(user, agent)
    [counted_today(user, agent), saved_today(user, agent)].max
  end

  # X70 — one accepted question. Called once per new question (a repeated request id is not counted again, E2).
  #
  # @return [void]
  def count_question(user, agent)
    key = counter_key(user, agent)
    # Increment and (re)set the expiry together, so a key never outlives two days
    redis.multi do |transaction|
      transaction.incr(key)
      transaction.expire(key, COUNTER_TTL.to_i)
    end
  rescue Redis::BaseError => e
    # The saved questions still cap the day (questions_today); the miss is logged, the question goes ahead
    Rails.logger.warn("[SupportAssistantLimits] could not count a question for user=#{user.id}: #{e.class} #{e.message}")
  end

  # @return [Integer] the Redis counter, or 0 when Redis cannot be read
  def counted_today(user, agent)
    redis.get(counter_key(user, agent)).to_i
  rescue Redis::BaseError => e
    Rails.logger.warn("[SupportAssistantLimits] could not read the counter for user=#{user.id}: #{e.class} #{e.message}")
    0
  end

  # @return [Integer] E40 — the user's questions saved since midnight in this assistant's conversations (any channel)
  def saved_today(user, agent)
    sessions = AgentChatSession.where(support_agent_id: agent.id)
    # What support asked under "Login as" counts for the support user, not for the client
    asked = sessions.where(analyst_id: user.id, support_user_id: nil).or(sessions.where(support_user_id: user.id))
    AgentChatMessage.where(agent_chat_session_id: asked.select(:id), role: "user", created_at: Time.zone.today.all_day).count
  end

  # The day boundary is Time.zone.today, as for saved_today
  def counter_key(user, agent)
    "support_assistant:questions:#{user.id}:#{agent.id}:#{Time.zone.today.iso8601}"
  end

  # Short timeouts and no reconnect retry: this runs inside a web request and a WhatsApp job, so a dead Redis must
  # cost milliseconds; the saved-questions count covers the gap.
  def redis
    @redis ||= Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/1"),
                         connect_timeout: 0.5, read_timeout: 0.5, write_timeout: 0.5, reconnect_attempts: 0)
  end
end
