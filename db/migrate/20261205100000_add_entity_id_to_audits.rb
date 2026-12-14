# Audit Trail by owner, not by actor (openspec/changes/fix-audit-trail-client-scope, Fix row 1).
# The client that owns the changed record. AuditPolicy::Scope filters on it, so a client sees every change
# to its own records (whoever made it: a colleague, an LP, CapHive support, a job) and nothing of another
# client's. Nullable: rows of records whose owner can't be traced stay NULL and are shown to no client.
# On MySQL 8.4 ADD COLUMN is instant and ADD INDEX online. The index serves the list's
# `WHERE entity_id IN (…) ORDER BY id DESC LIMIT 20`.
class AddEntityIdToAudits < ActiveRecord::Migration[8.1]
  # Two statements on purpose: alone, ADD COLUMN is INSTANT (no table copy); combined with ADD INDEX in one
  # ALTER (bulk: true) MySQL runs the whole statement INPLACE and rebuilds the 2.1 GB table
  def change
    add_column :audits, :entity_id, :bigint # rubocop:disable Rails/BulkChangeTable
    add_index :audits, %i[entity_id id], name: "index_audits_on_entity_id_and_id"
  end
end
