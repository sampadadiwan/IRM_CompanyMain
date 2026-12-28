# frozen_string_literal: true

# MCP tool: the notifications sent about one record (add-support-assistant, new tool 3) — who was
# notified, when, whether the email went, bounced or was skipped, and whether it was read.
# The record is found through McpRecordLookup (allow-listed type, Pundit scope and show?).
class ListNotificationsTool < ApplicationMcpTool
  ontology "list_notifications"

  MAX_ROWS = 100

  def self.call(server_context:, record_type:, record_id:)
    # X41, X42 — the record must be one the user may open
    record, message = McpRecordLookup.find(server_context[:user], record_type, record_id)
    return error(message) unless record

    json(with_limits(server_context[:user], record, rows_for(server_context[:user], [record])))
  end

  # What the list cannot tell, for the firm's own people: older notices have been deleted, and in sandbox no email reached the person named.
  # How the firm keeps its notices is not an investor's business, who gets the bare list.
  def self.with_limits(user, record, rows)
    firm = record.try(:entity)
    return rows if firm.nil? || user.curr_role_investor?

    { notices_kept_since: NoticeKeeping.kept_since(firm), none_on_record: (NoticeKeeping.none_on_record(firm) if rows.empty?), sandbox: NoticeKeeping.sandbox_note(firm),
      limited: (true if rows.size == MAX_ROWS), rows: }.compact
  end

  # The notifications sent about these records (all of one class), newest first. Shared with
  # explain_notice_status; the caller has already checked the user may open the records.
  #
  # @param user [User]
  # @param records [Array<ApplicationRecord>]
  # @return [Array<Hash>]
  def self.rows_for(user, records)
    return [] if records.empty?

    # X62 — the notifications themselves go through the notifications screen's scope too: opening the
    # record is not enough, as an LP can open a GP's fund but must not see the notices other LPs got
    Pundit.policy_scope(user, Noticed::Notification)
          .joins(:event)
          .where(noticed_events: { record_type: records.first.class.polymorphic_name, record_id: records.map(&:id) })
          .preload(:event, :recipient).order(created_at: :desc).limit(MAX_ROWS)
          .map { |notification| row(notification) }
  end

  # Named fields only: never the email body or params (X40)
  def self.row(notification)
    recipient = notification.recipient
    queue_minutes = notification.email_queue_minutes
    {
      notice: notification.subject.presence || notification.event&.type.to_s.demodulize.titleize,
      recipient: recipient.respond_to?(:full_name) ? recipient.full_name : recipient.to_s,
      recipient_email: recipient.try(:email),
      sent_at: notification.created_at,
      email_sent: notification.email_sent,
      # Only while it waits, so a notice sent a moment ago is not reported as "the email did not go"
      **(queue_minutes ? { email_queued_up_to_minutes: queue_minutes } : {}),
      email_skipped_because: notification.skip_reason,
      email_bounced: notification.bounced_at.present?,
      bounce_type: notification.bounce_type,
      read: notification.read_at.present?
    }
  end
end
