# Hard-deletes an entity and every row it owns, in plain SQL ordered by the schema's own foreign keys.
#
# Why not paranoia's really_destroy! (the cascade this replaces)
#   It walked Entity's `dependent: :destroy` associations in declaration order, firing every model
#   callback, and failed on any real firm: valuations went before the portfolio investments pointing
#   at them (a MySQL foreign key refused), KYCs before their commitments, the entity setting before the
#   KYC documents whose delete callback re-reads it. nuclear_destroy, the hand-ordered version, called
#   `interests.each` on nil. Rows here are deleted without callbacks: nothing to recompute, nothing
#   emailed, no job queued.
#
# What is deleted
#   1. owned rows — every row of every table with entity_id = the entity (soft-deleted ones too), and
#      the entity row itself
#   2. hanging rows — rows of tables without an entity_id that point at a row being deleted, through a
#      foreign key, a <thing>_id column or a polymorphic pair (rich text, taggings, versions,
#      users_roles of its users, sections of its portfolio reports…), to any depth
#   3. after the commit, the files of the deleted rows (Shrine *_data columns) and their search entries
#
# What stops it (nothing is deleted): a row of ANOTHER entity points at a row being deleted — the
# entity is an LP of another firm, its users have access somewhere else, it has child entities.
# The refusal lists them; those rows are another firm's data and are never touched. Two exceptions,
# about the entity's own users (USER_INBOX, OTHERS_HISTORY):
#   - their inbox and view log under another firm (notifications to them) is theirs: deleted with them
#   - another firm's audit trail naming them stays exactly as written, and does not block the delete
#   e.g. entity 1972: 7 audit rows and 13 notifications of other firms name its users — the 13
#   notifications go with the users, the 7 audit rows stay; neither refuses.
#
# Order: a table is emptied only after every table that references it (a portfolio investment
# before its valuation, a commitment before its KYC, everything before the entity row). A cycle
# (entities.root_folder_id <-> folders.entity_id) is broken by setting a nullable column to NULL first.
#
# Worked example — entity 2001 "Destroy Test Two", a demo clone of fund 40:
#   owned 1,892 rows in 36 tables, 150 files under fund_clone/2001/, GP login 427; it reuses 8 LP
#   entities and 22 LP logins. The purge deletes the 1,892 rows (portfolio_investments before
#   valuations…), the 150 files and user 427 with its role rows; the LP entities and logins belong to
#   other entities and stay. Dry run (execute: false): the same deletes inside a transaction that is
#   rolled back, so the report shows exactly what a real run does.
class EntityPurge
  # Another entity's rows point at what would be deleted
  class Refused < StandardError; end

  BATCH = 5_000
  # Framework bookkeeping, never entity data
  SKIP_TABLES = %w[schema_migrations ar_internal_metadata].freeze
  # A user's own inbox and view log, wherever the record sits: table => [type column or nil, user column].
  # Deleted with the entity's users even when the row belongs to another entity
  USER_INBOX = {
    "notifications" => %w[recipient_type recipient_id],
    "noticed_notifications" => %w[recipient_type recipient_id],
    "viewed_bies" => [nil, "user_id"]
  }.freeze
  # Another entity's history: a row naming one of this entity's users is left as written (its user id
  # no longer resolves) and is not a reason to refuse
  OTHERS_HISTORY = %w[audits versions].freeze

  Result = Struct.new(:executed, :deleted, :cleared, :refusals, :files, :file_errors, :index_errors, keyword_init: true) do
    def refused? = refusals.any?
  end

  def initialize(entity, execute: false, out: nil)
    @entity_id = entity.is_a?(Entity) ? entity.id : Integer(entity)
    @execute = execute
    @out = out
    # table => rows deleted (or that a dry run would delete)
    @deleted = Hash.new(0)
    # "table.column" => rows set to NULL to break a foreign-key cycle
    @cleared = Hash.new(0)
    # Shrine file entries of the deleted rows, deleted from storage after the commit
    @files = []
    # table => ids of deleted rows, for search indexes that cannot be cleared by entity_id
    @index_ids = Hash.new { |h, k| h[k] = [] }
  end

  # Purges (or, without execute, rehearses and rolls back). Returns a Result; a refusal deletes nothing.
  def run
    refusals = cross_references
    return finish(refusals: refusals) if refusals.any?

    # The order also decides which nullable columns must be cleared to break cycles (@clears)
    order = delete_order
    # requires_new: a savepoint, so a dry run rolls back even when the caller is inside a transaction
    ActiveRecord::Base.transaction(requires_new: true) do
      # Cycles first: the nullable columns that would otherwise block the order below
      @clears.each { |table, column| clear(table, column) }
      order.each { |table| delete_rows(table) }
      raise ActiveRecord::Rollback unless @execute
    end

    # Storage and search are not transactional: only once every open transaction has committed (at once
    # when there is none; never if the caller's transaction rolls back — the rows would come back)
    if @execute
      ActiveRecord.after_all_transactions_commit do
        delete_files
        clear_indexes
      end
    end
    finish(refusals: [])
  end

  # run, raising Refused instead of returning a refusal (Entity#really_destroy!)
  def run!
    result = run
    raise Refused, "Entity #{@entity_id} cannot be deleted:\n  #{result.refusals.join("\n  ")}" if result.refused?

    result
  end

  private

  def conn = ActiveRecord::Base.connection

  def q(name) = conn.quote_table_name(name)

  def log(msg) = @out&.puts(msg)

  # ---------------------------------------------------------------- schema

  def tables
    @tables ||= conn.tables.sort - SKIP_TABLES
  end

  def columns(table)
    @columns ||= {}
    @columns[table] ||= conn.columns(table)
  end

  def column_names(table) = columns(table).map(&:name)

  def nullable?(table, column) = columns(table).find { |c| c.name == column }&.null

  def foreign_keys(table)
    @foreign_keys ||= {}
    @foreign_keys[table] ||= conn.foreign_keys(table)
  end

  # What each reference column of a table points at:
  #   [:ref, column, target_table]     a foreign key, or the <thing>_id / *entity_id naming convention
  #   [:poly, id_column, type_column]  a polymorphic pair (<x>_type + <x>_id)
  def references(table)
    @references ||= {}
    @references[table] ||= begin
      names = column_names(table)
      fk_targets = foreign_keys(table).to_h { |fk| [fk.column, fk.to_table] }
      names.filter_map do |col|
        next unless col.end_with?("_id") && col != "id"

        type_col = col.sub(/_id\z/, "_type")
        if fk_targets[col] then [:ref, col, fk_targets[col]]
        elsif names.include?(type_col) then [:poly, col, type_col]
        # investor_entity_id, parent_entity_id, response_entity_id … all point at entities
        elsif col.end_with?("entity_id") then [:ref, col, "entities"]
        elsif tables.include?(target = col.delete_suffix("_id").pluralize) then [:ref, col, target]
        end
      end
    end
  end

  # The table a polymorphic type string lives in (STI subclasses resolve to their base table)
  def table_for_type(type)
    @type_tables ||= {}
    return @type_tables[type] if @type_tables.key?(type)

    @type_tables[type] = type.to_s.safe_constantize.then { |k| k.respond_to?(:table_name) ? k.table_name : nil }
  end

  # Type strings present in a polymorphic column (so a condition is built only for types it holds)
  def types_in(table, type_col)
    @types_in ||= {}
    @types_in[[table, type_col]] ||= conn.select_values("SELECT DISTINCT #{q(type_col)} FROM #{q(table)} WHERE #{q(type_col)} IS NOT NULL")
  end

  # ---------------------------------------------------------------- what is deleted

  # table => SQL condition selecting its rows to delete. Owned tables by entity_id; hanging tables by
  # their references into tables already chosen, repeated until nothing new joins (a section of a
  # report of a portfolio report hangs two levels down)
  def conditions
    @conditions ||= begin
      conds = { "entities" => "id = #{@entity_id}" }
      tables.each { |t| conds[t] = "entity_id = #{@entity_id}" if column_names(t).include?("entity_id") }
      # The entity's users' inbox and view log, under any entity
      users = "SELECT id FROM #{q('users')} WHERE entity_id = #{@entity_id}"
      USER_INBOX.each do |table, (type_col, user_col)|
        next unless tables.include?(table) && conds.key?(table)

        mine = "#{q(user_col)} IN (#{users})"
        mine = "(#{q(type_col)} = 'User' AND #{mine})" if type_col
        conds[table] = "(#{conds[table]}) OR #{mine}"
      end
      # Which hanging table depends on which chosen table (it must be emptied first)
      @hanging_deps = Hash.new { |h, k| h[k] = Set.new }
      hanging = tables.reject { |t| conds.key?(t) }
      loop do
        added = false
        hanging.each do |t|
          parts = hanging_parts(t, conds)
          next if parts.empty?

          new_cond = parts.map(&:first).uniq.join(" OR ")
          next if conds[t] == new_cond

          conds[t] = new_cond
          parts.each { |(_, target)| @hanging_deps[t] << target }
          added = true
        end
        break unless added
      end
      conds
    end
  end

  # [condition fragment, target table] for each reference of a hanging table into a chosen table
  def hanging_parts(table, conds)
    references(table).flat_map do |kind, col, other|
      if kind == :ref
        next [] unless conds.key?(other) && other != table

        [["#{q(col)} IN (SELECT id FROM #{q(other)} WHERE #{conds[other]})", other]]
      else
        types_in(table, other).filter_map do |type|
          target = table_for_type(type)
          next unless target && conds.key?(target) && target != table

          ["(#{q(other)} = #{conn.quote(type)} AND #{q(col)} IN (SELECT id FROM #{q(target)} WHERE #{conds[target]}))", target]
        end
      end
    end
  end

  def owned?(table) = column_names(table).include?("entity_id") || table == "entities"

  # ---------------------------------------------------------------- refusal

  # Rows of OTHER entities (an owned table's rows outside this entity) pointing at a row to delete.
  # Hanging tables never appear here: their rows that point at deleted rows are deleted with them.
  def cross_references
    conds = conditions
    tables.select { |t| owned?(t) }.flat_map do |table|
      # Rows this purge leaves in place (COALESCE: a NULL entity_id counts as outside)
      outside = "COALESCE((#{conds[table]}), 0) = 0"
      references(table).flat_map do |kind, col, other|
        next [] if col == "entity_id"

        targets = if kind == :ref
                    conds.key?(other) ? [[other, nil]] : []
                  else
                    types_in(table, other).filter_map { |type| (t = table_for_type(type)) && conds.key?(t) ? [t, type] : nil }
                  end
        # Another firm's audit trail naming the entity's users stays as written
        targets.reject! { |target, _| target == "users" && OTHERS_HISTORY.include?(table) }
        targets.filter_map do |target, type|
          poly = type ? " AND #{q(other)} = #{conn.quote(type)}" : ""
          n = conn.select_value("SELECT COUNT(*) FROM #{q(table)} WHERE #{outside}#{poly} AND " \
                                "#{q(col)} IN (SELECT id FROM #{q(target)} WHERE #{conds[target]})").to_i
          "#{table}.#{col}#{" (#{type})" if type}: #{n} rows of other entities point at #{target} rows of entity #{@entity_id}" if n.positive?
        end
      end
    end
  end

  # ---------------------------------------------------------------- order

  # Tables in deleting order: each after every table that references it. Edges come from the foreign
  # keys (a constraint MySQL enforces) and from the hanging conditions (which read their parents' rows).
  # A cycle is broken by a nullable foreign-key column, cleared before anything is deleted (@clears).
  def delete_order
    @delete_order ||= begin
      conds = conditions
      nodes = conds.keys.select { |t| t == "entities" || conn.select_value("SELECT 1 FROM #{q(t)} WHERE #{conds[t]} LIMIT 1") }.to_set
      # [referencing table, referenced table, column or nil] — the referencing one goes first
      edges = []
      nodes.each do |t|
        foreign_keys(t).each { |fk| edges << [t, fk.to_table, fk.column] if nodes.include?(fk.to_table) }
        @hanging_deps[t].each { |target| edges << [t, target, nil] if nodes.include?(target) && target != t }
      end
      @clears = []
      # Self references (funds.master_fund_id…): rows of one table go in batches, so clear them first
      edges.select { |from, to, col| from == to && col }.each { |from, _, col| @clears << [from, col] }
      edges.reject! { |from, to, _| from == to }
      kahn(nodes, edges)
    end
  end

  def kahn(nodes, edges)
    order = []
    remaining = nodes.dup
    until remaining.empty?
      # A table nobody left references can go now
      ready = remaining.reject { |t| edges.any? { |from, to, _| to == t && remaining.include?(from) } }
      if ready.empty?
        # Cycle: drop one nullable foreign-key edge among the remaining tables, clearing that column first
        edge = edges.find { |from, to, col| col && remaining.include?(from) && remaining.include?(to) && nullable?(from, col) }
        raise Refused, "foreign-key cycle among #{remaining.to_a.sort.join(', ')} with no nullable column to break it" unless edge

        @clears << [edge[0], edge[2]]
        edges.delete(edge)
        next
      end
      ready.sort.each { |t| order << t }
      remaining -= ready
    end
    order
  end

  # ---------------------------------------------------------------- deleting

  def clear(table, column)
    n = conn.update("UPDATE #{q(table)} SET #{q(column)} = NULL WHERE (#{conditions[table]}) AND #{q(column)} IS NOT NULL")
    @cleared["#{table}.#{column}"] += n
  end

  # Deletes in batches of ids (the rows deleted leave the condition, so the next SELECT finds the next
  # batch); a table without an id column goes in one statement
  def delete_rows(table)
    cond = conditions[table]
    unless column_names(table).include?("id")
      @deleted[table] += conn.delete("DELETE FROM #{q(table)} WHERE #{cond}")
      return
    end

    file_cols = column_names(table).select { |c| c.end_with?("_data") }
    keep_ids = index_by_ids?(table)
    loop do
      ids = conn.select_values("SELECT id FROM #{q(table)} WHERE #{cond} LIMIT #{BATCH}")
      break if ids.empty?

      list = ids.map(&:to_i).join(",")
      collect_files(table, file_cols, list) if file_cols.any?
      @index_ids[table].concat(ids.map(&:to_i)) if keep_ids
      @deleted[table] += conn.delete("DELETE FROM #{q(table)} WHERE id IN (#{list})")
    end
  end

  # Shrine attachments of the rows about to go: { "id" => key, "storage" => …, "derivatives" => {…} }
  def collect_files(table, file_cols, list)
    conn.select_rows("SELECT #{file_cols.map { |c| q(c) }.join(', ')} FROM #{q(table)} WHERE id IN (#{list})").flatten.each do |raw|
      data = parse_file(raw)
      next unless data

      @files << data.slice("id", "storage")
      (data["derivatives"] || {}).each_value { |d| @files << d.slice("id", "storage") if d.is_a?(Hash) && d["id"] && d["storage"] }
    end
  end

  def parse_file(raw)
    data = raw.is_a?(String) && raw.start_with?("{") ? JSON.parse(raw) : nil
    data.is_a?(Hash) && data["id"] && data["storage"] ? data : nil
  rescue JSON::ParserError
    nil
  end

  # ---------------------------------------------------------------- after the commit

  def delete_files
    @file_errors = []
    @files.uniq.each do |entry|
      Shrine.uploaded_file(entry).delete
    rescue StandardError => e
      @file_errors << "#{entry['id']} (#{e.class})"
    end
  end

  # The search index of a table's model, if it has one
  def index_for(table)
    @indexes ||= {}
    return @indexes[table] if @indexes.key?(table)

    model = table.classify.safe_constantize
    @indexes[table] = model && "#{model.name}Index".safe_constantize
  end

  # An index without an entity_id field is cleared by id (import of ids that no longer exist removes them)
  def index_by_ids?(table)
    index = index_for(table)
    index.respond_to?(:import) && !index_has_entity_id?(index)
  end

  def index_has_entity_id?(index)
    index.root.children.any? { |f| f.name.to_sym == :entity_id }
  rescue StandardError
    false
  end

  def clear_indexes
    @index_errors = []
    @deleted.each_key do |table|
      index = index_for(table)
      next unless index.respond_to?(:import)

      if index_has_entity_id?(index)
        index.query(term: { entity_id: @entity_id }).delete_all
      else
        @index_ids[table].each_slice(1_000) { |ids| index.import(ids) }
      end
    rescue StandardError => e
      @index_errors << "#{table} (#{e.class}: #{e.message.truncate(100)})"
    end
  end

  # ---------------------------------------------------------------- report

  def finish(refusals:)
    result = Result.new(executed: @execute && refusals.empty?, deleted: @deleted.reject { |_, n| n.zero? }, cleared: @cleared,
                        refusals: refusals, files: @files.uniq.size, file_errors: @file_errors || [], index_errors: @index_errors || [])
    report(result) if @out
    result
  end

  def report(result)
    if result.refused?
      log "Entity #{@entity_id} was NOT deleted — rows of other entities point at it:\n  #{result.refusals.join("\n  ")}"
      return
    end

    log "#{'table'.ljust(45)} #{'rows'.rjust(9)}"
    result.deleted.sort.each { |t, n| log format("%-45s %9d", t, n) }
    log "cleared to break foreign-key cycles: #{result.cleared.map { |k, v| "#{k}=#{v}" }.join(', ')}" if result.cleared.any?
    log "files: #{result.files}#{' (deleted)' if result.executed}"
    log "FILES NOT DELETED:\n  #{result.file_errors.first(20).join("\n  ")}" if result.file_errors.any?
    log "SEARCH INDEXES NOT CLEARED: #{result.index_errors.join(', ')}" if result.index_errors.any?
    log(result.executed ? "\nDone: entity #{@entity_id} deleted." : "\nDry run — rolled back. Re-run with EXECUTE=1 to delete.")
  end
end
