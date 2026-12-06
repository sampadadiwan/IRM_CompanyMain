# frozen_string_literal: true

# Support Assistant housekeeping, in two schedules (config/initializers/sidekiq.rb):
#   1. "purge", daily — read-log rows older than 90 days are deleted, in id batches (E28: a row 90 days
#      old stays, one 91 days old goes — by date, not to the second);
#   2. "stale_turns", every 10 minutes — turns left queued or running past the job's limit (a Sidekiq
#      restart mid-turn) are closed, so the conversation's question box works again.
# With no argument it does both (the tests' "housekeeping runs").
#
# @see openspec/changes/add-support-assistant/design.md (card ⑧ Read log and alerts)
class SupportAssistantReadRetentionJob < ApplicationJob
  queue_as :low

  # A turn still running this long after it started was interrupted (the job's own limit is 300 s).
  STALE_TURN = SupportAssistantTurnJob::TIMEOUT + 5.minutes
  # A turn still waiting this long in the queue is given up on (its job then finds it closed and stops)
  STALE_QUEUED = 30.minutes
  INTERRUPTED = "The answer was interrupted. Please ask again."
  SWEEP_WINDOW = 2.days

  # @param task [String, nil] "purge", "stale_turns", or nil for both
  def perform(task = nil)
    purge_old_reads if task.nil? || task == "purge"
    close_stale_turns if task.nil? || task == "stale_turns"
  end

  private

  # E28 — by date: everything before the start of the day 90 days ago
  def purge_old_reads
    cutoff = SupportAssistantRead::RETENTION.ago.beginning_of_day
    SupportAssistantRead.where(created_at: ...cutoff).in_batches(of: 1_000).delete_all
  end

  # Customer Support placeholders still running well past the limit since they STARTED, or still
  # waiting in the queue for half an hour. A turn waiting behind a busy queue is not cut off early.
  def close_stale_turns
    AgentChatMessage.joins(agent_chat_session: :support_agent)
                    .where(support_agents: { agent_type: "CustomerSupportAgent" }, role: "assistant")
                    .where(created_at: SWEEP_WINDOW.ago...STALE_TURN.ago)
                    .find_each do |message|
      next unless stale?(message)

      # Under the row lock, so a job claiming the turn right now is not overwritten
      closed = message.with_lock do
        next false unless stale?(message)

        message.update!(content: INTERRUPTED, metadata: message.metadata.to_h.merge("turn_status" => "failed"))
        true
      end
      # The open window stops showing "Investigating…" and its box works again
      SupportAssistantTurnJob.broadcast_window(message.agent_chat_session) if closed
    end
  end

  # @return [Boolean] queued past STALE_QUEUED, or running past STALE_TURN since it started
  def stale?(message)
    meta = message.metadata.to_h
    case meta["turn_status"]
    when "queued" then message.created_at < STALE_QUEUED.ago
    when "running"
      started = Time.zone.parse(meta["started_at"].to_s) || message.created_at
      started < STALE_TURN.ago
    else false
    end
  end
end
