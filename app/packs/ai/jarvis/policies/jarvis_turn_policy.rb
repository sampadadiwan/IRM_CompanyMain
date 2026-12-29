# frozen_string_literal: true

# Who may read Jarvis activity (the turns Jarvis recorded: what was asked, said and looked up), design card ⑧, D21.
#
#   company admin               — every turn of their own firm (H115)
#   GP user acting as themselves — their own turns only (E165, X125)
#   investor persona, RM, CapHive support via "Login as" — refused (AiSelfGpUser, X126, X127)
#   another firm's user         — never sees this firm's turns (the scope names the firm, X128)
#
# The screen is open while the firm has Jarvis switched on, and stays open for a firm that switched it off but still holds records
# within retention (E174): its people can still see, and nothing new is added.
#
# entity_id and user_id are not ransackable; this scope is the only tenant filter, so a crafted ?entity_id= or (for a non-admin)
# ?user_id= changes nothing (X129).
class JarvisTurnPolicy < ApplicationPolicy
  class Scope < BaseScope
    def resolve
      return scope.none unless AiSelfGpUser.allowed?(user)

      firm = scope.where(entity_id: user.entity_id)
      user.has_cached_role?(:company_admin) ? firm : firm.where(user_id: user.id)
    end
  end

  # @return [Boolean] the menu entry and the list
  def index?
    return false unless AiSelfGpUser.allowed?(user)

    user.entity&.permissions&.enable_jarvis? || JarvisSession.exists?(entity_id: user.entity_id)
  end

  # @return [Boolean] one turn: the viewer's own firm, and for a non-admin their own turn
  def show?
    index? && record.entity_id == user.entity_id && (user.has_cached_role?(:company_admin) || record.user_id == user.id)
  end
end
