# frozen_string_literal: true

# Puts one number's inbound WhatsApp messages through WhatsappChatDispatcher one at a time, in the order
# they arrived (W13). Keyed by the number, not the user: several logins can share one phone, and order is a
# property of the phone (openspec/changes/whatsapp-assistant-trust, design D5, E13).
#
# Why: people split one thought over several messages ("hi", "what is my", "commitment"), and WATI posts
# each as its own webhook. Each became its own Sidekiq job, the jobs ran in parallel, and they raced on
# the same session's state — two menus, or an answer to a half-question that overwrote the menu choice.
#
# How: each message is pushed onto a per-number Redis list. Whoever holds the per-number lock drains the
# list; a job that finds the lock taken just leaves its message there for the holder. After releasing,
# the holder checks the list once more, so a message pushed between its last pop and the release is not
# stranded.
#
#   job A: push m1 → lock ✓ → pop m1 → dispatch … → pop m2 → dispatch … → empty → release → re-check
#   job B: push m2 → lock ✗ → return (A answers m2)
#
# @see WhatsappAgentJob
class WhatsappInbox
  # Longer than one answer can take; refreshed before every message, so a long queue keeps it
  LOCK_TTL = 300
  # A message nobody drained within this time is dropped with the list
  QUEUE_TTL = 3600

  # @param wa_id [String] the sender's number (country code + phone), as WATI sends it
  # @param message_text [String]
  # @param conversation_id [String, nil]
  def self.deliver(wa_id:, message_text:, conversation_id: nil)
    payload = { "text" => message_text.to_s, "conversation_id" => conversation_id }.to_json
    redis do |r|
      r.call("RPUSH", queue_key(wa_id), payload)
      r.call("EXPIRE", queue_key(wa_id), QUEUE_TTL)
    end
    drain(wa_id)
  end

  # Answers every queued message, unless another job already holds this number's lock
  def self.drain(wa_id)
    loop do
      token = SecureRandom.hex(8)
      # Another job is answering this number: it will pick our message up
      return unless redis { |r| r.call("SET", lock_key(wa_id), token, "NX", "EX", LOCK_TTL) } == "OK"

      begin
        while (raw = redis { |r| r.call("LPOP", queue_key(wa_id)) })
          # Keep the lock while a long queue is answered
          redis { |r| r.call("SET", lock_key(wa_id), token, "XX", "EX", LOCK_TTL) }
          message = JSON.parse(raw)
          WhatsappChatDispatcher.call(wa_id:, message_text: message["text"], conversation_id: message["conversation_id"])
        end
      ensure
        release(wa_id, token)
      end

      # A message pushed after the last pop and before the release would otherwise wait for the next one
      return if redis { |r| r.call("LLEN", queue_key(wa_id)) }.to_i.zero?
    end
  end

  # Only the holder deletes the lock (a lock that expired and was taken by another job is left alone)
  def self.release(wa_id, token)
    redis { |r| r.call("DEL", lock_key(wa_id)) if r.call("GET", lock_key(wa_id)) == token }
  end

  # Parallel Cucumber workers share one Redis and may use the same numbers, so each worker has its own keys
  def self.key_prefix
    "whatsapp_inbox:#{ENV.fetch('TEST_ENV_NUMBER', '')}"
  end

  def self.queue_key(wa_id) = "#{key_prefix}:queue:#{wa_id}"
  def self.lock_key(wa_id) = "#{key_prefix}:lock:#{wa_id}"

  def self.redis(&)
    Sidekiq.redis(&)
  end
  private_class_method :release, :key_prefix, :queue_key, :lock_key, :redis
end
