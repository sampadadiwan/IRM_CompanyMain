# CKYC connections are CapHive-only (spec: Access to connections): CapHive super users manage them in
# Admin › CKYC connections; fund users, fund admins and investors never see them.
# openspec/changes/archive/2026-12-24-ckyc-2-0-digio/business-rules.md X26
# Used by both CKYC versions: each fund's lookups run on its own DigiCKYC service (restore-ckyc-1-0, D17).
class CkycConnectionPolicy < ApplicationPolicy
  def index? = super_user?
  def show? = super_user?
  def create? = super_user?
  def new? = create?
  def update? = super_user?
  def edit? = update?
  def destroy? = super_user?
  def test_connection? = super_user?
  def certificate? = super_user?

  class Scope < Scope
    def resolve
      user.has_cached_role?(:super) ? scope.all : scope.none
    end

    # Administrate calls this instead of resolve; connections are not limited by support client mappings
    def resolve_admin = resolve
  end
end
