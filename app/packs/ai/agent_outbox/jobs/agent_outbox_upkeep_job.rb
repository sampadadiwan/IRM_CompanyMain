# frozen_string_literal: true

# The hourly housekeeping of the Outbox (add-jarvis-outbox design card ⑧, cron at :07 in config/initializers/sidekiq.rb):
#   1. EXPIRE   open drafts past their 72 hours (E276, E277) - nothing is ever approved on stale figures;
#   2. WITHDRAW open drafts that no longer apply - the remittance was paid in full, the KYC was submitted (E278, E279) - using the
#               SAME batched eligibility the proposal and the send job use, so the three always agree;
#   3. EXPIRE   proposals past their 5 minutes (one update_all: proposals are not audited, they are the audit);
#   4. RE-QUEUE `approved` drafts nobody sent for ten minutes (Sidekiq was down); the send job's claim makes that safe (E280).
# Only firms with the outbox switched on are touched. A Redis lock stops two runs overlapping (a slow run plus the next tick).
#
# @see openspec/changes/add-jarvis-outbox/lld.md (Background Jobs), business-rules.md E276-E281
class AgentOutboxUpkeepJob < ApplicationJob
  queue_as :low

  LOCK_KEY = "agent_outbox_upkeep"
  LOCK_SECONDS = 10.minutes.to_i
  BATCH = 200
  STUCK_AFTER = 10.minutes

  def perform
    return unless take_lock

    begin
      expire_drafts
      withdraw_ineligible
      expire_proposals
      requeue_stuck
    ensure
      release_lock
    end
  end

  private

  def take_lock
    Sidekiq.redis { |redis| redis.set(LOCK_KEY, Process.pid.to_s, nx: true, ex: LOCK_SECONDS) }
  rescue StandardError => e
    # No Redis: do the work rather than silently never expiring a draft (the work is idempotent)
    Rails.logger.warn("[agent_outbox_upkeep] lock unavailable: #{e.class}")
    true
  end

  def release_lock
    Sidekiq.redis { |redis| redis.del(LOCK_KEY) }
  rescue StandardError
    nil
  end

  # Entities with the outbox on, looked up once per run
  def enabled?(entity_id)
    @enabled ||= {}
    @enabled.fetch(entity_id) { @enabled[entity_id] = Entity.find_by(id: entity_id)&.permissions&.enable_agent_outbox? == true }
  end

  def expire_drafts
    AgentOutboxMessage.where(status: AgentOutboxMessage::OPEN).where(expires_at: ..Time.current).find_each(batch_size: BATCH) do |message|
      next unless enabled?(message.entity_id)

      message.with_lock { message.transition!("expired", detail: "Not approved within 72 hours") if message.open_status_and_due? }
    end
  end

  # Per batch of 200: one load of the records and one batched eligibility pass per kind
  def withdraw_ineligible
    AgentOutboxMessage.where(status: AgentOutboxMessage::OPEN).where(expires_at: Time.current..).in_batches(of: BATCH) do |batch|
      messages = batch.to_a.select { |m| enabled?(m.entity_id) }
      messages.group_by(&:kind).each do |kind_key, group|
        kind = AgentOutboxKinds.fetch(kind_key)
        records = kind.record_class.where(id: group.map(&:record_id)).to_a
        kind.preload(records)
        verdicts = kind.eligible(records)
        by_record = records.index_by(&:id)
        group.each { |message| withdraw(message, by_record[message.record_id], verdicts[message.record_id]) }
      end
    end
  end

  def withdraw(message, record, verdict)
    return if record && verdict.nil?

    reason = verdict&.first || "gone"
    detail = (verdict&.last || "The record is gone").sub(/\A./, &:upcase)
    message.with_lock { message.transition!("withdrawn", reason:, detail:) if message.status.in?(AgentOutboxMessage::OPEN) }
  end

  def expire_proposals
    AgentOutboxApproval.where(status: "proposed").where(challenge_expires_at: ..Time.current)
                       .update_all(status: "expired", updated_at: Time.current)
  end

  def requeue_stuck
    AgentOutboxMessage.where(status: "approved", approved_at: ..STUCK_AFTER.ago).find_each(batch_size: BATCH) do |message|
      AgentOutboxSendJob.perform_later(message.id) if enabled?(message.entity_id)
    end
  end
end
