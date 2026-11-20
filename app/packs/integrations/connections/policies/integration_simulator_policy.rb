# Who may use the Simulators page (design D17). CapHive staff only, acting as themselves:
# - a super user may target any entity;
# - a support user may target only entities they have an enabled support mapping for (the same rule
#   BaseScope#resolve_admin uses for support access);
# - nobody while CapHive support is signed in as a client (support_user_id present).
# Real connections are never touched: IntegrationSimulation refuses non-simulated rows.
# Worked examples H21–H23, E47–E49, X20–X23.
class IntegrationSimulatorPolicy < ApplicationPolicy
  def self.staff?(user)
    user.support_user_id.blank? && (user.has_cached_role?(:super) || user.has_cached_role?(:support))
  end

  # X20 — the page itself
  def index?
    self.class.staff?(user)
  end

  # X22 — the entity the page acts on (record is an Entity)
  def simulate?
    return false unless index? && record.is_a?(Entity)
    return true if user.has_cached_role?(:super)

    # Same rule as BaseScope#resolve_admin: an enabled mapping, on a firm with support switched on
    record.permissions.enable_support? &&
      SupportClientMapping.exists?(user_id: user.id, entity_id: record.id, enabled: true)
  end
end
