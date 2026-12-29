# ⑨ Monday's review of one fund: an email and an in-app notice to the people who get the loans summary. Never a borrower,
# an investor or an advisor. The record is the fund, which carries the firm for the email gate.
# Worked examples H-GE, E-GF — openspec/changes/debt-fund-management/phase9-agents.md#10-notifications
class LoanReviewNotifier < BaseNotifier
  required_param :entity_id
  required_param :report_id

  # @param readers [Array<User>] LoanSummaryReaders's
  def self.announce(fund, report, readers)
    readers.each do |user|
      with(record: fund, entity_id: fund.entity_id, report_id: report.id).deliver(user)
    rescue StandardError => e
      # The others still get theirs
      ErrorReport.notify(e, source: "LoanReviewNotifier", entity_id: fund.entity_id, user_id: user.id)
    end
  end

  def mailer_name(_notification = nil)
    LoanReviewMailer
  end

  def email_method(_notification = nil)
    :weekly
  end

  def email_data(notification)
    { notification_id: notification.id, user_id: notification.recipient_id, entity_id: params[:entity_id], record_id: record.id, report_id: params[:report_id] }
  end

  notification_methods do
    def message
      "Loan review of #{record.name} is ready"
    end

    def url
      loan_agent_report_path(params[:report_id])
    end
  end
end
