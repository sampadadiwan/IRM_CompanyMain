module Audited
  # CapHive staff's Admin → Audits (Admin::Audited::AuditsController).
  # openspec/changes/fix-audit-trail-client-scope, Fix rows 5 and 6.
  #
  # A support user sees only the audits of clients mapped to them with support switched on: the same rule
  # BaseScope#resolve_admin applies to every other admin list, keyed here by the audit's owner
  # (audits.entity_id). A super user sees every audit, as before (R6).
  class AuditPolicy < ApplicationPolicy
    class Scope < Scope
      # X5 — the admin list
      def resolve_admin
        if user.has_cached_role?(:super)
          scope
        elsif user.has_cached_role?(:support)
          scope.where(entity_id: Audited::AuditPolicy.supported_entity_ids(user))
        else
          scope.none
        end
      end
    end

    # The clients this support user may see: an enabled mapping to them, on a client with support switched on
    # (BaseScope#resolve_admin's join, as a subquery on entities)
    def self.supported_entity_ids(user)
      Entity.joins(:support_client_mappings)
            .where(support_client_mappings: { user_id: user.id, enabled: true })
            .merge(Entity.where_permissions(:enable_support))
            .select(:id)
    end

    def index?
      support?
    end

    # X6 — one audit by its URL: super, or a support user mapped to the audit's client. Refused otherwise
    # ("Access Denied"); an audit with no owner is for super users only.
    def show?
      return true if super_user?
      return false unless user.has_cached_role?(:support) && record.entity_id

      Audited::AuditPolicy.supported_entity_ids(user).exists?(id: record.entity_id)
    end
  end
end
