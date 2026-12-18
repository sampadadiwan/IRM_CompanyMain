class InvestorKycNotifier < BaseNotifier
  def mailer_name(_notification = nil)
    InvestorKycMailer
  end

  def email_data(notification)
    {
      notification_id: notification.id,
      custom_notification_id: params[:custom_notification_id],
      user_id: notification.recipient_id,
      investor_kyc_id: record.id,
      investor_id: record.investor_id,
      entity_id: params[:entity_id],
      message: notification.message,
      msg: params[:msg],
      investor_advisor_id: investor_advisor_id(record.investor.investor_entity_id, notification.recipient_id),
      # M14 ④ — the bank change the two bank-change emails describe
      bank_detail_change_id: params[:bank_detail_change_id],
      # add-jarvis-outbox: the approved Outbox draft whose note the email shows (nil for every other send)
      agent_outbox_message_id: params[:agent_outbox_message_id]
    }
  end

  notification_methods do
    def message
      @investor_kyc ||= record
      @custom_notification ||= custom_notification
      @message = @custom_notification&.subject || params[:msg]
      @message
    end

    def custom_notification
      @investor_kyc ||= record
      @custom_notification ||= @investor_kyc.entity.custom_notification(params[:email_method], custom_notification_id: params[:custom_notification_id])
      @custom_notification
    end

    def url
      # Compared as strings: email_method arrives as a Symbol from a direct call but as a String
      # once it has crossed a job boundary (ActiveJob serialization), and only the editable form
      # is a valid destination for the two KYC-request emails.
      if %w[notify_kyc_required kyc_required_reminder].include?(params[:email_method].to_s)
        edit_investor_kyc_path(id: record.id, sub_domain: record.entity.sub_domain)
      else
        investor_kyc_path(id: record.id, sub_domain: record.entity.sub_domain)
      end
    end
  end
end
