# The connections health page across firms (openspec/changes/integration-health-console): CapHive staff acting as
# themselves — a super user sees every firm, a support user only the firms they have an enabled support mapping for
# (the Simulators rule, IntegrationSimulatorPolicy). Never while signed in as a client.
class IntegrationHealthPolicy < ApplicationPolicy
  def index?
    IntegrationSimulatorPolicy.staff?(user)
  end

  # The entity ids the user may see; nil = every firm (super)
  def entity_ids
    return nil if user.has_cached_role?(:super)

    SupportClientMapping.where(user_id: user.id, enabled: true).pluck(:entity_id).then do |ids|
      Entity.where(id: ids).select(:id, :permissions).select { |e| e.permissions.enable_support? }.map(&:id)
    end
  end
end
