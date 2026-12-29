# frozen_string_literal: true

# Which deleted documents / folders a person may be told about: only those they could have opened BEFORE the
# deletion. Starts from the firm scope (policy_scope) and then applies DocumentPolicy#show?'s rules for staff
# who are not company admins, restated for deleted rows.
#
# Why not DocumentPolicy.openable_by_firm_staff: it builds on Document's default scope and Folder's, both of
# which hide deleted rows, so a document in a deleted folder (the usual case when a whole data room folder is
# removed) would be judged against no folder at all. Here the folder is read with_deleted.
#
# Rule for a deleted document (staff of the document's firm; anyone else gets nothing, as policy_scope is firm-only):
#   company admin with documents on  -> every document of the firm
#   everyone else                    -> public documents, or owner visible to them AND folder not private
# Rule for a deleted folder: company admin -> all of the firm's; everyone else -> folders that are not private.
module DeletedDocumentAccess
  # The most documents checked one by one for a non-admin; beyond it the answer is limited to the newest ones
  MAX_CHECKED = 5000

  module_function

  # @param user [User]
  # @param scope [ActiveRecord::Relation] Document.only_deleted or Folder.only_deleted, already through policy_scope
  # @return [ActiveRecord::Relation]
  # @param notes [Hash, nil] filled with :access_checked_latest => N when only the newest N documents were access-checked
  def limit(user, scope, notes: nil)
    return scope if user.enable_documents && user.has_cached_role?(:company_admin)
    return scope.none unless user.enable_documents

    scope.klass == Folder ? scope.where(private: [false, nil]) : documents_visible(user, scope, notes)
  end

  def documents_visible(user, scope, notes)
    rows = scope.reorder(deleted_at: :desc).limit(MAX_CHECKED + 1).pluck(:id, :owner_type, :owner_id, :folder_id, :public_visibility)
    # One over the cap tells us there were more: say so rather than silently answer for the newest only
    if rows.size > MAX_CHECKED
      notes[:access_checked_latest] = MAX_CHECKED if notes
      rows = rows.first(MAX_CHECKED)
    end
    private_folders = Folder.with_deleted.where(id: rows.filter_map { |r| r[3] }.uniq, private: true).pluck(:id).to_set
    visible_owner = owner_visibility(user, rows)

    ids = rows.filter_map do |id, owner_type, owner_id, folder_id, public_visibility|
      id if public_visibility || (visible_owner[[owner_type, owner_id]] && private_folders.exclude?(folder_id))
    end
    scope.where(id: ids)
  end

  # { [owner_type, owner_id] => Boolean }: each owner is asked once, through its own policy (the one show? uses)
  def owner_visibility(user, rows)
    rows.filter_map { |r| [r[1], r[2]] if r[1] && r[2] }.uniq.group_by(&:first).each_with_object({}) do |(type, pairs), memo|
      klass = type.safe_constantize
      owners = if klass
                 (klass.respond_to?(:with_deleted) ? klass.with_deleted : klass).where(id: pairs.map(&:last)).index_by(&:id)
               else
                 {}
               end
      pairs.each { |pair| memo[pair] = owners[pair.last] ? Pundit.policy(user, owners[pair.last]).show? : false }
    end
  end
end
