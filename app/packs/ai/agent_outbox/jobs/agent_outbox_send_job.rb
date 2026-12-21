# frozen_string_literal: true

# Sends ONE approved draft (add-jarvis-outbox D34, design card ⑦). AT MOST ONCE: the draft is claimed (`approved` -> `sending`,
# committed) BEFORE anything is queued, so a retry or a second worker can never email an investor twice. If a worker dies after the
# claim, the draft is left `sending`; the next run finds it there and marks it `failed / uncertain` ("may have been sent") instead
# of sending again - a person checks the remittance's notifications and drafts again if needed (E272).
#
#   closed (sent, failed, ...)  -> nothing (E271)
#   sending                      -> failed "uncertain", bell to the approver, nothing sent (E272)
#   approved                     -> re-check: still eligible, same fingerprint, approver still allowed -> claim -> Kind#send! -> sent
#
# Errors before the claim retry (Sidekiq's default); errors after it never re-raise, so there is no retry to double-send (X223).
#
# @see openspec/changes/add-jarvis-outbox/lld.md (Background Jobs), business-rules.md H216 E270-E274 X223 X224
class AgentOutboxSendJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  def perform(message_id)
    Chewy.strategy(:sidekiq) do
      message = AgentOutboxMessage.find(message_id)
      return unless message.status.in?(%w[approved sending])
      return uncertain(message) if message.status == "sending"

      approver = approver_of(message)
      return unless recheck(message, approver)
      return unless claim(message)

      deliver(message)
    end
  end

  private

  def approver_of(message)
    message.approval&.user
  end

  # E270, X224 — facts may have moved since the confirm (minutes or, after a Sidekiq outage, hours)
  def recheck(message, approver)
    kind = message.kind_definition
    record = message.record
    verdict = record && kind.eligible([record].tap { |r| kind.preload(r) })[record.id]
    if record.nil? || verdict
      message.with_lock { message.transition!("withdrawn", reason: verdict&.first || "gone", detail: (verdict&.last || "The record is gone").sub(/\A./, &:upcase)) if message.status == "approved" }
      return false
    end
    if approver.nil? || !AiSelfGpUser.allowed?(approver) || !kind.permitted?(approver, record)
      fail_row(message, "approver_not_allowed", "The approver is no longer allowed to send this.", approver:)
      return false
    end
    current = AgentOutboxFingerprint.for(message)
    return true if current == message.content_hash

    message.with_lock do
      next unless message.status == "approved"

      message.update!(status: "pending", open_slot: 1, approval_id: nil, approved_at: nil, status_reason: "changed", status_detail: "Changed after you reviewed it",
                      quoted_figures: kind.quoted_figures(record), recipient_user_ids: kind.recipient_ids([record])[record.id] || [], content_hash: current)
    end
    false
  end

  # The claim: only one worker can move approved -> sending; whoever loses the race does nothing
  def claim(message)
    claimed = false
    message.with_lock do
      next unless message.status == "approved"

      message.transition!("sending", by: message.approval&.user)
      claimed = true
    end
    claimed
  end

  def deliver(message)
    message.kind_definition.send!(message)
    message.with_lock { message.transition!("sent", by: message.approval&.user) }
  rescue StandardError => e
    # After the claim: never re-raise (a retry could send twice). The row says what happened; a person and the developers are told.
    ErrorReport.notify(e, job: self, entity_id: message.entity_id, outbox_message_id: message.id)
    fail_row(message, "sender_error", "The email could not be queued.", approver: message.approval&.user, name: message.investor.investor_name)
  end

  def uncertain(message)
    approver = approver_of(message)
    fail_row(message, "uncertain", "May have been sent; check the #{message.kind_definition.noun}'s notifications before drafting again.", approver:, name: message.investor.investor_name,
                                                                                                                                           alert: true)
    ErrorReport.notify(StandardError.new("Outbox draft #{message.id} was left sending"), job: self, entity_id: message.entity_id, outbox_message_id: message.id)
  end

  def fail_row(message, reason, detail, approver: nil, name: nil, alert: true)
    message.with_lock do
      return unless message.status.in?(%w[approved sending])

      message.transition!("failed", reason:, detail:)
    end
    return unless alert && approver

    name ||= message.investor.investor_name
    send_notification("Reminder to #{name} could not be queued.", approver.id, "danger")
  end
end
