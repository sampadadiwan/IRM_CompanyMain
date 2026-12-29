class AccessRightPolicy < ApplicationPolicy
  def index?
    true
  end

  def show?
    # Support only in firms it may act in (SUP-1)
    # Category and user grants name no investor, so the last check is for investor grants only
    belongs_to_entity?(user, record) || support_for?(record) || record.user_id == user.id || (record.investor.present? && record.investor.investor_entity_id == user.entity_id)
  end

  def create?
    belongs_to_entity?(user, record) && Pundit.policy(user, record.owner).update?
  end

  def new?
    create?
  end

  def update?
    create?
  end

  def start_deal?
    update?
  end

  def edit?
    update?
  end

  # Support only in firms it may act in (SUP-1)
  def destroy?
    update? || support_for?(record)
  end

  # LA2 — in the /admin panel, granting, changing or removing access is for super users only;
  # support keeps the read-only pages there and grants access from the app itself when switched
  # into the firm. The app's own rules still apply on top (create? / update? / destroy?).
  # Admin::ApplicationController#authorize_resource picks these for the write actions.
  def admin_create?
    super_user? && create?
  end

  # LA2 — see admin_create?
  def admin_update?
    super_user? && update?
  end

  # LA2 — see admin_create?
  def admin_destroy?
    super_user? && destroy?
  end
end
