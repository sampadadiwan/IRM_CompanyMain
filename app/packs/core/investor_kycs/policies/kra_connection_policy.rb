# KRA connections hold a fund's registry login, so only CapHive super users see or manage them, in
# Admin › KRA connections (X1). Same rule as CkycConnectionPolicy.
class KraConnectionPolicy < ApplicationPolicy
  def index? = super_user?
  def show? = super_user?
  def create? = super_user?
  def new? = create?
  def update? = super_user?
  def edit? = update?
  def destroy? = super_user?
  def test_connection? = super_user?

  class Scope < Scope
    def resolve
      user.has_cached_role?(:super) ? scope.all : scope.none
    end

    # Administrate calls this instead of resolve; connections are not limited by support client mappings
    def resolve_admin = resolve
  end
end
