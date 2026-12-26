# ⑤ Tells the firm's staff about credit decisions and breached covenants, after the change is saved.
#   requested          — email and in-app, to everyone with the Approver role who can see the loan, whoever asked included
#   approved, rejected — in-app only, to whoever asked, unless they decided it themselves
#   undone, out of date — in-app only, to whoever asked for a restructure
#   covenant breached  — email and in-app, to the fund's FundOps users
# Suggestions, Watch, and anything dismissed or taken back tell nobody: the morning summary lists what is open. Never
# investors or advisors. Design › Notifications.
# Worked examples H48, H49, H55–H57 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCreditNotifier < BaseNotifier
  required_param :entity_id
  required_param :kind

  EMAILED = %w[requested covenant_breached].freeze

  class << self
    # @param what [String] "requested", "approved", "rejected", "undone" or "out_of_date"
    # @param by [User] who did it
    def announce(decision, what, by:)
      loan = decision.loan
      users = if what == "requested" then EvergreenRecipients.new(loan.fund).approvers
              else [decision.requested_by].compact.select(&:active?).reject { |user| user.id == by&.id }
              end
      tell(loan, users, what, message_for(decision, loan, what, by), decision_id: decision.id)
    rescue StandardError => e
      # The decision is already saved: a notice that fails must not look like a failed approval
      ErrorReport.notify(e, source: "LoanCreditNotifier", loan_credit_decision_id: decision.id, entity_id: decision.entity_id)
    end

    # by — who recorded the result; told as well, since the breach is the fund's business and not theirs alone
    def covenant_breached(test, by: nil)
      loan = test.loan_covenant.loan
      recorded = " (recorded by #{by.full_name})" if by
      tell(loan, EvergreenRecipients.new(loan.fund).tagged(EvergreenRecipients::OPS), "covenant_breached",
           "#{loan.borrower_name}: the covenant #{test.loan_covenant.name} is breached#{recorded}", test_id: test.id)
    rescue StandardError => e
      ErrorReport.notify(e, source: "LoanCreditNotifier", loan_covenant_test_id: test.id, entity_id: test.entity_id)
    end

    private

    # The firm's own staff who can open the loan, each once
    def tell(loan, users, kind, message, **ids)
      users.uniq.select { |user| LoanPolicy.new(user, loan).show? }.each do |user|
        event = with(record: loan, entity_id: loan.entity_id, kind:, message:, **ids).deliver(user)
        # No email writes the subject the in-app list shows, so it is set here
        event.notifications.update_all(subject: message.truncate(254)) unless kind.in?(EMAILED)
      end
    end

    def message_for(decision, loan, what, by)
      subject = "#{decision.label} for #{loan.borrower_name}: #{loan.name}"
      subject = "#{subject} (#{decision.restructure_words})" if decision.restructure?
      case what
      when "requested" then "#{subject} is waiting for approval"
      when "approved" then "#{subject} was approved by #{by.full_name}"
      when "undone" then "#{subject} was undone by #{by.full_name}: #{decision.decision_note}"
      when "out_of_date" then "#{subject} is out of date: the loan has changed since it was sent. Check the figures and send it again"
      else "#{subject} was rejected by #{by.full_name}: #{decision.decision_note}"
      end
    end
  end

  def mailer_name(_notification = nil)
    LoanCreditMailer
  end

  def email_method(_notification = nil)
    params[:kind] == "covenant_breached" ? :covenant_breached : :approval_needed
  end

  def email_data(notification)
    { notification_id: notification.id, user_id: notification.recipient_id, entity_id: params[:entity_id], record_id: record.id, decision_id: params[:decision_id], test_id: params[:test_id] }.compact
  end

  notification_methods do
    def message
      params[:message]
    end

    def url
      loan_path(record, tab: "credit-tab")
    end

    # BaseNotifier's test for "is there an email to send": the outcome of a decision is told in the app only
    def custom_notification_body_present?
      params[:kind].in?(LoanCreditNotifier::EMAILED)
    end
  end
end
