# Who sees and who changes a favorite (openspec/changes/archive/2026-11-28-entity-level-favorites, card ⑤).
# Only me (level "user"): its creator, in the firm it was made in. Everyone (level "entity"): every employee of the
# firm sees it; company admins of the firm change it. Users of other firms, and users signed in as investors, never
# see a firm's pinned favorites (X4).
class FavoritePolicy < ApplicationPolicy
  class Scope < Scope
    # D10 personal favorites of the firm the user is in; pinned ones only for employees (X4, E11)
    def resolve
      mine = scope.where(entity_id: user.entity_id, level: "user", user_id: user.id)
      return mine unless user.curr_role == "employee"

      mine.or(scope.where(entity_id: user.entity_id, level: "entity"))
    end
  end

  def index?
    true
  end

  # In the user's firm, and either theirs or pinned for an employee (X4, X6)
  def show?
    same_firm? && (personal? ? creator? : user.curr_role == "employee")
  end

  def open?
    show?
  end

  # The heart only ever creates "Only me" favorites, for the signed-in user in their own firm (D7)
  def create?
    creator? && same_firm? && personal?
  end

  def new?
    create?
  end

  # Only me: its creator. Everyone: any company admin of the firm (X2, E8)
  def update?
    same_firm? && (personal? ? creator? : company_admin?)
  end

  def edit?
    update?
  end

  def destroy?
    update?
  end

  # Pin or unpin: a company admin, on a favorite they made, never for an AI draft report (D7, E10)
  def pin?
    same_firm? && creator? && company_admin? && record.report&.category != Favorite::AI_DRAFT_CATEGORY
  end

  # X3 level is accepted only from someone who may pin
  def permitted_attributes
    pin? ? %i[title level] : %i[title]
  end

  private

  def same_firm?
    record.entity_id == user.entity_id
  end

  def creator?
    record.user_id == user.id
  end

  def personal?
    record.level.to_s != "entity"
  end

  def company_admin?
    user.has_cached_role?(:company_admin)
  end
end
