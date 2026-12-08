class InvestorAccessPolicy < ApplicationPolicy
  def index?
    user.has_cached_role?(:company_admin)
    # !user.investor_advisor?
  end

  # The search action had no policy method, so every visit was a NoMethodError 500. Nothing links to
  # it and its query branch discards the hits, so it was never a working feature: refuse it cleanly
  # (deny_access) instead of switching on an unfinished search.
  def search?
    false
  end

  def show?
    user.has_cached_role?(:company_admin) &&
      (belongs_to_entity?(user, record) || user.entity_id == record.investor.investor_entity_id)
  end

  # SECURITY (finding M5): granting/editing investor access follows the authority to manage the
  # INVESTOR itself — anyone who can update the investor may create or update its access grants.
  # InvestorPolicy#update? already encodes the right scope: company admins, employees with
  # investor-update permission or explicit access to that investor, and support. This is more precise
  # than a blanket company_admin gate (and than the previous belongs_to_entity? gate, which let any
  # employee of the managing entity grant access). Self-service requests still go through
  # request_access? below, which forces approved=false so a requester cannot grant themselves access.
  def create?
    record.investor.present? && new_policy(record.investor).update?
  end

  def request_access?
    user.entity_id == record.investor.investor_entity_id && !record.approved
  end

  def new?
    create?
  end

  def update?
    record.investor.present? && new_policy(record.investor).update?
  end

  def approve?
    update?
  end

  def edit?
    update?
  end

  def destroy?
    create?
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
