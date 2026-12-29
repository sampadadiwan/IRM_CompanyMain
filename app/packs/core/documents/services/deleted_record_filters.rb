# frozen_string_literal: true

# The filters of the "deleted documents / folders" question, in ONE place: used by the show_deleted screen
# (ApplicationController#show_deleted, for documents and folders) and by the list_deleted_documents tool
# (MCP + Jarvis), so the link the tool hands back opens the screen on exactly the rows the tool counted.
#
# Params (all optional, string keys or symbols):
#   folder_id      a folder AND everything below it (a data room folder includes its subfolders, deleted ones too)
#   owner_type/owner_id   what the record was filed on (e.g. "CapitalRemittance")
#   fund_id / capital_call_id / investor_id   owners reached through the owner's own columns: a remittance's
#                  call, a commitment's fund... (OWNER_TABLES)
#   deleted_from / deleted_to   ISO dates, both inclusive, compared to deleted_at in the app time zone
#   deleted_by     part of the deleting user's name (DeletionAudit.deleted_by)
module DeletedRecordFilters
  PARAMS = %w[folder_id owner_type owner_id fund_id capital_call_id investor_id deleted_from deleted_to deleted_by].freeze

  # Owner types that carry the column, and its table, for the fund/call/investor shortcuts.
  # A Fund owner is matched on its own id for fund_id.
  OWNER_TABLES = {
    "fund_id" => { "CapitalRemittance" => "capital_remittances", "CapitalCommitment" => "capital_commitments",
                   "CapitalDistributionPayment" => "capital_distribution_payments", "CapitalCall" => "capital_calls",
                   "CapitalDistribution" => "capital_distributions" },
    "capital_call_id" => { "CapitalRemittance" => "capital_remittances" },
    "investor_id" => { "CapitalRemittance" => "capital_remittances", "CapitalCommitment" => "capital_commitments",
                       "CapitalDistributionPayment" => "capital_distribution_payments" }
  }.freeze

  module_function

  # @param scope [ActiveRecord::Relation] Document.only_deleted / Folder.only_deleted, already limited by the viewer's access
  # @param params [Hash, ActionController::Parameters]
  # @return [ActiveRecord::Relation]
  # @param notes [Hash, nil] filled with :searched_latest => N when the "deleted by" search was cut to the newest N records
  def apply(scope, params, notes: nil)
    p = params.to_h.stringify_keys.slice(*PARAMS).compact_blank
    return scope if p.empty?

    scope = in_folder(scope, p["folder_id"]) if p["folder_id"]
    scope = scope.where(owner_type: p["owner_type"]) if p["owner_type"]
    scope = scope.where(owner_id: p["owner_id"]) if p["owner_id"]
    OWNER_TABLES.each_key { |key| scope = through_owner(scope, key, p[key]) if p[key] }
    scope = scope.where(deleted_at: date(p["deleted_from"]).beginning_of_day..) if date(p["deleted_from"])
    scope = scope.where(deleted_at: ..date(p["deleted_to"]).end_of_day) if date(p["deleted_to"])
    return scope unless p["deleted_by"]

    # Dates are applied above, BEFORE this cap, so a date range really reaches older rows
    cap = DeletionAudit::MAX_FILTER_CANDIDATES
    notes[:searched_latest] = cap if notes && scope.reorder(nil).limit(cap + 1).count > cap
    DeletionAudit.deleted_by(scope, p["deleted_by"])
  end

  # The folder and every folder below it (ancestry stores "root/child" paths; deleted subfolders count, as
  # their documents were deleted with them). A Folder scope is matched on the folder ids themselves.
  def in_folder(scope, folder_id)
    ids = subtree_ids(folder_id)
    scope.klass == Folder ? scope.where(id: ids) : scope.where(folder_id: ids)
  end

  def subtree_ids(folder_id)
    folder = Folder.with_deleted.find_by(id: folder_id)
    return [] unless folder

    below = folder.child_ancestry
    Folder.with_deleted.where(entity_id: folder.entity_id)
          .where("folders.ancestry = ? OR folders.ancestry LIKE ?", below, "#{Folder.sanitize_sql_like(below)}/%").pluck(:id) + [folder.id]
  end

  def through_owner(scope, key, value)
    clauses = OWNER_TABLES.fetch(key).map do |type, table|
      Document.sanitize_sql_array(["(#{scope.klass.table_name}.owner_type = ? AND #{scope.klass.table_name}.owner_id IN (SELECT id FROM #{table} WHERE #{key} = ?))", type, value])
    end
    clauses << Document.sanitize_sql_array(["(#{scope.klass.table_name}.owner_type = 'Fund' AND #{scope.klass.table_name}.owner_id = ?)", value]) if key == "fund_id"
    scope.where(clauses.join(" OR "))
  end

  # @return [Date, nil] nil for a blank or unreadable date (the filter is then not applied, never raised)
  def date(value)
    Date.iso8601(value.to_s)
  rescue ArgumentError
    nil
  end
end
