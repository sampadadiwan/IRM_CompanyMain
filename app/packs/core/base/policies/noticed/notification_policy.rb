module Noticed
  class NotificationPolicy < ApplicationPolicy
    class Scope < Scope
      # Used by the notifications screen and by the Support Assistant's list_notifications tool (X62).
      def resolve
        # Investor persona: only notices addressed to me, never another LP's (X62)
        addressed_to_me = scope.where(recipient_type: "User", recipient_id: user.id)
        return addressed_to_me if user.curr_role == "investor"

        # Staff: every notice raised by my firm's events, plus anything addressed to me. Filtered on
        # noticed_events.entity_id (the indexed generated column over params' entity_id, which every
        # BaseNotifier requires) rather than raw JSON_EXTRACT SQL, so it runs on SQLite too.
        scope.joins(:event).where(noticed_events: { entity_id: user.entity_id }).or(addressed_to_me.joins(:event))
      end
    end

    def index?
      !user.investor_advisor? || user.has_cached_role?(:company_admin)
    end

    def show?
      (user.id == record.recipient_id && record.recipient_type == "User") ||
        permissioned_employee?(:read, owner: record.event.record)
    end

    # The email / WhatsApp popups show what was sent to the recipient, so whoever may see the
    # notification may see them - recipients included, who never reach `show` (it redirects them)
    def email?
      show?
    end

    def whatsapp?
      show?
    end

    def mark_as_read?
      user.id == record.recipient_id && record.recipient_type == "User"
    end

    def create?
      false
    end

    def new?
      create?
    end

    def update?
      create?
    end

    def edit?
      update?
    end

    def destroy?
      update?
    end
  end
end
