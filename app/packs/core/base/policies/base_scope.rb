class BaseScope
  def initialize(user, scope)
    @user = user
    @scope = scope
  end

  def resolve
    if user.entity_type == "Group Company"
      scope.where(entity_id: user.entity.child_ids)
    else
      scope.where(entity_id: user.entity_id)
    end
  end

  def resolve_admin
    # Audits are not in this list: Audited::AuditPolicy::Scope#resolve_admin limits them to the support
    # user's mapped clients (openspec/changes/fix-audit-trail-client-scope, X5)
    # Global help data (reports, quick links and their steps) is listed whole. QuickLinkStepPolicy has no
    # Scope of its own, so `QuickLinkStepPolicy::Scope` resolved to the inherited ApplicationPolicy::Scope and
    # this branch also listed EVERY firm's rows for each model without its own scope (access rights,
    # documents, e-signatures, folders, investor accesses, valuations). Steps are now matched by model
    # instead, so those lists fall through to the support-mapping rule below like every other admin list.
    if instance_of?(ReportPolicy::Scope) || instance_of?(QuickLinkPolicy::Scope) || quick_link_steps?
      scope
    elsif user.has_cached_role?(:support) || user.has_cached_role?(:super)
      scope.joins(entity: :support_client_mappings).where(support_client_mappings: { user_id: user.id, enabled: true }).merge(Entity.where_permissions(:enable_support))
    else
      scope.none
    end
  end

  private

  attr_reader :user, :scope

  # The scope is a QuickLinkStep class or relation (steps have no entity, so the mapping join can't apply)
  def quick_link_steps?
    model = scope.is_a?(Class) ? scope : scope.try(:klass)
    model.present? && model <= QuickLinkStep
  end
end
