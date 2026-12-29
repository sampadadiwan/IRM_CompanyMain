# ⑦ Every notice about US SPV filings. record is the RECIPIENT, as in ComplianceNotifier, so the bell row is theirs and
# the email gate (own firm) lets it through. Recipients come only from SpvFilingNotices.
class SpvFilingNotifier < BaseNotifier
  required_param :message

  def mailer_name(_notification = nil)
    SpvFilingMailer
  end

  def email_method(_notification = nil)
    :notice
  end

  def email_data(notification)
    { notification_id: notification.id, user_id: notification.recipient_id, entity_id: params[:entity_id],
      message: params[:message], lines: params[:lines], path: params[:path] }
  end

  notification_methods do
    def message
      params[:message]
    end

    # Internal notice with no customisable text
    def custom_notification
      nil
    end

    def url
      params[:path]
    end
  end
end
