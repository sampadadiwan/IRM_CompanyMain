# frozen_string_literal: true

# MCP tool: was one investor's notice sent, and if not, why not. Answers "why didn't Investor B get the
# call notice?" in one lookup, from the same rules the screens use:
#
#   call_notice          CapitalRemittance#notification_blocked_reasons (the tooltip on the greyed-out button)
#   payment_confirmation CapitalRemittance#payment_notification_blocked_reasons, and the remittance is verified
#   distribution_notice  the conditions in CapitalDistributionPayment#send_notification
#
# It only reads: nothing is sent and no flag is set.
class ExplainNoticeStatusTool < ApplicationMcpTool
  ontology "explain_notice_status"

  # record_type → the notices that record has; the first is the one meant when none is named
  NOTICES = {
    "CapitalRemittance" => %w[call_notice payment_confirmation],
    "CapitalDistributionPayment" => %w[distribution_notice]
  }.freeze
  # What a person must do when every condition is met and it still has not gone out
  NOT_SENT_YET = "nothing is blocking it; it has not been sent yet"

  # How a fund manager set up a notice is the fund team's business: never offered to an investor
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, record_type:, record_id:, notice: nil)
    notices = NOTICES[record_type.to_s]
    return error("record_type must be one of: #{NOTICES.keys.join(', ')}") unless notices

    notice = notice.presence || notices.first
    return error("notice must be one of: #{notices.join(', ')}") unless notices.include?(notice)

    user = server_context[:user]
    # The record must be one the user may open; missing and not visible read the same
    record, message = McpRecordLookup.find(user, record_type, record_id)
    return error(message) unless record

    json(status(user, record, notice))
  end

  # The whole answer for one record and one notice
  def self.status(user, record, notice)
    sent = sent?(record, notice)
    blocked = blocked_reasons(record, notice)
    emails = emails_for(user, record, notice)
    # Notices are deleted after the firm's keeping time: with none on record for an old one, nothing can be said either way
    too_old = emails.empty? && NoticeKeeping.too_old?(record.entity, notice_day(record, notice))
    {
      notice: notice.humanize, investor: record.investor_name, folio_id: record.folio_id, marked_sent: sent,
      # Only for a notice that has not gone out: today's settings do not explain one already sent
      not_sent_because: (blocked.presence || [NOT_SENT_YET] unless sent),
      would_be_blocked_now: (blocked if sent && blocked.any?),
      # Marked by hand, or sent when no contact was subscribed: the flag is on but nobody was notified
      marked_sent_but_nobody_notified: sent && too_old ? NoticeKeeping::TOO_OLD : sent && emails.empty?,
      why_too_old_to_tell: (NoticeKeeping.none_on_record(record.entity) if sent && too_old), sandbox: NoticeKeeping.sandbox_note(record.entity),
      recipients: emails, view_link: view_link(record)
    }.compact
  end

  def self.sent?(record, notice)
    return record.notification_sent? unless notice == "payment_confirmation"

    # Payment confirmations are marked per payment, not on the remittance. One still waiting means the notice
    # has not gone out, even when an earlier payment's has.
    payments = record.capital_remittance_payments.to_a
    waiting = payments.any? { |payment| payment.amount_cents.to_i.positive? && !payment.payment_notification_sent }
    !waiting && payments.any?(&:payment_notification_sent)
  end

  # When this notice would have gone out
  def self.notice_day(record, notice)
    case notice
    when "call_notice" then record.capital_call.call_date || record.capital_call.due_date
    when "payment_confirmation" then record.capital_remittance_payments.filter_map(&:payment_date).max
    else record.payment_date || record.capital_distribution.distribution_date
    end || record.created_at
  end

  # @return [Array<String>] sentences a fund manager can act on
  def self.blocked_reasons(record, notice)
    case notice
    when "call_notice" then record.notification_blocked_reasons
    when "payment_confirmation"
      # The model leaves "verified" out because its own callers are the Verify button
      (record.verified? ? [] : ["the remittance is not verified; the confirmation goes out when it is"]) +
        record.payment_notification_blocked_reasons
    else distribution_blocked_reasons(record)
    end
  end

  # The conditions of CapitalDistributionPayment#send_notification, as sentences. Change both together.
  def self.distribution_blocked_reasons(payment)
    distribution = payment.capital_distribution
    reasons = []
    reasons << "the investor's payment is not marked completed" unless payment.completed?
    reasons << "the distribution is not approved" unless distribution.approved?
    reasons << "the distribution is set up to not send notifications when payments complete" unless distribution.send_notification_on_complete?
    reasons << "the distribution is set to manual notice generation" if distribution.manual_generation?
    reasons << "the commitment has 'Skip Doc Gen' set to Yes" if payment.capital_commitment.skip_doc_gen?
    reasons << "no investor contacts are subscribed to Distribution notifications" if
      Investor.subscriber_ids([payment.investor], payment.fund, tag: "Distribution").empty?
    reasons
  end

  # Who was notified and what became of the email: the rows of list_notifications, under its scope. A payment
  # confirmation is recorded against the payment, not the remittance.
  def self.emails_for(user, record, notice)
    records = notice == "payment_confirmation" ? record.capital_remittance_payments.to_a : [record]
    ListNotificationsTool.rows_for(user, records)
  end

  def self.view_link(record)
    "/#{record.model_name.route_key}/#{record.id}"
  end
end
