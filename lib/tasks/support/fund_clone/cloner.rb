# Copies one fund, and everything that hangs off it, from entity A into entity B. Rules: plan.rb.
#
# How it works (pull model)
#   1. The fund row is copied first, then every row of every table with fund_id = source fund.
#   2. Each foreign key on a row being copied is resolved on the spot: a row already copied maps to
#      its new id; a row not yet copied (an investor, a KYC, a folder, a call) is copied right then,
#      or reused when B already holds the same thing (Plan::LAZY reuse_by). So no hand-written table
#      order is needed.
#   3. A reference that loops back to a row still being copied (fund.document_folder_id ->
#      folder.owner_id -> fund) is inserted as NULL and fixed up once everything is in.
#   4. Children of every CREATED row are pulled until nothing new appears: plain-FK children
#      (Plan::CHILD) and polymorphic ones (Plan::POLY_CHILD: folders, documents, access rights…).
#   5. The isolation check (nothing copied points at A) runs inside the same transaction; a problem
#      rolls it all back. The schema guard (every column classified) runs before anything is copied.
#
# Rows go in through raw INSERTs built from raw SELECT values: no model is instantiated, so no
# callback fires — no email, notification, job, audit or derived account entry. JSON and serialized
# columns round-trip byte for byte. Without EXECUTE=1 the whole run is rolled back at the end (and
# files are not copied), so a dry run reports exactly what a real run would do. Files are copied as
# rows go in, outside the transaction: a run rolled back by the isolation check leaves its copies
# under fund_clone/<target entity>/ in storage (unreferenced, harmless).

