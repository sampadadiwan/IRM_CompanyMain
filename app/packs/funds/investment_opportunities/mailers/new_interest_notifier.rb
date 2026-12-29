# Tells the opportunity firm's staff that an investor (or their relationship manager) sent an expression of interest.
# In the bell and by email, under the same settings as every other notice (BaseNotifier). Interests the firm records
# itself send nothing. Worked examples H15, E23, E24 — features/funds/portfolio/eoi_new_interest.feature
class NewInterestNotifier < BaseNotifier
  # Employees with this tag are told; when nobody has it, every active employee is
  RECIPIENT_TAG = "IO".freeze

  # The notifications list shows the subject, which is otherwise blank for someone whose email is off
  def recipient_attributes_for(recipient)
    super.merge(subject: self.class.subject(record))
  end

  class << self
    def subject(eoi)
      "New interest in #{eoi.investment_opportunity.company_name}: #{eoi.investor_name.presence || eoi.investor.investor_name}".truncate(200)
    end

    # @param submitted_by [User] the signed-in user who sent it
    def announce(eoi, submitted_by:)
      # Staff of the firm, or someone working for it (a parent firm's admin, support), recorded it themselves
      return if submitted_by.entity_id == eoi.entity_id || Pundit.policy(submitted_by, eoi).firm_side?

      recipients(eoi.entity).each { |user| with(record: eoi, entity_id: eoi.entity_id).deliver_later(user) }
    end

    private

    def recipients(entity)
      active = entity.employees.where(active: true)
      # with_tag is a LIKE, so "IO" also finds "Operations": keep only the exact tag
      tagged = active.with_tag(RECIPIENT_TAG).select { |user| user.tag_list.split(",").any? { |tag| tag.strip.casecmp?(RECIPIENT_TAG) } }
      tagged.presence || active.to_a
    end
  end

  def mailer_name(_notification = nil)
    NewInterestMailer
  end

  def email_method(_notification = nil)
    :notify_new_interest
  end

  def email_data(notification)
    { notification_id: notification.id, user_id: notification.recipient_id, entity_id: params[:entity_id],
      expression_of_interest_id: record.id }
  end

  notification_methods do
    def message
      "New interest from #{record.investor_name.presence || record.investor.investor_name}: #{record.investment_opportunity.company_name}"
    end

    # Internal notice with no customisable text
    def custom_notification
      nil
    end

    def url
      expression_of_interest_path(id: record.id, sub_domain: record.entity.sub_domain)
    end
  end
end
