# frozen_string_literal: true

# The Support Assistant's read log is reviewed by CapHive super users only (X38, X39): fund-side users
# and CapHive support never see it, and nobody edits it (rows are append-only).
#
# @see openspec/changes/add-support-assistant/design.md (card ⑧ Read log and alerts)
class SupportAssistantReadPolicy < ApplicationPolicy
  def index?
    super_user?
  end

  def show?
    super_user?
  end

  # Super users see every row; everyone else nothing.
  class Scope < Scope
    def resolve
      user.has_cached_role?(:super) ? scope.all : scope.none
    end

    # Administrate's Punditize prefers resolve_admin when a scope defines it.
    def resolve_admin
      resolve
    end
  end
end
