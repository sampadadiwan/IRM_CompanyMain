# Who may see and change a firm's own Slack app (openspec/changes/slack-firm-owned-app, design card ①).
# - See it (and its description): a company admin of the app's own firm, Integrations on, Slack enabled.
# - Save, replace or remove keys: the same, never while CapHive support is signed in as the admin, because
#   the keys outlive the support visit (security item 17).
# Worked examples X2, X3.
class SlackAppPolicy < ApplicationPolicy
  def show?
    IntegrationConnectionPolicy.admin_with_integrations?(user) && own_record? && IntegrationProviders.enabled?(user.entity, "slack")
  end

  def manifest?
    show?
  end

  def update?
    show? && user.support_user_id.blank?
  end

  def destroy?
    update?
  end

  private

  def own_record?
    record.is_a?(SlackApp) && record.entity_id == user.entity_id
  end
end
