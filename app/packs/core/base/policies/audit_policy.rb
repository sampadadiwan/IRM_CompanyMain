class AuditPolicy < ApplicationPolicy
  # The Audit Trail list (AuditsController#index) and its Excel download (AuditDownloadJob).
  # openspec/changes/fix-audit-trail-client-scope, Fix rows 3 and 4.
  #
  # Rows are chosen by the client that OWNS the changed record (audits.entity_id, stamped by
  # AuditOwnerStamp), the same tenant rule as BaseScope#resolve. Not by who made the change: an advisor
  # who edited Blue Peak's commitment and then switched to Golden Angels is in Golden Angels' staff now,
  # but the change is Blue Peak's (X1, X2), and changes to Golden Angels' records by an LP, CapHive support
  # or a job are Golden Angels' history (H1, E2, E3). Rows with no owner (NULL) match no client (E5, E6).
  class Scope < Scope
    def resolve
      if user.has_cached_role?(:company_admin)
        # H1, H2, E1: every change to the firm's records, whoever made it
        scope.where(entity_id: owner_entity_ids)
      else
        # H3, X2: only my own changes, and only to records of the firm I'm in now
        scope.where(user_id: user.id, entity_id: owner_entity_ids)
      end
    end

    # One record's history, as its own page shows it (AuditTrail component): every change, whoever made
    # it, but only rows owned by my firm — so a record I can open through another firm (an LP's view of a
    # GP's fund) never shows that firm's history. Used by the Support Assistant's list_record_history (X63).
    def resolve_owned
      scope.where(entity_id: owner_entity_ids)
    end

    private

    # The firm's own id; a Group Company also sees its child firms (E1). Unlike BaseScope#resolve the
    # group's own id is kept: its own settings and users are stamped with it, and would otherwise be
    # listed nowhere.
    def owner_entity_ids
      user.entity_type == "Group Company" ? [user.entity_id, *user.entity.child_ids] : [user.entity_id]
    end
  end

  def index?
    true
  end

  def show?
    record.user_id == user.id
  end

  def create?
    false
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

  def destroy?
    update?
  end
end
