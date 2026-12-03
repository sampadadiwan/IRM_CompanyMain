# Tells the user who submitted a CKYC registration or update how it ended, or that the registry needs
# a decision on possible duplicates (design ⑨; H21, H28): a bell notification and an email.
class CkycSubmissionNotifier < BaseNotifier
  def mailer_name(_notification = nil)
    CkycSubmissionMailer
  end

  def email_method(_notification = nil)
    :status_changed
  end

  def email_data(notification)
    { notification_id: notification.id, user_id: notification.recipient_id, ckyc_submission_id: record.id,
      entity_id: params[:entity_id] }
  end

  def staff_notice?
    true
  end

  notification_methods do
    def message
      name = record.investor_kyc.full_name
      verb = record.update? ? "update" : "registration"
      case record.status
      when "registered" then "CKYC registration complete for #{name}: #{record.result_ckyc_number}"
      when "updated" then "CKYC record updated for #{name}"
      when "rejected" then "CKYC #{verb} rejected for #{name}"
      when "failed" then "CKYC #{verb} failed for #{name}"
      when "awaiting_decision" then "CKYC needs a decision on possible duplicates for #{name}"
      else "CKYC #{verb} for #{name}: #{record.label}"
      end
    end

    def url
      investor_kyc_path(id: record.investor_kyc_id, sub_domain: record.entity.sub_domain)
    end
  end
end