module FundClone
  # A stop the operator can act on; the rake task shows its message without a stack trace
  class Error < StandardError; end

  class Cloner
    BATCH = 1_000

    # Raised while building a row that cannot exist without a parent the clone does not copy
    class DropRow < StandardError; end

    attr_reader :source_fund_id, :new_fund_id, :source_entity_id, :target_entity_id, :as_user_id,
                :created, :created_old, :map, :execute

    # new_entity: create the target entity (named entity_name) instead of using target_entity_id.
    # new_user: create a company admin (user_email, user_name) in the target; it stands in for the
    # source's GP users unless as_user_id says otherwise.
    def initialize(fund_id:, target_entity_id: nil, as_user_id: nil, name: nil, execute: false, out: $stdout,
                   new_entity: false, entity_name: nil, new_user: false, user_email: nil, user_name: nil)
      # Ids arrive as ENV strings: a non-number is an operator error, not a bug
      @source_fund_id = id_arg("FUND_ID", fund_id)
      @target_entity_id = target_entity_id.presence && id_arg("TARGET_ENTITY_ID", target_entity_id)
      @as_user_id = as_user_id.presence && id_arg("AS_USER_ID", as_user_id)
      @new_name = name.presence
      @execute = execute
      @out = out
      @new_entity = new_entity
      @entity_name = entity_name.to_s.strip.presence
      @new_user = new_user
      @user_email = user_email.to_s.strip.downcase.presence
      @user_name = user_name.to_s.strip.presence

      # old id -> new id, per table (also holds reused rows)
      @map = Hash.new { |h, t| h[t] = {} }
      # new ids / old ids of the rows this run INSERTED, per table (children are pulled for these only)
      @created = Hash.new { |h, t| h[t] = [] }
      @created_old = Hash.new { |h, t| h[t] = [] }
      @reused = Hash.new(0)
      # rows currently being copied — a reference back to one of them is deferred
      @in_progress = Set.new
      # [table, old_id] of rows decided not to copy — never retried
      @dropped_rows = Set.new
      # [table, new_id, column, target_table, old_value] for references inserted as NULL
      @fixups = []
      # "table.column" => count of references that pointed outside the clone and were cleared
      @cleared = Hash.new(0)
      # "table.column (how)" => count of stale references repaired from a reliable sibling column
      @repaired = Hash.new(0)
      # reason => count of source rows deliberately not copied
      @dropped = Hash.new(0)
      @files = 0
      @file_errors = []
    end

    def conn = ActiveRecord::Base.connection

    # ---------------------------------------------------------------- entry point

    def run
      # Search indexing for the entity / user this run may create: bypassed in a dry run (nothing
      # rolled back may reach Elasticsearch), batched until the transaction commits in a real one
      ActiveRecord::Base.connected_to(role: :writing) { Chewy.strategy(execute ? :atomic : :bypass) { run_clone } }
    end

    def run_clone
      # Validate the inputs and the plan before touching anything
      check_arguments
      check_source
      guard = SchemaGuard.new(copyable_tables).problems
      abort_with("Unclassified columns — add them to lib/tasks/support/fund_clone/plan.rb:", guard) if guard.any?

      problems = []
      ActiveRecord::Base.transaction do
        # 0. the target entity and its GP login — created here when asked, so a dry run or a failed
        # check rolls them back with everything else
        prepare_target
        # 1-2. the fund, then every row of every fund-scoped table (references pulled on demand)
        copy_fund
        fund_tables.each { |t| copy_fund_table(t) }
        # 3-4. children of everything created, and deferred references (which may copy more rows,
        # e.g. folders, whose own children then need pulling) — until neither adds anything
        loop do
          pull_children
          break if @fixups.empty?

          apply_fixups
        end
        refresh_counters

        # 5. nothing copied may point at A
        problems = IsolationCheck.new(self).problems
        raise ActiveRecord::Rollback if problems.any? || !execute
      end

      report(problems)
      reindex if execute && problems.empty?
    end

    # ---------------------------------------------------------------- setup

    # Which target / user flags go together — before anything is read or written
    def check_arguments
      if @new_entity
        abort_with("NEW_ENTITY=true needs ENTITY_NAME=") unless @entity_name
        abort_with("Pass either NEW_ENTITY=true or TARGET_ENTITY_ID=, not both") if target_entity_id
        abort_with("NEW_ENTITY=true needs NEW_USER=true: a new entity has no GP login yet") unless @new_user
        abort_with("An entity named #{@entity_name.inspect} already exists") if Entity.exists?(name: @entity_name)
      else
        abort_with("TARGET_ENTITY_ID= is required (or NEW_ENTITY=true ENTITY_NAME=...)") unless target_entity_id
      end

      return unless @new_user

      abort_with("NEW_USER=true needs USER_EMAIL=") unless @user_email
      abort_with("USER_EMAIL=#{@user_email} is not an email address") unless @user_email.match?(URI::MailTo::EMAIL_REGEXP)
      abort_with("A user with email #{@user_email} already exists — pass AS_USER_ID= instead") if
        User.unscoped.exists?(email: @user_email)
    end

    def check_source
      # The source fund: live row only (not a snapshot, not deleted)
      fund = row_for("funds", source_fund_id)
      abort_with("Fund #{source_fund_id} not found") unless fund && fund["snapshot_date"].nil? && fund["deleted_at"].nil?
      @source_entity_id = fund["entity_id"].to_i
      @source_entity = Entity.find(source_entity_id)
      @source_fund_name = fund["name"]
      @source_fund_path = conn.select_value("SELECT full_path FROM folders WHERE id = #{fund['document_folder_id'].to_i}")
      abort_with("TARGET_ENTITY_ID is the fund's own entity") if source_entity_id == target_entity_id

      # Every GP user of A becomes U on the copy
      @a_user_ids = User.unscoped.where(entity_id: source_entity_id).pluck(:id).to_set
    end

    # Create (or load) the target entity and the GP user standing in for A's users, then check them
    def prepare_target
      @target = @new_entity ? create_entity : (Entity.find_by(id: target_entity_id) || abort_with("Entity #{target_entity_id} not found"))
      @target_entity_id = @target.id
      @created_user = create_user if @new_user
      @as_user_id ||= @created_user&.id || User.where(entity_id: target_entity_id).order(:id).pick(:id)
      abort_with("Entity #{target_entity_id} has no users — create its GP login first") unless @as_user_id
      abort_with("AS_USER_ID #{@as_user_id} is not a user of entity #{target_entity_id}") unless
        User.exists?(id: @as_user_id, entity_id: target_entity_id)

      # Two funds of one entity with one name would share a folder path (/Funds/<name>)
      @fund_name = @new_name || @source_fund_name
      clash = conn.select_value(<<~SQL.squish)
        SELECT id FROM funds WHERE entity_id = #{target_entity_id} AND name = #{conn.quote(@fund_name)}
        AND deleted_at IS NULL AND snapshot_date IS NULL
      SQL
      abort_with("Entity #{target_entity_id} already has a fund named #{@fund_name.inspect} — pass NAME=") if clash

      log "Cloning fund #{source_fund_id} #{@source_fund_name.inspect} (entity #{source_entity_id}) " \
          "-> entity #{target_entity_id} #{@target.name.inspect} as #{@fund_name.inspect}, GP user #{@as_user_id}" \
          "#{'  [DRY RUN — rolled back at the end]' unless execute}"
      # Module switches are the target's own configuration and are not copied — but a module the source
      # uses and the target lacks hides those cloned screens (e.g. no enable_fund_ledger: ledger pages
      # redirect), so name them
      missing = @source_entity.permissions.to_a - @target.permissions.to_a
      if missing.any?
        log "  warning: entity #{target_entity_id} lacks modules the source entity has, so their screens stay hidden " \
            "until switched on: #{missing.join(', ')}"
      end
    end

    # A new fund-manager entity for the prospect, through the model (SetupCompany builds its root folder
    # and default journey templates). It gets the source entity's currency, units and module switches,
    # so every cloned screen shows.
    def create_entity
      entity = Entity.create!(name: @entity_name, entity_type: "Investment Fund", primary_email: @user_email,
                              currency: @source_entity.currency, units: @source_entity.units)
      @source_entity.permissions.to_a.each { |flag| entity.permissions.set(flag) }
      entity.save!(validate: false)
      entity.reload
    end

    # A company admin of the target with a random password (printed once in the report)
    def create_user
      first, last = (@user_name || @user_email.split("@").first.tr("._-", " ").titleize).split(" ", 2)
      @user_password = SecureRandom.alphanumeric(16)
      user = User.create!(entity: @target, email: @user_email, password: @user_password, first_name: first,
                          last_name: last.presence || "Admin", accept_terms: true, permissions: User.permissions.keys)
      user.add_role(:company_admin)
      user
    end

    # Tables with a fund_id column, minus the ones Plan says not to copy
    def fund_tables
      @fund_tables ||= conn.tables.sort.select do |t|
        t != "funds" && !t.match?(Plan::SKIP_FUND_TABLE_PATTERN) && columns(t).any? { |c| c.name == "fund_id" }
      end - Plan::SKIP_FUND_TABLES.keys
    end

    def copyable_tables
      @copyable_tables ||= (["funds"] + fund_tables + Plan::LAZY.keys + Plan::CHILD.keys + Plan::POLY_CHILD.keys).uniq
    end

    def copyable?(table) = copyable_tables.include?(table)

    def columns(table)
      @columns ||= {}
      @columns[table] ||= conn.columns(table)
    end

    def column_names(table) = columns(table).map(&:name)

    # Virtual (generated) columns cannot be inserted into
    def insert_columns(table)
      @insert_columns ||= {}
      @insert_columns[table] ||= columns(table).reject { |c| c.respond_to?(:virtual?) && c.virtual? }
    end

    def rule(table, column)
      @rules ||= {}
      @rules[[table, column]] ||= Plan.rule_for(table, column, column_names(table), copyable_tables) ||
                                  raise("unclassified column #{table}.#{column}")
    end

    # ---------------------------------------------------------------- copying

    def copy_fund
      @new_fund_id = copy_row("funds", row_for("funds", source_fund_id))
    end

    # Every live row of one fund-scoped table, in keyset batches (only BATCH rows in memory at a time)
    def copy_fund_table(table)
      each_row(table, "fund_id = #{source_fund_id}") do |row|
        # Already copied because an earlier row referenced it
        copy_row(table, row) unless map[table].key?(row["id"].to_i)
      end
    end

    # Pull Plan::CHILD and Plan::POLY_CHILD rows of every created row; repeat until a pass adds nothing
    # (a document owned by an approval owned by a call needs two passes)
    def pull_children
      cursors = Hash.new(0)
      poly_types = poly_types_present
      loop do
        before = created.values.sum(&:size)

        # Plain foreign key children: kyc_data of new KYCs, investor_accesses of new investors…
        Plan::CHILD.each do |table, fk|
          parent = rule(table, fk).last
          pull_new_parents(cursors, [table, parent], parent) do |old_ids|
            each_row(table, "#{q(fk)} IN (#{old_ids.join(',')})") { |row| copy_row(table, row) unless map[table].key?(row["id"].to_i) }
          end
        end

        # Polymorphic children: folders / documents / access rights … owned by a created row
        Plan::POLY_CHILD.each do |table, (type_col, id_col)|
          # .keys snapshots the list: copying below adds tables to created_old mid-loop
          created_old.keys.each do |parent| # rubocop:disable Style/HashEachMethods
            type = model_name_for(parent)
            next unless poly_types[table].include?(type)

            pull_new_parents(cursors, [table, parent], parent) do |old_ids|
              where = "#{q(type_col)} = #{conn.quote(type)} AND #{q(id_col)} IN (#{old_ids.join(',')})"
              where += " AND entity_id = #{source_entity_id}" if column_names(table).include?("entity_id")
              each_row(table, where) { |row| copy_row(table, row) unless map[table].key?(row["id"].to_i) }
            end
          end
        end

        break if created.values.sum(&:size) == before
      end
    end

    # Yields the parent old ids not yet processed for this child table, in slices
    def pull_new_parents(cursors, key, parent, &)
      fresh = created_old[parent][cursors[key]..] || []
      cursors[key] = created_old[parent].size
      fresh.each_slice(BATCH, &)
    end

    # Which owner types each polymorphic child table holds for A — so we never query a type it cannot hold
    def poly_types_present
      Plan::POLY_CHILD.to_h do |table, (type_col, _)|
        where = column_names(table).include?("entity_id") ? "WHERE entity_id = #{source_entity_id}" : ""
        [table, conn.select_values("SELECT DISTINCT #{q(type_col)} FROM #{q(table)} #{where}").compact.to_set]
      end
    end

    # Copy one source row into B (or reuse B's equivalent). Returns the new id.
    def copy_row(table, row)
      old_id = row["id"].to_i
      return map[table][old_id] if map[table].key?(old_id)

      # The root folder "/" is never copied: it is B's own root
      if table == "folders" && row["ancestry"].blank?
        abort_with("Entity #{target_entity_id} has no root folder") unless @target.root_folder_id
        return map[table][old_id] = @target.root_folder_id
      end

      @in_progress << [table, old_id]
      begin
        attrs, deferred, drop = build_attrs(table, row)
      rescue DropRow => e
        drop = e.message
      end

      # A row whose reason to exist is A-only (an investor access of A's own staff) is not copied
      if drop
        @in_progress.delete([table, old_id])
        @dropped["#{table}: #{drop}"] += 1
        @dropped_rows << [table, old_id]
        return nil
      end

      # NAME= renames /Funds/<old>/… to /Funds/<new>/… — before the reuse lookup, or a renamed clone's
      # owner-less folders (…/Commitments) would match the first clone's folders at the old path
      rename_fund_folder(row, attrs) if table == "folders" && @new_name

      # Reuse B's equivalent (an investor of the same LP entity, a form type of the same name…),
      # unless part of the natural key is still unknown because it was deferred
      if (existing = find_reusable(table, attrs, deferred))
        @in_progress.delete([table, old_id])
        @reused[table] += 1
        return map[table][old_id] = existing
      end

      # Table-specific adjustments (renames, unique names), then copy attached files
      adjust(table, row, attrs)
      copy_files(table, attrs)

      new_id = insert(table, attrs)
      map[table][old_id] = new_id
      created[table] << new_id
      created_old[table] << old_id
      @in_progress.delete([table, old_id])
      deferred.each { |(column, target, old_value)| @fixups << [table, new_id, column, target, old_value] }
      new_id
    end

    # Apply every column rule to one source row. Returns [attrs, deferred columns, drop reason or nil].
    def build_attrs(table, row)
      attrs = {}
      deferred = []
      drop = nil

      insert_columns(table).each do |col|
        name = col.name
        value = row[name]
        r = rule(table, name)

        case r
        when :new_id then next
        when :keep then attrs[name] = value
        when :null then attrs[name] = nil
        when :target_entity then attrs[name] = target_entity_id
        when :entity then attrs[name] = value.to_i == source_entity_id ? target_entity_id : value
        when :slug then attrs[name] = value && "#{value}-#{SecureRandom.alphanumeric(6).downcase}"
        when :user then attrs[name] = map_user(value)
        when :lp_user
          # An LP login is shared demo data and kept; A's own staff never get LP access in B
          drop = "#{name} is a user of the source entity" if value && @a_user_ids.include?(value.to_i)
          attrs[name] = value
        when Proc then attrs[name] = r.call(value, self)
        when Array
          kind, arg = r
          attrs[name] = if kind == :ref
                          resolve_into(table, name, arg, value, deferred, col, row)
                        else # :poly — arg is the type column
                          resolve_poly(table, name, row[arg], value, deferred, col)
                        end
        end
      end

      [attrs, deferred, drop]
    end

    # The new id for a reference, copying the referenced row now if needed. Cycles are deferred.
    def resolve_into(table, column, target, old_value, deferred, col, row = nil)
      return nil if old_value.nil?

      # Folders are reached through their owners (POLY_CHILD) or at fixup time, never eagerly from
      # another table: copying one mid-way through its owner could loop back through an ancestor,
      # and an ancestry string cannot hold a deferred id
      if target == "folders" && table != "folders" && col.null
        deferred << [column, target, old_value.to_i]
        return nil
      end

      result = resolve(target, old_value)
      if result == :defer
        abort_with("#{table}.#{column} is NOT NULL but refers back to a row still being copied") unless col.null

        deferred << [column, target, old_value.to_i]
        return nil
      end

      # Pointed outside the clone. An investor_id next to a commitment / remittance is a stale
      # denormalised copy (legacy rows carry another entity's investor): the parent's investor is the
      # right value, so use it and report the repair
      if result.nil? && (repaired = investor_from_parent(column, row))
        @repaired["#{table}.#{column} (taken from the row's commitment or remittance)"] += 1
        return repaired
      end

      if result.nil? && !col.null
        # A required parent in another fund of the same entity (a scenario row filed under this fund
        # but belonging to another fund's scenario): the row belongs to that fund — not copied
        parent = row_for(target, old_value)
        raise DropRow, "#{column} belongs to another fund" if parent && parent["entity_id"].to_i == source_entity_id

        abort_with("#{table} row #{row && row['id']}: #{column}=#{old_value} points at a #{target} row outside the " \
                   "source entity, and the column cannot be empty — fix the source row or classify the column in plan.rb")
      end

      # Pointed outside the clone (another fund, a deleted row): cleared and counted
      @cleared["#{table}.#{column}"] += 1 if result.nil?
      result
    end

    # The (new) investor of the row's own commitment or remittance, for a stale investor_id
    def investor_from_parent(column, row)
      return nil unless column == "investor_id" && row

      parent_table, parent_col = { "capital_commitments" => "capital_commitment_id",
                                   "capital_remittances" => "capital_remittance_id" }.find { |_, c| row[c] }
      return nil unless parent_table

      new_parent = resolve(parent_table, row[parent_col])
      return nil unless new_parent.is_a?(Integer)

      conn.select_value("SELECT investor_id FROM #{parent_table} WHERE id = #{new_parent}")&.to_i
    end

    def resolve_poly(table, column, type, old_value, deferred, col)
      return nil if old_value.nil? || type.blank?

      case type
      when "Entity" then old_value.to_i == source_entity_id ? target_entity_id : old_value
      when "User" then map_user(old_value)
      else
        target = table_for_type(type)
        unless target && copyable?(target)
          # An owner type the clone never copies (e.g. a Deal): the reference is cleared
          @cleared["#{table}.#{column} (#{type})"] += 1
          return nil
        end

        resolve_into(table, column, target, old_value, deferred, col)
      end
    end

    # new id | nil (outside the clone) | :defer (row is mid-copy)
    def resolve(target, old_value)
      old_id = old_value.to_i
      return map[target][old_id] if map[target].key?(old_id)
      return :defer if @in_progress.include?([target, old_id])
      return nil if @dropped_rows.include?([target, old_id])

      row = row_for(target, old_id)
      return nil unless row && in_scope?(target, row)

      copy_row(target, row)
    end

    # Whether a referenced row belongs to the clone: fund rows of THIS fund only; other copyable rows
    # only when they belong to A (never another entity's rows)
    def in_scope?(table, row)
      return row["id"].to_i == source_fund_id if table == "funds"
      return row["fund_id"].to_i == source_fund_id if row.key?("fund_id") && !row["fund_id"].nil?
      return row["entity_id"].to_i == source_entity_id if row.key?("entity_id")

      false
    end

    # B's row equivalent to A's row old_id (same values in `keys`), or nil — for entity configuration
    # the clone does not copy (journey templates)
    def match_in_target(table, old_id, keys)
      return nil if old_id.nil?

      src = row_for(table, old_id) or return nil
      conds = keys.map { |k| src[k].nil? ? "#{q(k)} IS NULL" : "#{q(k)} = #{conn.quote(src[k])}" }
      conn.select_value("SELECT id FROM #{q(table)} WHERE entity_id = #{target_entity_id} AND #{conds.join(' AND ')} LIMIT 1")&.to_i
    end

    def map_user(value)
      return nil if value.nil?

      @a_user_ids.include?(value.to_i) ? as_user_id : value
    end

    # B's existing row with the same natural key (Plan::LAZY reuse_by), if any
    def find_reusable(table, attrs, deferred)
      keys = Plan::LAZY.dig(table, :reuse_by)
      return nil if keys.blank? || deferred.any? { |(c, _, _)| keys.include?(c) }

      conds = keys.map { |k| attrs[k].nil? ? "#{q(k)} IS NULL" : "#{q(k)} = #{conn.quote(attrs[k])}" }
      conds << "entity_id = #{target_entity_id}"
      conds << "deleted_at IS NULL" if column_names(table).include?("deleted_at")
      conn.select_value("SELECT id FROM #{q(table)} WHERE #{conds.join(' AND ')} ORDER BY id LIMIT 1")&.to_i
    end

    # Renames and unique-name handling for specific tables
    def adjust(table, row, attrs)
      case table
      when "funds"
        attrs["name"] = @fund_name
      when "folders"
        # Rebuild the ancestry string from the new ids of the ancestors (copied or matched in B)
        attrs["ancestry"] = row["ancestry"].split("/").map { |id| resolve("folders", id) }.join("/")
      when "investors"
        # investors(investor_name, entity_id) is unique: a different LP of B already has this name
        taken = conn.select_value("SELECT id FROM investors WHERE entity_id = #{target_entity_id} AND " \
                                  "investor_name = #{conn.quote(attrs['investor_name'])}")
        abort_with("Entity #{target_entity_id} already has a different investor named #{attrs['investor_name'].inspect}") if taken
      when "allocation_run_templates"
        # allocation_run_templates(entity_id, name) is unique: suffix the fund name on a clash
        taken = conn.select_value("SELECT id FROM allocation_run_templates WHERE entity_id = #{target_entity_id} " \
                                  "AND name = #{conn.quote(attrs['name'])}")
        attrs["name"] = "#{attrs['name']} (#{@fund_name})" if taken
      end
    end

    # /Funds/<old name>/… becomes /Funds/<new name>/… when NAME= renames the fund
    def rename_fund_folder(row, attrs)
      return if @source_fund_path.blank?

      path = row["full_path"].to_s
      return unless path == @source_fund_path || path.start_with?("#{@source_fund_path}/")

      new_path = "#{File.dirname(@source_fund_path)}/#{@fund_name}".sub(%r{\A//}, "/")
      attrs["full_path"] = new_path + path.delete_prefix(@source_fund_path)
      attrs["name"] = @fund_name if path == @source_fund_path
    end

    # Shrine attachments (`*_data` JSON with id + storage) get their own copy of the file, so
    # deleting a demo document can never delete the source's file
    def copy_files(table, attrs)
      attrs.each_key.select { |k| k.end_with?("_data") }.each do |k|
        data = begin
          (JSON.parse(attrs[k]) if attrs[k].is_a?(String) && attrs[k].start_with?("{"))
        rescue StandardError
          nil
        end
        next unless data.is_a?(Hash) && data["id"] && data["storage"]

        data = copy_file(table, data)
        data["derivatives"] = data["derivatives"].transform_values { |d| d.is_a?(Hash) && d["id"] ? copy_file(table, d) : d } if data["derivatives"].is_a?(Hash)
        attrs[k] = data.to_json
      end
    end

    def copy_file(table, entry)
      new_key = "fund_clone/#{target_entity_id}/#{SecureRandom.hex(8)}/#{File.basename(entry['id'])}"
      @files += 1
      return entry.merge("id" => new_key) unless execute

      source = Shrine.uploaded_file(entry)
      dest = Shrine.storages.fetch(entry["storage"].to_sym)
      # S3 -> S3 is a server-side copy; any other storage streams the bytes
      if defined?(Shrine::Storage::S3) && source.storage.is_a?(Shrine::Storage::S3)
        dest.upload(source, new_key)
      else
        source.open { |io| dest.upload(io, new_key) }
      end
      entry.merge("id" => new_key)
    rescue StandardError => e
      # A missing source file leaves the copy pointing at a key that does not exist; reported at the end
      @file_errors << "#{table}: #{entry['id']} (#{e.class})"
      entry.merge("id" => new_key)
    end

    # ---------------------------------------------------------------- finishing

    # References inserted as NULL (a cycle, or a folder): resolve them now that nothing is mid-copy.
    # Resolving may copy more rows (a folder and its ancestors), which may queue more fixups.
    def apply_fixups
      until @fixups.empty?
        table, new_id, column, target, old_value = @fixups.shift
        new_value = map[target][old_value] || resolve(target, old_value)
        next @cleared["#{table}.#{column}"] += 1 unless new_value.is_a?(Integer)

        conn.update("UPDATE #{q(table)} SET #{q(column)} = #{new_value} WHERE id = #{new_id.to_i}")
      end
    end

    # counter_culture keeps entities.investors_count; raw inserts skipped it
    def refresh_counters
      return if created["investors"].empty?

      conn.update(<<~SQL.squish)
        UPDATE entities SET investors_count =
          (SELECT COUNT(*) FROM investors WHERE entity_id = #{target_entity_id} AND deleted_at IS NULL)
        WHERE id = #{target_entity_id}
      SQL
    end

    # Search indexes for the new rows (raw inserts did not trigger Chewy)
    def reindex
      created.each do |table, ids|
        model = model_class_for(table)
        index = model && "#{model.name}Index".safe_constantize
        next unless index.respond_to?(:import)

        ids.each_slice(BATCH) { |slice| index.import(slice) }
      rescue StandardError => e
        log "  warning: could not reindex #{table} (#{e.class}: #{e.message.truncate(120)}) — run its Chewy reset later"
      end
    end

    def report(problems)
      log ""
      log "#{'table'.ljust(45)} #{'created'.rjust(8)} #{'reused'.rjust(8)}"
      (created.keys | @reused.keys).sort.each do |t|
        log format("%-45s %8d %8d", t, created[t].size, @reused[t])
      end
      log "files copied: #{@files}#{' (not copied in a dry run)' unless execute}"
      log "references cleared (pointed outside the fund): #{@cleared.sort.map { |k, v| "#{k}=#{v}" }.join(', ')}" if @cleared.any?
      log "references repaired: #{@repaired.map { |k, v| "#{k}=#{v}" }.join(', ')}" if @repaired.any?
      log "rows not copied: #{@dropped.map { |k, v| "#{k}=#{v}" }.join(', ')}" if @dropped.any?
      log "FILES THAT COULD NOT BE COPIED:\n  #{@file_errors.join("\n  ")}" if @file_errors.any?

      if problems.any?
        log "\nPROBLEMS — nothing was saved:\n  #{problems.join("\n  ")}"
        log "(files already copied are left unreferenced under fund_clone/#{target_entity_id}/)" if execute && @files.positive?
      elsif execute
        log "\nDone: new fund id #{new_fund_id} in entity #{target_entity_id}."
        log "New entity #{target_entity_id} #{@target.name.inspect}" if @new_entity
        log "Login: #{@user_email} / #{@user_password}  (company admin — shown only now)" if @created_user
      else
        made = [("the new entity" if @new_entity), ("the new user" if @new_user)].compact
        log "\nDry run OK — rolled back#{" (#{made.join(' and ')} too)" if made.any?}. Re-run with EXECUTE=1 to create it."
      end
    end

    # ---------------------------------------------------------------- helpers

    def row_for(table, id)
      conn.select_one("SELECT * FROM #{q(table)} WHERE id = #{id.to_i} LIMIT 1")
    end

    # Live rows only (not soft-deleted, not snapshots), keyset-batched by id
    def each_row(table, where, &)
      names = column_names(table)
      where = "(#{where})"
      where += " AND deleted_at IS NULL" if names.include?("deleted_at")
      where += " AND snapshot_date IS NULL" if names.include?("snapshot_date")
      last = 0
      loop do
        rows = conn.select_all("SELECT * FROM #{q(table)} WHERE #{where} AND id > #{last} ORDER BY id LIMIT #{BATCH}").to_a
        break if rows.empty?

        rows.each(&)
        last = rows.last["id"].to_i
      end
    end

    def insert(table, attrs)
      cols = attrs.keys.map { |c| q(c) }.join(", ")
      vals = attrs.values.map { |v| conn.quote(v) }.join(", ")
      conn.insert("INSERT INTO #{q(table)} (#{cols}) VALUES (#{vals})", "FundClone").to_i
    end

    def q(name) = conn.quote_column_name(name)

    def model_class_for(table)
      @model_classes ||= {}
      return @model_classes[table] if @model_classes.key?(table)

      @model_classes[table] = table.classify.safe_constantize
    end

    # The polymorphic type string Rails stores for rows of a table (the base class name)
    def model_name_for(table)
      model_class_for(table)&.base_class&.name || table.classify
    end

    def table_for_type(type)
      @type_tables ||= {}
      @type_tables[type] ||= type.safe_constantize&.table_name
    end

    def log(msg) = @out.puts(msg)

    def id_arg(name, value)
      Integer(value)
    rescue ArgumentError, TypeError
      abort_with("#{name} must be a number (got #{value.inspect})")
    end

    # An operator-facing stop (bad input, a source-data problem): the rake task prints the message
    def abort_with(msg, details = [])
      raise FundClone::Error, ([msg] + details.map { |d| "  #{d}" }).join("\n")
    end
  end
end
