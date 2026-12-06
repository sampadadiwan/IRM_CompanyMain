# frozen_string_literal: true

# WhatsappInbox keeps each user's queue and lock in Redis, which outlives the per-run test database. User ids
# restart with every run, so a queue or lock left by an interrupted run would be picked up by a new user with
# the same id. Clear this worker's keys before each scenario (keys are prefixed by TEST_ENV_NUMBER).
Before do
  pattern = "whatsapp_inbox:#{ENV.fetch('TEST_ENV_NUMBER', '')}:*"
  Sidekiq.redis do |redis|
    keys = redis.call("KEYS", pattern)
    redis.call("DEL", *keys) if keys.any?
  end
rescue StandardError
  # Redis not running: scenarios that use WhatsApp fail on their own with a clear connection error
  nil
end
