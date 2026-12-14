# Who may use the Simulators page (design D17).
# - A company admin of a firm with Integrations on: their own entity only (the page fixes the entity
#   to theirs). Simulated connections hold no credentials and never leave CapHive, so this is safe
#   for a firm's own admin — including when CapHive support is signed in as that admin.
# - CapHive staff acting as themselves (not while signed in as a client):
#   - a super user may target any entity;
#   - a support user may target only entities they have an enabled support mapping for (the same rule
#     BaseScope#resolve_admin uses for support access).
# Real connections are never touched: IntegrationSimulation refuses non-simulated rows.
# Worked examples H21–H24, E47–E49, X20–X25.
class IntegrationSimulatorPolicy < ApplicationPolicy
  def self.staff?(user)
    user.support_user_id.blank? && (user.has_cached_role?(:super) || user.has_cached_role?(:support))
  end

  # H24 — a firm's own company admin, with Integrations switched on
  def self.firm_admin?(user)
    IntegrationConnectionPolicy.admin_with_integrations?(user)
  end

  # X25 — the page itself: staff, or a firm's company admin
  def index?
    self.class.staff?(user) || self.class.firm_admin?(user)
  end

  # Staff choose the entity; a firm admin's page is fixed to their own
  def choose_entity?
    self.class.staff?(user)
  end

  # X20, X22 — the entity the page acts on (record is an Entity)
  def simulate?
    return false unless record.is_a?(Entity)
    return true if self.class.staff?(user) && user.has_cached_role?(:super)
    return true if self.class.staff?(user) && mapped_support_entity?
    return true if self.class.firm_admin?(user) && record.id == user.entity_id

    false
  end

  private

  # Same rule as BaseScope#resolve_admin: an enabled mapping, on a firm with support switched on
  def mapped_support_entity?
    user.has_cached_role?(:support) && record.permissions.enable_support? &&
      SupportClientMapping.exists?(user_id: user.id, entity_id: record.id, enabled: true)
  end
end
