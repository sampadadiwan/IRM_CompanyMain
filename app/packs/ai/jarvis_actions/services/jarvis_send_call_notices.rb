# frozen_string_literal: true

# Emails the approved notices of a call to its investors, as its Send Notification button does. Investors already emailed are never emailed
# again (CapitalCallJob#notify), so finishing a stopped plan reaches only the rest (E12).
class JarvisSendCallNotices < JarvisCallAction
  KEY = "send_call_notices"
  LABEL = "Email the call notices"
  ABOUT = "emails a call's notices to the investors not emailed yet. The call must be approved, or approved by the step before."
  FIELDS = [CALL].freeze
  def self.risk = "emails investors"
  def self.emails_investors? = true
  def self.resumes? = true

  def problem
    return call_problem if call_problem
    return READ_FIRST if promised_call? || notices_made_in_plan?
    return changed_in_plan if changed_in_plan
    return "#{call.name} is not approved. Its notices can be emailed once it is." unless call.approved || earlier_step?("capital_call_id", "approve_capital_call")
    return "Investors are not emailed notices for #{call.name}." if notices_not_applicable?(call)

    notices_problem || (blocked_email if recipients.any?)
  end

  def preview
    { "icon" => "mail", "tone" => "amber", "title" => "Email #{call.name}'s notices to #{count_of(recipients.size, 'investor')}",
      "desc" => "#{names(investor_names(recipients))}. An email can't be taken back.",
      "notes" => [("Nobody at #{names(investor_names(unreachable))} gets capital call emails, so nothing reaches them." if unreachable.any?),
                  ("#{count_of(without_notice, 'folio')} #{without_notice == 1 ? 'has' : 'have'} no notice: the email goes without one." if without_notice.positive?)].compact,
      "expect" => { "folios" => pending.count }, "sources" => [call_source] }
  end

  def apply
    call.send_notification(user.id)
    call
  end

  def waiting_for(_record, shown = {})
    left = pending.count
    expected = shown.dig("expect", "folios").to_i
    "#{[expected - left, 0].max} of #{expected} notices emailed." if left.positive?
  end

  # Who is emailed about what, and with which notices
  def figures = { **details, "documents" => generated_notices(call).pluck(:id).sort, "pending" => pending.pluck(:id, :call_amount_cents).map { |id, cents| "#{id}:#{cents.round}" }.sort, "investors" => recipients.sort }

  private

  def pending = notifiable_remittances(call).where(notification_sent: [false, nil])

  def notices_problem
    return "#{count_of(unread_notices, 'notice')} of #{call.name} #{unread_notices == 1 ? 'is' : 'are'} not approved yet. Read and approve #{unread_notices == 1 ? 'it' : 'them'} on screen first." if unread_notices.positive?
    return "The investors of #{call.name} have all been emailed already." if pending.none?

    "Nobody at the investors of #{call.name} gets capital call emails. Turn them on for a contact first." if recipients.empty?
  end

  def investor_ids = @investor_ids ||= pending.unscope(:order).distinct.pluck(:investor_id)

  def recipients = @recipients ||= Investor.capital_call_subscriber_ids(Investor.where(id: investor_ids), call.fund)

  def unreachable = investor_ids - recipients

  def investor_names(ids) = Investor.where(id: ids).order(:investor_name).pluck(:investor_name)

  def without_notice = @without_notice ||= pending.where.not(id: generated_notices(call).select(:owner_id)).count

  # An attachment too big to email stops the whole run (CapitalCallJob#notify): better said on the card
  def blocked_email
    records = pending.includes(:capital_commitment, :capital_call, :fund, :investor)
    message = NotificationAttachmentPreflight.batch_error_message(records, call.custom_notification(:notify_capital_remittance), context: "The notices can't be emailed") do |remittance|
      NotificationAttachmentPreflight.auto_attached_documents(remittance)
    end
    message&.headline
  end
end
