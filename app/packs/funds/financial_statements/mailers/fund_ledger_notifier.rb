# ④ ① One Noticed event per fund-ledger notice (journal waiting / approved / rejected, ledger switched on / off).
# `record` is the RECIPIENT user (as MakerCheckerNotifier), so the bell row belongs to them. Recipients come only
# from FundLedgerNotices. Internal notices: no CustomNotification (design "Notifications": Customisable = No).
class FundLedgerNotifier < BaseNotifier
  required_param :entity_id
  required_param :kind

  def mailer_name(_notification = nil)
    FundLedgerMailer
  end

  def email_method(_notification = nil)
    :notice
  end

  def email_data(notification)
    { notification_id: notification.id, user_id: notification.recipient_id, entity_id: params[:entity_id],
      kind: params[:kind], message: params[:message], fund_id: params[:fund_id], journal_id: params[:journal_id],
      actor_id: params[:actor_id], import_upload_id: params[:import_upload_id] }
  end

  notification_methods do
    def message
      params[:message]
    end

    def custom_notification
      nil
    end

    # The bell opens the journal, the imported journals (H26), or the fund's Ledger tab for a switch notice
    def url
      if params[:journal_id].present?
        fund_ledger_journal_path(params[:journal_id])
      elsif params[:import_upload_id].present?
        # H26: the journals of one Excel import
        fund_ledger_journals_path(fund_id: params[:fund_id], import_upload_id: params[:import_upload_id])
      else
        fund_ledger_setting_path(fund_id: params[:fund_id])
      end
    end
  end
end
