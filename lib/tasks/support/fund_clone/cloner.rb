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
#   Entity-level tables (Plan::ENTITY_TABLES: saved reports) are copied whole after the fund, with the
#   record ids in their filters rewritten to the copies; their children (column layouts) follow in 4.
#   Dashboard widgets come last, once every folder and investor is in: each of A's dashboard layouts
#   that B lacks is copied, the record ids in its widgets' metadata rewritten to the copies.
#
# Catch-up mode (clone_fund_id): the fund was cloned by an earlier run, before reports and grid
# layouts were part of the plan. Only those are copied, into the clone fund's entity: the reports,
# the layouts of B's form types that have none (matched to A's by name and tag), and A's dashboard
# layouts that B lacks.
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
    # clone_fund_id: catch-up mode — the id of this fund's earlier clone (see the header)
    def initialize(fund_id:, target_entity_id: nil, as_user_id: nil, name: nil, execute: false, out: $stdout,
                   new_entity: false, entity_name: nil, new_user: false, user_email: nil, user_name: nil,
                   clone_fund_id: nil)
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
      @clone_fund_id = clone_fund_id.presence && id_arg("CLONE_FUND_ID", clone_fund_id)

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
      # [dashboard_name, layout name] of A's dashboard layouts not copied because B has its own
      @kept_layouts = Set.new
    end

    def conn = ActiveRecord::Base.connection

    # ---------------------------------------------------------------- entry point

    def run
      # Search indexing for the entity / user this run may create: bypassed in a dry run (nothing
      # rolled back may reach Elasticsearch), batched until the transaction commits in a real one
      ActiveRecord::Base.connected_to(role: :writing) { Chewy.strategy(execute ? :atomic : :bypass) { run_clone } }
    end

    # The GP user the copy was made as (the new user, AS_USER_ID or the target's first user) — a
    # multi-fund run passes it to the next fund so every copy has the same stand-in
    def stand_in_user_id = @as_user_id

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
        if @clone_fund_id
          # Catch-up: the fund is already in B — map it, and give B's bare form types A's layouts
          map["funds"][source_fund_id] = @new_fund_id = @clone_fund_id
          backfill_form_type_layouts
        else
          # 1-2. the fund, then every row of every fund-scoped table (references pulled on demand)
          copy_fund
          fund_tables.each { |t| copy_fund_table(t) }
        end
        # Entity-level rows (saved reports) — after the fund, so their filters can name its copied records
        copy_entity_tables
        # 3-4. children of everything created, and deferred references — until neither adds anything
        settle
        # Dashboard widgets last: their metadata names folders and investors only the pulls above copy.
        # Pull again only if a widget's owner brought in a new row (a full re-pull rescans every parent).
        before = created.values.sum(&:size) - created.fetch("dashboard_widgets", []).size
        copy_dashboard_widgets
        settle if @fixups.any? || created.values.sum(&:size) - created.fetch("dashboard_widgets", []).size > before
        refresh_counters

        # 5. nothing copied may point at A
        problems = IsolationCheck.new(self).problems
        raise ActiveRecord::Rollback if problems.any? || !execute
      end

      report(problems)
      reindex if execute && problems.empty?
      # true when the copy passed its isolation check — a multi-fund run stops at the first false
      problems.empty?
    end

    # ---------------------------------------------------------------- setup

    # Which target / user flags go together — before anything is read or written
    def check_arguments
      # Catch-up mode: the target is the clone fund's entity, so nothing else may name one
      if @clone_fund_id
        abort_with("CLONE_FUND_ID= cannot be combined with TARGET_ENTITY_ID=, NEW_ENTITY, NEW_USER or NAME=") if
          target_entity_id || @new_entity || @new_user || @new_name
        return
      end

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
      # Catch-up mode: the receiving entity is the one holding the earlier clone
      if @clone_fund_id
        clone = row_for("funds", @clone_fund_id)
        abort_with("CLONE_FUND_ID #{@clone_fund_id} is not a live fund") unless clone && clone["snapshot_date"].nil? && clone["deleted_at"].nil?
        @target_entity_id = clone["entity_id"].to_i
        abort_with("CLONE_FUND_ID #{@clone_fund_id} is in the source fund's own entity") if target_entity_id == source_entity_id
      end

      @target = @new_entity ? create_entity : (Entity.find_by(id: target_entity_id) || abort_with("Entity #{target_entity_id} not found"))
      @target_entity_id = @target.id
      @created_user = create_user if @new_user
      @as_user_id ||= @created_user&.id || User.where(entity_id: target_entity_id).order(:id).pick(:id)
      abort_with("Entity #{target_entity_id} has no users — create its GP login first") unless @as_user_id
      abort_with("AS_USER_ID #{@as_user_id} is not a user of entity #{target_entity_id}") unless
        User.exists?(id: @as_user_id, entity_id: target_entity_id)
      # An existing target gets the source's modules it lacks (a new one got them all in create_entity).
      # Inside the transaction, so a dry run rolls the switch back too
      switched = @new_entity ? [] : switch_on_source_modules(@target)

      if @clone_fund_id
        log "Catching up fund #{@clone_fund_id} (entity #{target_entity_id} #{@target.name.inspect}) with what fund " \
            "#{source_fund_id} (entity #{source_entity_id}) has: saved reports, form-type grid layouts — GP user " \
            "#{@as_user_id}#{'  [DRY RUN — rolled back at the end]' unless execute}"
        log_switched_modules(switched)
        return
      end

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
      log_switched_modules(switched)
    end

    # Switches on, and saves, every module the source entity has and `entity` lacks; returns them.
    # A module the target lacks hides the cloned screens for everyone, admins included: no
    # enable_documents hides generated documents still pending approval, no enable_fund_ledger makes
    # the ledger pages redirect. Modules the target has and the source lacks are left on.
    def switch_on_source_modules(entity)
      missing = @source_entity.permissions.to_a - entity.permissions.to_a
      return missing if missing.empty?

      missing.each { |flag| entity.permissions.set(flag) }
      # validate: false — only the flags change, and an older entity may fail a validation added since
      entity.save!(validate: false)
      entity.reload
      missing
    end

    def log_switched_modules(switched)
      return if switched.empty?

      log "  modules switched on in entity #{target_entity_id} (the source entity has them): #{switched.join(', ')}"
    end

    # A new fund-manager entity for the prospect, through the model (SetupCompany builds its root folder
    # and default journey templates). It gets the source entity's currency, units and module switches,
    # so every cloned screen shows.
    def create_entity
      entity = Entity.create!(name: @entity_name, entity_type: "Investment Fund", primary_email: @user_email,
                              currency: @source_entity.currency, units: @source_entity.units)
      # Company setup saved the starter home page widgets. Remove them, or copy_dashboard_widgets would see a
      # layout already there and skip the source firm's own home page
      DashboardWidget.where(entity_id: entity.id, dashboard_name: DashboardWidget::FM_LANDING_PAGE).delete_all
      # Every module the source has
      switch_on_source_modules(entity)
      # Always reload: company setup fills in the root folder after create, whether or not a module was missing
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
      @copyable_tables ||= (["funds"] + fund_tables + Plan::LAZY.keys + Plan::CHILD.keys + Plan::POLY_CHILD.keys +
                            Plan::ENTITY_TABLES.keys).uniq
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

    # B's existing row with the same natural key (Plan::LAZY / ENTITY_TABLES reuse_by), if any
    def find_reusable(table, attrs, deferred)
      keys = Plan::LAZY.dig(table, :reuse_by) || Plan::ENTITY_TABLES.dig(table, :reuse_by)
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
      when "reports"
        # A report with notifications emails its recipients on a schedule: the copy sends nothing (its
        # recipients are A's addresses) until B's user sets it up
        attrs["send_notification"] = false
        %w[notification_recipients notification_ccs notify_next_run_at].each { |c| attrs[c] = nil if attrs.key?(c) }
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

    # ---------------------------------------------------------------- entity-level tables

    # Matches a Ransack predicate on an id attribute: capital_call_id_eq, fund_id_in …
    RANSACK_ID_KEY = /\A(?<attr>\w+_id)_(?:eq|not_eq|in|not_in|eq_any|not_eq_any)\z/

    # Every live saved report of A (Plan::ENTITY_TABLES), its filters pointed at the copies
    def copy_entity_tables
      each_row("reports", "entity_id = #{source_entity_id}") { |row| copy_report(row) }
    end

    def copy_report(row)
      # The filters first: a report about another fund of A raises DropRow and is not copied
      row = row.merge("url" => remap_report_url(row["url"]), "template" => remap_template(row["template"]))
      new_id = copy_row("reports", row)
      # The model's after_save stamps report_id=<own id> into the URL; the copy needs its own id there
      point_url_at_copy(new_id) if new_id && created["reports"].include?(new_id)
    rescue DropRow => e
      @dropped["reports: #{e.message}"] += 1
      @dropped_rows << ["reports", row["id"].to_i]
    end

    # A saved report's URL (/capital_remittances?fund_id=367&q[c][0][a][0][name]=capital_call_id&…),
    # with every record id in it rewritten. Unchanged URLs are kept byte for byte.
    def remap_report_url(url)
      uri = URI.parse(url.to_s)
      return url if uri.query.blank?

      query = Rack::Utils.parse_nested_query(uri.query)
      remapped = remap_filters(query)
      return url if remapped == query

      uri.query = Rack::Utils.build_nested_query(remapped)
      uri.to_s
    rescue URI::InvalidURIError
      raise DropRow, "its URL cannot be read"
    end

    # A report-builder template (JSON): its root_filters are a Ransack hash, rewritten the same way
    def remap_template(json)
      return json if json.blank?

      data = JSON.parse(json)
      remapped = remap_filters(data)
      remapped == data ? json : remapped.to_json
    rescue JSON::ParserError
      json
    end

    # Walks a filter hash and rewrites each record id it names; raises DropRow on an id the clone
    # does not hold. Three shapes name ids:
    #   fund_id=322                          the URL's own fund parameter
    #   q[capital_call_id_eq]=1353           a Ransack predicate key
    #   q[c][0][a][0][name]=capital_call_id  a Ransack condition ("a" = attributes, "v" = values)
    #   q[c][0][v][0][value]=1353
    def remap_filters(node)
      case node
      when Array then node.map { |n| remap_filters(n) }
      when Hash
        # A Ransack condition: rewrite its values when one of its attributes is an id
        if node.key?("a") && node.key?("v")
          names = hash_items(node["a"]).map { |a| a.is_a?(Hash) ? a["name"].to_s : a.to_s }
          attr = names.find { |n| filter_id_attr?(n) }
          return node unless attr

          values = node["v"].is_a?(Hash) ? node["v"].transform_values { |v| remap_condition_value(attr, v) } : hash_items(node["v"]).map { |v| remap_condition_value(attr, v) }
          return node.merge("v" => values)
        end

        node.to_h do |key, value|
          attr = key == "fund_id" ? key : key.to_s[RANSACK_ID_KEY, :attr]
          [key, attr && filter_id_attr?(attr) ? map_filter_value(attr, value) : remap_filters(value)]
        end
      else node
      end
    end

    def hash_items(value) = value.is_a?(Hash) ? value.values : Array(value)

    def remap_condition_value(attr, value)
      value.is_a?(Hash) && value.key?("value") ? value.merge("value" => map_filter_value(attr, value["value"])) : value
    end

    # An id-valued filter attribute — not a folio number or another value that only looks like an id
    def filter_id_attr?(attr)
      attr.end_with?("_id") && attr != "report_id" && Plan::KEEP_COLUMNS.exclude?(attr)
    end

    # One filter value: the copy's id, or DropRow when the record is outside the clone
    def map_filter_value(attr, value)
      return value.map { |v| map_filter_value(attr, v) } if value.is_a?(Array)
      # q[fund_id_in][0]=322 parses to {"0" => "322"}
      return value.transform_values { |v| map_filter_value(attr, v) } if value.is_a?(Hash)
      # Blank (fund_id= on an all-funds report) or not a number: nothing to rewrite
      return value unless value.to_s.match?(/\A\d+\z/)

      id = value.to_i
      new_id = if attr == "entity_id" then (target_entity_id if id == source_entity_id)
               elsif Plan::USER_COLUMNS.include?(attr) then map_user(id)
               else map[Plan::ALIASES[attr] || attr.delete_suffix("_id").pluralize][id]
               end
      # Counted by attribute, so the report shows "… (fund_id)=7" rather than one line per fund
      raise DropRow, "filters on a record outside the cloned fund (#{attr})" unless new_id

      value.is_a?(Integer) ? new_id.to_i : new_id.to_s
    end

    # Sets report_id=<copy's id> in a copied report's URL (only when the URL carries one)
    def point_url_at_copy(new_id)
      uri = URI.parse(conn.select_value("SELECT url FROM reports WHERE id = #{new_id.to_i}").to_s)
      return if uri.query.blank?

      query = Rack::Utils.parse_nested_query(uri.query)
      return unless query.key?("report_id")

      query["report_id"] = new_id.to_s
      uri.query = Rack::Utils.build_nested_query(query)
      conn.update("UPDATE reports SET url = #{conn.quote(uri.to_s)} WHERE id = #{new_id.to_i}")
    end

    # Metadata keys of a dashboard widget that name a record, and that record's table
    # (DashboardWidget metadata_help: {report_id: 1}, {portfolio_report_id: 2}, {fund_id: 456} …).
    # owner_id is read with the metadata's owner_type (widget_owner_table).
    WIDGET_ID_KEYS = { "report_id" => "reports", "portfolio_report_id" => "portfolio_reports", "fund_id" => "funds",
                       "investor_id" => "investors", "folder_id" => "folders" }.freeze

    # A's dashboard layouts that B lacks (Plan::ENTITY_TABLES copy_if_missing): a layout B already has,
    # under the same dashboard and name, is left exactly as B made it
    def copy_dashboard_widgets
      keys = Plan::ENTITY_TABLES.dig("dashboard_widgets", :copy_if_missing)
      # B's layouts, read once before copying: a layout is copied whole or not at all
      present = conn.select_rows("SELECT DISTINCT #{keys.map { |k| q(k) }.join(', ')} FROM dashboard_widgets " \
                                 "WHERE entity_id = #{target_entity_id}").to_set
      each_row("dashboard_widgets", "entity_id = #{source_entity_id}") do |row|
        layout = keys.map { |k| row[k] }
        next @kept_layouts << layout if present.include?(layout)

        copy_widget(row)
      end
    end

    def copy_widget(row)
      copy_row("dashboard_widgets", row.merge("metadata" => remap_widget_metadata(row["metadata"])))
    rescue DropRow => e
      @dropped["dashboard_widgets: #{e.message}"] += 1
      @dropped_rows << ["dashboard_widgets", row["id"].to_i]
    end

    # A widget's metadata (a Ruby hash literal, read by RubyLiteral exactly as DashboardWidget#metadata_args
    # reads it) with each record id pointed at the copy. Metadata naming no record keeps its text byte for
    # byte; text that is not a plain literal is copied as is (the widget ignores it and uses its defaults).
    def remap_widget_metadata(text)
      meta = RubyLiteral.parse_hash(text)
      remapped = meta.to_h { |key, value| [key, remap_widget_value(key.to_s, value, meta)] }
      # inspect writes a hash literal RubyLiteral reads back ({report_id: 90, title: "Valuations"})
      remapped == meta ? text : remapped.inspect
    rescue RubyLiteral::NotLiteral
      text
    end

    # One metadata value: the copy's id (or ids), or DropRow when it names a record outside the clone
    def remap_widget_value(key, value, meta)
      # An empty value (owner_id: nil, folder_id: []) names nothing, whatever its type says
      return value if value.blank?

      table = key == "owner_id" ? widget_owner_table(meta) : WIDGET_ID_KEYS[key]
      return value unless table
      return value.map { |v| remap_widget_value(key, v, meta) } if value.is_a?(Array)
      # Blank, or not a number: nothing to rewrite
      return value unless value.to_s.match?(/\A\d+\z/)

      id = value.to_i
      new_id = case table
               when "users" then map_user(id)
               when "entities" then (target_entity_id if id == source_entity_id)
               # A report every firm sees (entity_id NULL) is the same record in B
               when "reports" then map[table][id] || (id if conn.select_value("SELECT 1 FROM reports WHERE id = #{id} AND entity_id IS NULL"))
               else map[table][id]
               end
      raise DropRow, "metadata names a record outside the cloned fund (#{key})" unless new_id

      value.is_a?(Integer) ? new_id.to_i : new_id.to_s
    end

    # The table a widget's owner_id points into, from its owner_type ('Investor', ['User'], 'Fund' …). Several
    # types, or none, cannot say which record each id is: such a widget is not copied.
    def widget_owner_table(meta)
      # owner_type: 'User' and owner_type: ['User'] mean the same
      types = Array(meta.find { |k, _| k.to_s == "owner_type" }&.last).map(&:to_s).uniq
      raise DropRow, "metadata names owners of several types (owner_id)" unless types.one? && types.first.present?

      type = types.first

      return "users" if type == "User"
      return "entities" if type == "Entity"

      table_for_type(type) || raise(DropRow, "metadata names an owner of an unknown type (owner_id)")
    end

    # Catch-up mode only: layouts for B's form types that an earlier run copied without them. A's form
    # type is matched to B's by name and tag; a B form type with any layout of its own is left alone.
    def backfill_form_type_layouts
      conn.select_values("SELECT id FROM form_types WHERE entity_id = #{source_entity_id}").each do |a_id|
        b_id = match_in_target("form_types", a_id, %w[name tag]) or next
        next if conn.select_value("SELECT 1 FROM grid_view_preferences WHERE owner_type = 'FormType' AND owner_id = #{b_id} LIMIT 1")

        # The owner reference now resolves to B's form type, so copy_row points each layout row at it
        map["form_types"][a_id.to_i] = b_id
        each_row("grid_view_preferences", "owner_type = 'FormType' AND owner_id = #{a_id.to_i} AND entity_id = #{source_entity_id}") do |row|
          copy_row("grid_view_preferences", row)
        end
      end
    end

    # ---------------------------------------------------------------- finishing

    # Children of everything created, and deferred references (which may copy more rows, e.g. folders,
    # whose own children then need pulling) — until neither adds anything
    def settle
      loop do
        pull_children
        break if @fixups.empty?

        apply_fixups
      end
    end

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
      # fetch: reading created["investors"] would add an empty "investors" line to the report
      return if created.fetch("investors", []).empty?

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
      log "dashboard layouts kept as they are (entity #{target_entity_id} has its own): #{@kept_layouts.map { |d, n| "#{d} / #{n || '(no name)'}" }.sort.join(', ')}" if @kept_layouts.any?
      log "FILES THAT COULD NOT BE COPIED:\n  #{@file_errors.join("\n  ")}" if @file_errors.any?

      if problems.any?
        log "\nPROBLEMS — nothing was saved:\n  #{problems.join("\n  ")}"
        log "(files already copied are left unreferenced under fund_clone/#{target_entity_id}/)" if execute && @files.positive?
      elsif execute && @clone_fund_id
        log "\nDone: caught up fund #{new_fund_id} in entity #{target_entity_id}."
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
