# ⑦ Tells the firm's staff about period closes, after the change is saved.
#   submitted, reopen_requested                    — email and in-app, to everyone with the Approver role who can see the fund's loans
#   approved, rejected, reopened, reopen_rejected  — in-app only, to whoever asked, unless they decided it themselves
# Never investors or borrowers. Worked examples H63, H65, E55 —
# openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
class LoanCloseNotifier < BaseNotifier
  required_param :entity_id
  required_param :kind

  EMAILED = %w[submitted reopen_requested].freeze

  class << self
    # @param to [User, nil] who asked, when the close no longer says
    def announce(close, what, by:, to: nil)
      users = if what.in?(EMAILED) then EvergreenRecipients.new(close.fund).approvers
              else [to || asked_by(close, what)].compact.select(&:active?).reject { |user| user.id == by.id }
              end
      message = message_for(close, what, by)
      users.uniq.select { |user| LoanPeriodClosePolicy.new(user, close).show? }.each do |user|
        event = with(record: close, entity_id: close.entity_id, kind: what, message:).deliver(user)
        # No email writes the subject the in-app list shows, so it is set here
        event.notifications.update_all(subject: message.truncate(254)) unless what.in?(EMAILED)
      end
    rescue StandardError => e
      # The close is already saved: a notice that fails must not look like a failed approval
      ErrorReport.notify(e, source: "LoanCloseNotifier", loan_period_close_id: close.id, entity_id: close.entity_id)
    end

    private

    def asked_by(close, what) = what == "reopened" ? close.reopen_requested_by : close.submitted_by

    def message_for(close, what, by)
      name = "#{close.fund.name}: #{close.label}"
      case what
      when "submitted" then "Closing #{name} is waiting for approval"
      when "reopen_requested" then "Reopening #{name} is waiting for approval"
      when "approved" then "#{name} was closed by #{by.full_name}"
      when "reopened" then "#{name} was reopened by #{by.full_name}"
      else "#{what == 'rejected' ? 'Closing' : 'Reopening'} #{name} was sent back by #{by.full_name}: #{close.rejection_reason}"
      end
    end
  end

  def mailer_name(_notification = nil) = LoanCloseMailer

  def email_method(_notification = nil) = :approval_needed

  def email_data(notification)
    { notification_id: notification.id, user_id: notification.recipient_id, entity_id: params[:entity_id], record_id: record.id }
  end

  notification_methods do
    def message
      params[:message]
    end

    def url
      fund_loan_period_closes_path(record.fund_id, close_id: record.id)
    end

    # BaseNotifier's test for "is there an email to send": an outcome is told in the app only
    def custom_notification_body_present?
      params[:kind].in?(LoanCloseNotifier::EMAILED)
    end
  end
end
