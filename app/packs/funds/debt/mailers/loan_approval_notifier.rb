# ② Tells the firm's staff what happened to a loan's terms, after the change is saved (LoanTermsAction).
#   submitted — email and in-app, to everyone with the Approver role who can see the fund, the preparer included (H16)
#   approved, rejected — in-app only, to whoever prepared the terms, unless they decided it themselves
# Never investors or advisors. Design › Notifications.
# Worked examples H6, H16, X3 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
class LoanApprovalNotifier < BaseNotifier
  required_param :entity_id
  required_param :kind

  class << self
    # @param kind [String] "submitted", "approved" or "rejected"
    # @param by [User] who did it
    def announce(version, kind, by:)
      loans = Loan.where(investment_instrument_id: version.investment_instrument_id).includes(:fund).order(:id).to_a
      # Each person once, about a loan they can see: two funds can share one loan's terms
      recipients(version, loans, kind, by).each do |user, loan|
        event = with(record: loan, entity_id: loan.entity_id, kind:, version_id: version.id, message: message_for(version, loan, kind, by)).deliver(user)
        # No email writes the subject the in-app list shows, so it is set here
        event.notifications.update_all(subject: event.params[:message].truncate(254)) unless kind == "submitted"
      end
    rescue StandardError => e
      # The terms are already saved: a notice that fails must not look like a failed approval
      ErrorReport.notify(e, source: "LoanApprovalNotifier", loan_terms_version_id: version.id, entity_id: version.entity_id)
    end

    private

    def recipients(version, loans, kind, by)
      loans.each_with_object({}) do |loan, people|
        users = if kind == "submitted"
                  EvergreenRecipients.new(loan.fund).approvers
                else
                  version.preparers.select(&:active?).reject { |user| user.id == by.id }
                end
        # The firm's own staff who can open the loan
        users.each { |user| people[user] ||= loan if LoanPolicy.new(user, loan).show? }
      end
    end

    def message_for(version, loan, kind, by)
      terms = "Terms of #{loan.borrower_name}: #{loan.name}"
      case kind
      when "submitted" then "#{terms} are waiting for approval"
      when "approved" then "#{terms} were approved by #{by.full_name}"
      else "#{terms} were sent back by #{by.full_name}: #{version.rejection_reason}"
      end
    end
  end

  def mailer_name(_notification = nil)
    LoanApprovalMailer
  end

  def email_method(_notification = nil)
    :approval_needed
  end

  def email_data(notification)
    { notification_id: notification.id, user_id: notification.recipient_id, entity_id: params[:entity_id], record_id: record.id, version_id: params[:version_id] }
  end

  notification_methods do
    def message
      params[:message]
    end

    def url
      loan_path(record)
    end

    # BaseNotifier's test for "is there an email to send": a decision is told in the app only
    def custom_notification_body_present?
      params[:kind] == "submitted"
    end
  end
end
