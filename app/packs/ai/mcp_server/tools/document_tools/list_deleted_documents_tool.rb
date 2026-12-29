# frozen_string_literal: true

# MCP tool: which documents (or folders) were deleted, and who deleted them. Read-only.
#
# One answer, three shared pieces so it never disagrees with the show_deleted screen:
#   - DeletionAudit          who / when / which IP (one bounded audits query)
#   - DeletedRecordFilters   the filters, also applied by the screen the link opens
#   - DeletedDocumentAccess  only what the person could have opened before the deletion
# Every answer carries `deleted_list_link`, the screen with the same filters, because Restore lives there.
# There is deliberately no restore tool.
class ListDeletedDocumentsTool < ApplicationMcpTool
  ontology "list_deleted_documents"

  DEFAULT_LIMIT = 25
  MAX_LIMIT = 50
  KINDS = { "documents" => Document, "folders" => Folder }.freeze
  SYSTEM = "System"

  # The tool's own arguments that mean something to the screen, as top-level params
  SCREEN_FILTERS = DeletedRecordFilters::PARAMS

  def self.call(server_context:, kind: "documents", name_contains: nil, folder_name: nil, limit: DEFAULT_LIMIT, **filters)
    user = server_context[:user]
    model = KINDS[kind.to_s.presence || "documents"]
    return error("kind must be documents or folders.") unless model

    filters = filters.stringify_keys.slice(*SCREEN_FILTERS).compact_blank
    problem = bad_dates(filters)
    return error(problem) if problem

    if folder_name.present?
      folder, message = find_folder(user, folder_name)
      return message if message

      filters["folder_id"] = folder.id
    end

    notes = {}
    scope = DeletedDocumentAccess.limit(user, Pundit.policy_scope(user, model.only_deleted), notes:)
    scope = scope.ransack(name_cont: name_contains).result if name_contains.present?
    scope = DeletedRecordFilters.apply(scope, filters, notes:)
    extra = cap_note(notes)

    total = scope.count
    link = list_link(model, name_contains, filters)
    return json(message: "No deleted #{kind} match.", total_matching: 0, deleted_list_link: link, **extra) if total.zero?

    rows = rows_for(model, scope.reorder(deleted_at: :desc, id: :desc).limit(limit_for(limit)))
    json(rows.map { |row| row.merge(total_matching: total, deleted_list_link: link, **extra) })
  end

  class << self
    private

    # Said in words for the model to pass on: a capped "deleted by" search must not read as a complete one
    def cap_note(notes)
      out = {}
      if (n = notes[:searched_latest])
        out[:searched_latest] = n
        out[:note] = "Searched the latest #{n.to_fs(:delimited)} deletions only for that person; give deleted_from and deleted_to to look further back."
      end
      if (n = notes[:access_checked_latest])
        out[:access_checked_latest] = n
        out[:note] = [out[:note], "Checked what you may open for the latest #{n.to_fs(:delimited)} deleted documents only; narrow by folder or dates to look further back."].compact.join(" ")
      end
      out
    end

    def limit_for(limit)
      limit.to_i.zero? ? DEFAULT_LIMIT : limit.to_i.clamp(1, MAX_LIMIT)
    end

    # A date that cannot be read is refused: dropping it would answer for ALL dates and look filtered
    def bad_dates(filters)
      %w[deleted_from deleted_to].each do |key|
        next if filters[key].blank?

        return "#{key} must be a date like 2026-12-31." unless DeletedRecordFilters.date(filters[key])
      end
      nil
    end

    # [folder, nil] | [nil, response]: an exact (case-insensitive) name among the firm's folders the user may be told about
    def find_folder(user, name)
      matches = DeletedDocumentAccess.limit(user, Pundit.policy_scope(user, Folder.with_deleted))
                                     .where("LOWER(folders.name) = ?", name.to_s.squish.downcase).order(:full_path).limit(10).to_a
      return [nil, error("No folder named #{name.to_json} #{McpRecordLookup::NOT_FOUND}")] if matches.empty?
      return [matches.first, nil] if matches.one?

      [nil, json(message: "#{matches.size} folders are named #{name.to_json}. Ask the user which one, then call again with its folder_id.",
                 matches: matches.map { |f| { folder_id: f.id, folder: f.full_path } })]
    end

    # One page of rows. pluck, not records: documents carry wide columns and an after_initialize that needs them all
    def rows_for(model, relation)
      model == Folder ? folder_rows(relation) : document_rows(relation)
    end

    def document_rows(relation)
      docs = relation.pluck(:id, :name, :folder_id, :owner_type, :owner_id, :deleted_at)
      deletions = DeletionAudit.users_for(Document, docs.map(&:first))
      paths = Folder.with_deleted.where(id: docs.filter_map { |d| d[2] }.uniq).pluck(:id, :full_path).to_h
      labels = owner_labels(docs.map { |d| [d[3], d[4]] })
      gone = gone_owners(docs.map { |d| [d[3], d[4]] })
      docs.map do |id, name, folder_id, owner_type, owner_id, deleted_at|
        { kind: "document", name:, folder: paths[folder_id], belongs_to: owner_type, owner: labels[[owner_type, owner_id]],
          owner_gone: (gone.include?([owner_type, owner_id]) if owner_type && owner_id), **deletion_cells(deletions[id], deleted_at) }
      end
    end

    # The records that were deleted too. That they are gone is a fact; whether the document went because of it is not recorded
    # @return [Set<Array(String, Integer)>]
    def gone_owners(pairs)
      pairs.reject { |type, id| type.nil? || id.nil? }.uniq.group_by(&:first).each_with_object(Set.new) do |(type, group), gone|
        # Without with_deleted: a record in the bin is gone from every screen as well
        # A type that cannot be read is not said to be gone
        next unless (klass = RecordNames.class_for(type))

        there = klass.where(id: group.map(&:last)).pluck(:id)
        gone.merge(group.reject { |_type, id| there.include?(id) })
      end
    end

    def folder_rows(relation)
      folders = relation.pluck(:id, :name, :full_path, :owner_type, :owner_id, :deleted_at)
      deletions = DeletionAudit.users_for(Folder, folders.map(&:first))
      labels = owner_labels(folders.map { |f| [f[3], f[4]] })
      folders.map do |id, name, path, owner_type, owner_id, deleted_at|
        { kind: "folder", name:, folder: path, belongs_to: owner_type, owner: labels[[owner_type, owner_id]],
          **deletion_cells(deletions[id], deleted_at) }
      end
    end

    def deletion_cells(deletion, deleted_at)
      { deleted_at: deleted_at&.iso8601, deleted_by: deletion&.user&.full_name&.squish.presence || SYSTEM, ip_address: deletion&.ip }
    end

    # { [type, id] => "Fund 1" }: one query per owner type on the page, deleted owners included
    def owner_labels(pairs)
      pairs.compact.reject { |type, id| type.nil? || id.nil? }.uniq.group_by(&:first).each_with_object({}) do |(type, group), labels|
        klass = RecordNames.class_for(type)
        next unless klass

        base = klass.respond_to?(:with_deleted) ? klass.with_deleted : klass
        base.where(id: group.map(&:last)).find_each { |owner| labels[[type, owner.id]] = label_of(owner) }
      end
    end

    def label_of(owner)
      owner.try(:name).presence || owner.try(:investor_name).presence || RecordNames.words_for(owner)
    end

    # The show_deleted screen carrying the same filters: Ransack's q for the name, the shared filters as plain params
    def list_link(model, name_contains, filters)
      helpers = Rails.application.routes.url_helpers
      params = filters.slice(*SCREEN_FILTERS)
      params[:q] = { name_cont: name_contains } if name_contains.present?
      model == Folder ? helpers.show_deleted_folders_path(params) : helpers.show_deleted_documents_path(params)
    end
  end
end
