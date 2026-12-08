class TaskPolicy < ApplicationPolicy
  class Scope < Scope
    def resolve
      if user.support?
        # Support user
        scope.where("entity_id=? or for_entity_id=?", user.entity_id, user.entity_id)
      elsif user.has_cached_role?(:company_admin) || user.curr_role == "investor"
        # Show tasks which are not for support only
        scope.where("entity_id=? or for_entity_id=?", user.entity_id, user.entity_id).not_for_support
      elsif user.has_cached_role?(:employee)
        # Employees can see tasks assigned to them OR tasks for deals they have access to
        # For simplicity in this feature, we allow seeing all deal tasks for their entity
        # E21 — "assigned to me" stays within the firm the user is working in: an advisor assigned a
        # task at another firm does not see it here (add-support-assistant-coverage, card ⑤)
        scope.where("entity_id=?", user.entity_id).where(owner_type: %w[Deal DealInvestor]).or(
          scope.where("assigned_to_id=? and entity_id=?", user.id, user.entity_id)
        ).not_for_support
      else
        scope.none
      end
    end
  end

  def index?
    !user.investor_advisor?
  end

  def deal_tasks?
    index?
  end

  # Support sees every task (support-only ones too) in firms it may act in; everyone else, and
  # support elsewhere, the usual create? test on tasks not meant for support (SUP-4)
  def show?
    support_for?(record, record.owner) || (create? && record.for_support == false)
  end

  def create?
    # Support only in firms it may act in: the task's and its owner's (SUP-4)
    return true if support_for?(record, record.owner)
    return true if lp_query?
    return false unless belongs_to_entity?(user, record)
    # D: the parent is in one of the user's firms (funds_api_security_policy_plan.md)
    return false unless parent_in_users_firms?(record.owner)
    return true if user.has_cached_role?(:company_admin)
    return true if crud?(user, record, :create)
    return true if record.owner.blank? && user.has_cached_role?(:employee)
    return true if record.owner.blank? # Allow creation when owner not yet set

    owner_policy.update?
  end

  def new?
    create?
  end

  def update?
    create? # || (record.owner && Pundit.policy(user, record.owner).show?)
  end

  def completed?
    update?
  end

  # Kanban board drag & drop — same rights as completing/editing a task
  def update_status?
    update?
  end

  def edit?
    update?
  end

  def destroy?
    update?
  end

  def destroy_series?
    destroy?
  end

  private

  # An LP's query on their own deal investor (TasksController#assign_lp_query_entities): the task sits in the
  # deal's firm and is addressed to the LP's firm. Allowed only for an investor user whose firm is that deal
  # investor's investor and who can see the deal investor - never a support task.
  def lp_query?
    owner = record.owner
    return false unless user.curr_role_investor? && owner.is_a?(DealInvestor)
    return false if record.for_support
    return false unless record.entity_id == owner.entity_id && record.for_entity_id == user.entity_id

    belongs_to_investor_entity?(user, owner) && Pundit.policy!(user, owner).show?
  end
end
