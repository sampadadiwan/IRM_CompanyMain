# "You are in <SPV>: complete your KYC, then sign." To the investor's contacts, in the bell and by email under their usual
# settings. Sent only by SpvMemberNoticeJob, which makes sure it goes once.
class SpvMemberNotifier < BaseNotifier
  def self.subject(commitment)
    "Your commitment in #{commitment.fund.name}: what to do next".truncate(200)
  end

  # The notifications list shows the subject, which is otherwise blank for someone whose email is off
  def recipient_attributes_for(recipient)
    super.merge(subject: self.class.subject(record))
  end

  def mailer_name(_notification = nil)
    SpvMemberMailer
  end

  def email_method(_notification = nil)
    :notify_spv_member
  end

  def email_data(notification)
    { notification_id: notification.id, user_id: notification.recipient_id, entity_id: params[:entity_id],
      investor_id: record.investor_id, capital_commitment_id: record.id,
      investor_advisor_id: investor_advisor_id(record.investor.investor_entity_id, notification.recipient_id) }
  end

  notification_methods do
    def message
      next_step = SpvEligibility.applies_to?(record.fund) ? "send your eligibility declaration and tax form, then sign" : "check your KYC, then sign"
      "You have a commitment in #{record.fund.name}: #{next_step}"
    end

    # Not customisable
    def custom_notification
      nil
    end

    # Their KYC, where the next step is; the commitment when there is no KYC yet
    def url
      sub_domain = record.entity.sub_domain
      return capital_commitment_path(id: record.id, sub_domain:) unless record.investor_kyc_id

      investor_kyc_path(id: record.investor_kyc_id, sub_domain:)
    end
  end
end
