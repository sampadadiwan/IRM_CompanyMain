# ④ The morning summary of loans that need attention: one email and one in-app notice per person per firm and day.
# Recipients come only from LoanDailyJob. The record is the day's LoanDailyRun, which carries the firm for the email gate.
# Worked examples H24, E29, E30 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
class LoanSummaryNotifier < BaseNotifier
  required_param :entity_id
  required_param :count
  required_param :fund_ids

  def mailer_name(_notification = nil)
    LoanSummaryMailer
  end

  def email_method(_notification = nil)
    :morning
  end

  def email_data(notification)
    { notification_id: notification.id, user_id: notification.recipient_id, entity_id: params[:entity_id], record_id: record.id, fund_ids: params[:fund_ids] }
  end

  notification_methods do
    def message
      "Loans: #{params[:count]} #{'item'.pluralize(params[:count])} #{params[:count] == 1 ? 'needs' : 'need'} attention"
    end

    # The fund's Loans, or the list of funds when several have something
    def url
      params[:fund_ids].one? ? fund_loan_overview_path(params[:fund_ids].first) : funds_path
    end
  end
end
