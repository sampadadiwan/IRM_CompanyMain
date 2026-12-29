# Tells the firm's staff that an outside advisor brought a prospect to a deal or a secondary sale: in the bell and by email,
# under the same settings as every other notice (BaseNotifier). An opportunity's interest is announced by NewInterestNotifier.
# Fund onboarding sends nothing (decided 2026-12-29).
# record: the DealInvestor, or the buyer's Interest
class AdvisorProspectNotifier < BaseNotifier
  required_param :advisor_id

  # Employees with this tag are told; when nobody has it, every active employee is
  RECIPIENT_TAGS = { "DealInvestor" => "Deal", "Interest" => "Secondary" }.freeze

  # The notifications list shows the subject, which is otherwise blank for someone whose email is off
  def recipient_attributes_for(recipient)
    super.merge(subject: self.class.subject(record))
  end

  class << self
    # What the prospect was brought to: the deal or the sale
    def target(record)
      record.is_a?(DealInvestor) ? record.deal : record.secondary_sale
    end

    def subject(record)
      "New prospect in #{target(record).name}: #{record.investor.investor_name}".truncate(200)
    end

    # @param advisor [User] the outside advisor who sent it
    def announce(record, advisor:)
      recipients(record).each { |user| with(record:, entity_id: record.entity_id, advisor_id: advisor.id).deliver_later(user) }
    end

    private

    def recipients(record)
      TaggedEmployees.for(record.entity, RECIPIENT_TAGS.fetch(record.class.name)) - already_told(record)
    end

    # A sale's "Notify Employees" have just been emailed about this same interest (Interest#notify_interest)
    def already_told(record)
      return [] if record.is_a?(DealInvestor) || record.secondary_sale.no_interest_emails

      record.secondary_sale.notification_users.to_a
    end
  end

  def mailer_name(_notification = nil)
    AdvisorProspectMailer
  end

  def email_method(_notification = nil)
    :notify_advisor_prospect
  end

  def email_data(notification)
    { notification_id: notification.id, user_id: notification.recipient_id, entity_id: params[:entity_id],
      advisor_id: params[:advisor_id], record_type: record.class.name, record_id: record.id }
  end

  notification_methods do
    def message
      "New prospect from an advisor, #{record.investor.investor_name}: #{event.class.target(record).name}"
    end

    # Internal notice with no customisable text
    def custom_notification
      nil
    end

    def url
      options = { id: record.id, sub_domain: record.entity.sub_domain }
      record.is_a?(DealInvestor) ? deal_investor_path(options) : interest_path(options)
    end
  end
end
