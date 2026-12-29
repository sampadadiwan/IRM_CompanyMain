# frozen_string_literal: true

# Who may edit a firm's Jarvis house rules (design card ⑨, X112–X114): a company admin of the firm acting as themselves. Not an
# employee, not CapHive support "Login as" (AiSelfGpUser, the rule Jarvis itself uses: support must not shape a firm's assistant
# on its behalf), not an investor persona or an RM. The record is always the signed-in user's own firm's (JarvisHouseRule.for),
# so there is no id in the URL to forge (X113). Shown only while the firm has Jarvis switched on.
class JarvisHouseRulePolicy < ApplicationPolicy
  # @return [Boolean]
  def edit?
    user.has_cached_role?(:company_admin) && AiSelfGpUser.allowed?(user) && user.entity&.permissions&.enable_jarvis? &&
      (record.is_a?(Class) || record.entity_id == user.entity_id)
  end

  def update?
    edit?
  end
end
