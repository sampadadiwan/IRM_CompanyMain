# Records, on every new audit row, which client OWNS the changed record (audits.entity_id).
# openspec/changes/fix-audit-trail-client-scope, Fix row 2.
#
# Why: the Audit Trail (AuditPolicy::Scope) shows a client every change to its own records and nothing of
# another client's. The person who made the change (audits.user_id) can't tell you that: an LP, CapHive
# support or a background job changes a client's records too, and an advisor works for several clients.
# The owner is the changed record's own entity, so it is copied onto the row when the row is written.
#
# Example: Asha, an advisor, edits Blue Peak's commitment 9001 while working in Blue Peak. The row gets
# entity_id = Blue Peak (the commitment's entity), and it stays Blue Peak's after Asha switches to
# Golden Angels (X1). An LP's or a job's change of a Golden Angels commitment gets Golden Angels (H1).
#
# Included into Audited::Audit from config/initializers/audited.rb, so every write path is covered:
# the gem's write_audit (record.audits.create), Audited.audit_class.as_user in jobs, and direct
# Audit.create! calls.
module AuditOwnerStamp
  extend ActiveSupport::Concern

  # CapHive's own content: no client owns it, so its rows stay NULL and no client sees them (E5)
  CLIENTLESS_TYPES = %w[FaqEntry GuideSearchSynonym].freeze

  included do
    # Audited::Audit is a gem class that code reloading never replaces, so after a reload in development
    # this module is included again (its newest methods win) but the callback is registered only once
    before_create :stamp_owner_entity unless _create_callbacks.any? { |callback| callback.filter == :stamp_owner_entity }
  end

  private

  def stamp_owner_entity
    # A row written with its owner already set (e.g. by the backfill's tests) is left alone
    return if entity_id.present?

    self.entity_id = owner_entity_id
    # Nothing names an owner: the row is hidden from every client (fails closed). Say so, naming the
    # model, so a new audited model without entity_id is noticed rather than silently hidden.
    return if entity_id.present? || CLIENTLESS_TYPES.include?(auditable_type)

    Rails.logger.warn("[AuditOwnerStamp] no owning entity for #{auditable_type} ##{auditable_id} (#{action}); " \
                      "the audit is hidden from every client's Audit Trail")
  end

  def owner_entity_id
    # E2 — a firm's own row (its settings, its name) is owned by the firm itself
    return auditable_id if auditable_type == "Entity"

    # The changed record's entity; otherwise the record it is audited with (associated_with:), e.g. a
    # journal line's journal
    loaded_record(:auditable).try(:entity_id) || loaded_record(:associated).try(:entity_id)
  end

  # The gem writes the row through record.audits, so the record is already in memory; no query then.
  # A row written by hand for a record that no longer exists, or of a model removed from the code, has
  # nothing to load (nil). Any other error is raised: swallowing it would silently hide the row.
  def loaded_record(name)
    association = association(name)
    return association.target if association.loaded?
    return nil unless public_send("#{name}_type").to_s.safe_constantize

    public_send(name)
  end
end
