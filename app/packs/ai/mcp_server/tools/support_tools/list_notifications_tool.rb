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

    json(rows_for(server_context[:user], [record]))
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
    {
      notice: notification.subject.presence || notification.event&.type.to_s.demodulize.titleize,
      recipient: recipient.respond_to?(:full_name) ? recipient.full_name : recipient.to_s,
      recipient_email: recipient.try(:email),
      sent_at: notification.created_at,
      email_sent: notification.email_sent,
      email_skipped_because: notification.skip_reason,
      email_bounced: notification.bounced_at.present?,
      bounce_type: notification.bounce_type,
      read: notification.read_at.present?
    }
  end
end
