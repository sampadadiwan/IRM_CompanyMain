# frozen_string_literal: true

# ⑦ Internal alerts about payout files: "a format change needs a second approver" (H8) and "a payout file was
# downloaded" (H24). Always to the firm's own staff, never to investors (design "Notifications").
# record: a PayoutFileFormat or a PayoutBatch.
class PayoutFileNotifier < BaseNotifier
  required_param :email_method

  def mailer_name(_notification = nil)
    PayoutFileMailer
  end

  # The recipients are firm staff chosen by PayoutNotifyJob — let the email gate treat them as staff
  def staff_notice?
    true
  end

  def email_data(notification)
    {
      notification_id: notification.id,
      user_id: notification.recipient_id,
      entity_id: params[:entity_id],
      # record is a PayoutFileFormat or a PayoutBatch
      payout_file_format_id: (record.id if record.is_a?(PayoutFileFormat)),
      payout_batch_id: (record.id unless record.is_a?(PayoutFileFormat))
    }
  end

  notification_methods do
    def message
      params[:msg]
    end

    # Internal and not customisable (design "Notifications"): no CustomNotification lookup
    def custom_notification
      nil
    end

    def url
      if record.is_a?(PayoutFileFormat)
        edit_fund_payout_file_format_path(record.fund_id, sub_domain: record.entity.sub_domain)
      else
        # The batch lives on its distribution's Payout Files tab
        capital_distribution_path(record.capital_distribution_id, tab: "payout-files-tab", sub_domain: record.entity.sub_domain)
      end
    end
  end
end
