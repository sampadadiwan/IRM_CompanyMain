class NotePolicy < ApplicationPolicy
  class Scope < BaseScope
    def resolve
      if user.has_cached_role?(:company_admin)
        scope.where(entity_id: user.entity_id)
      else
        # E22 — a non-admin's own notes, within the firm they are working in (never another firm's)
        scope.where(user_id: user.id, entity_id: user.entity_id)
      end
    end
  end

  def index?
    user.enable_investors
  end

  def show?
    user.enable_investors &&
      belongs_to_entity?(user, record) && (user.has_cached_role?(:company_admin) || (user.id == record.user_id) || (record.owner && owner_policy.show?) || support?)
  end

  def create?
    # D: the parent is in one of the user's firms (funds_api_security_policy_plan.md)
    belongs_to_entity?(user, record) && parent_in_users_firms?(record.owner) &&
      (user.has_cached_role?(:company_admin) || (record.owner && owner_policy.create?) ||
       (user.id == record.user_id && owner_openable?) || support?)
  end

  # Adding a new policy to check only for notes that are added via Deal Notes Tab
  def deal_note_create?
    belongs_to_entity?(user, record) && (user.has_cached_role?(:company_admin) || (record.owner && owner_policy.create?) || support?)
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

  # D10 (openspec/changes/quick-capture-notes-tasks-events) — notes may hang off any record now,
  # so writing your own note on a record also needs you to be able to open that record. Before,
  # "own note" alone passed, which let a direct request attach a note to a fund of the firm the
  # author has no access to (X5). A personal note (owner = the author) needs nothing more.
  def owner_openable?
    record.owner.nil? || record.owner == user || owner_policy.show?
  end

  def destroy?
    update? || (user.id == record.user_id && record.owner && owner_policy.show?)
  end
end
