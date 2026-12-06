# Gives every old audit row its owner (audits.entity_id): the client that owns the changed record.
# openspec/changes/fix-audit-trail-client-scope, Fix row 7 and report section "Backfill".
#
# New rows are stamped when written (AuditOwnerStamp). Rows written before that have NULL, and the Audit
# Trail shows a client only rows it owns, so old history would be missing from the list without this.
# Run by hand, once per environment, right after the deploy: `EXECUTE=1 rake audits:backfill_entity_id`
# (post_deploy_steps/fix-audit-trail-client-scope.md). Without EXECUTE=1 it only reports what is left.
# Not a data migration: it takes ~14 min on the production copy, which would hold every deploy.
#
# Three passes, for one row at a time, until one names the owner:
#   1. The live record: Investor 42's row → Investor 42's entity_id. Soft-deleted records are still in
#      their table, so they count as live. An Entity row is owned by that entity (auditable_id).
#   2. The row's own data (E4): a create or destroy row records every field, so its YAML has a top-level
#      line "entity_id: 18". Used when the record is gone, e.g. a ledger entry an allocation rerun replaced.
#      json_fields' own "entity_id:" keys are indented, so they never match.
#   3. A sibling row (E4): an update row records only the changed fields, so the owner is read from a
#      create or destroy row of the same record.
# A row none of them resolves stays NULL and is shown to no client (E6). On the prod copy that is ~14,100
# of 2.34M rows, all of records that no longer exist (deleted KPIs, rerun ledger updates, a removed
# model); FaqEntry and GuideSearchSynonym rows are CapHive's own and are left NULL on purpose (E5).
#
# Large table (CLAUDE.md "Large-table query hygiene"): rows are read in audits.id slices, only the
# columns each pass needs, and the YAML text only for rows passes 1 can't resolve. Writes are
# `UPDATE audits SET entity_id = N WHERE id IN (…) AND entity_id IS NULL`, so a re-run touches nothing
# already done (idempotent). Table names come from the model classes, never from strings in the data,
# and every value goes through ActiveRecord quoting. Plain SQL that SQLite (tests) and MySQL both run.
class AuditEntityBackfill
  # audits.id values read per slice
  SLICE = 20_000
  # ids per IN (…) list
  CHUNK = 1_000
  # Top-level "entity_id: 18" line of a YAML hash (indented nested keys don't match)
  OWNER_LINE = /^entity_id: (\d+)\s*$/
  # CapHive's own content: no client owns it (AuditOwnerStamp::CLIENTLESS_TYPES)
  CLIENTLESS_TYPES = AuditOwnerStamp::CLIENTLESS_TYPES
  # Report key for rows with no auditable_type at all
  NO_TYPE = "(no type)".freeze
  # Records whose firm changes over time, so today's entity_id may not be the owner when an old row was
  # written. An advisor user moves between client firms (InvestorAdvisor#switch saves users.entity_id), so
  # pass 1 skips their User rows: an edit of Asha's profile made while she worked in Blue Peak must not be
  # stamped Golden Angels because she is there now (X1). User rows don't record entity_id (Trackable
  # audit_fields), and a sibling create row only says where the user was when created, so passes 2-3 can't
  # place them either: they stay NULL and hidden (E8). New rows are stamped at write time with the firm the
  # user is in then.
  MOVING_OWNER_SCOPES = {
    "User" => ->(relation) { relation.where(advisor_entity_id: nil, investor_advisor_id: nil) }
  }.freeze

  # Per audited type: rows still without an owner, and how many each pass filled (or would fill)
  Counts = Struct.new(:pass1, :pass2, :pass3, :left) do
    def filled = pass1 + pass2 + pass3
  end

  # @param dry_run [Boolean] count only, write nothing
  # @return [Hash{String=>Counts}] every audited type, with zeros where nothing was left
  def self.run!(dry_run: false, logger: Rails.logger)
    new(dry_run:, logger:).run
  end

  def initialize(dry_run:, logger:)
    @dry_run = dry_run
    @logger = logger
    @counts = Hash.new { |hash, type| hash[type] = Counts.new(0, 0, 0, 0) }
    @models = {}
  end

  def run
    # Every type gets a line in the report, even one with nothing left ("0 left")
    Audited::Audit.unscoped.distinct.pluck(:auditable_type).compact.each { |type| @counts[type] }

    first_id = Audited::Audit.unscoped.where(entity_id: nil).minimum(:id)
    last_id = Audited::Audit.unscoped.where(entity_id: nil).maximum(:id)
    if first_id
      # Keyset slices by id range: each slice reads only its own rows (never in_batches over the table)
      (first_id..last_id).step(SLICE) do |slice_start|
        backfill_slice(slice_start, [slice_start + SLICE - 1, last_id].min)
      end
    end

    @counts.sort.to_h
  end

  private

  attr_reader :dry_run, :logger

  def backfill_slice(from_id, to_id)
    # Rows of this slice that have no owner yet: id, type, record id, action
    rows = Audited::Audit.unscoped.where(id: from_id..to_id, entity_id: nil)
                         .pluck(:id, :auditable_type, :auditable_id, :action)
    return if rows.empty?

    owners = {} # audit id => owning entity id
    # A row with no type can't be placed: counted as left, never filled
    untyped, rows = rows.partition { |_id, type| type.nil? }
    @counts[NO_TYPE].left += untyped.size if untyped.any?
    rows = rows.reject { |_id, type| CLIENTLESS_TYPES.include?(type) }
    unresolved = live_record_pass(rows, owners)
    unresolved = own_data_pass(unresolved, owners)
    unresolved = sibling_pass(unresolved, owners)

    # Whatever no pass resolved stays NULL; CapHive's own types are counted as left too (E5, E6)
    unresolved.each { |row| @counts[row[1]].left += 1 }
    Audited::Audit.unscoped.where(id: from_id..to_id, entity_id: nil, auditable_type: CLIENTLESS_TYPES)
                  .group(:auditable_type).count.each { |type, count| @counts[type].left += count }

    write(owners) unless dry_run
  end

  # Pass 1 — the live record's entity_id, looked up per type through that type's model
  def live_record_pass(rows, owners)
    rows.group_by { |row| row[1] }.flat_map do |type, type_rows|
      if type == "Entity"
        # E2 — a firm's own rows are owned by the firm; a row with no record id stays unresolved
        next type_rows.reject { |id, _t, record_id| record_id && assign(owners, id, record_id, type, :pass1) }
      end

      model = model_for(type)
      next type_rows unless model

      found = {}
      type_rows.filter_map { |row| row[2] }.uniq.each_slice(CHUNK) do |record_ids|
        # unscoped: soft-deleted records still name their owner
        relation = model.unscoped.where(id: record_ids).where.not(entity_id: nil)
        relation = MOVING_OWNER_SCOPES[type].call(relation) if MOVING_OWNER_SCOPES.key?(type)
        found.merge!(relation.pluck(:id, :entity_id).to_h)
      end
      type_rows.reject { |id, _t, record_id| found[record_id] && assign(owners, id, found[record_id], type, :pass1) }
    end
  end

  # Pass 2 — "entity_id: N" at the top level of the row's own recorded changes
  def own_data_pass(rows, owners)
    by_id = rows.index_by(&:first)
    by_id.keys.each_slice(CHUNK) do |ids|
      raw_rows(Audited::Audit.unscoped.where(id: ids).select(:id, :audited_changes)).each do |id, yaml|
        owner = yaml.to_s[OWNER_LINE, 1]
        by_id.delete(id) if owner && assign(owners, id, owner.to_i, by_id[id][1], :pass2)
      end
    end
    by_id.values
  end

  # Pass 3 — a create or destroy row of the same record names the owner (stamped, or in its YAML)
  def sibling_pass(rows, owners)
    rows.group_by { |row| row[1] }.flat_map do |type, type_rows|
      # E8 — a record that moves between firms: where it was when created isn't where an old update happened
      next type_rows if MOVING_OWNER_SCOPES.key?(type)

      found = {}
      type_rows.filter_map { |row| row[2] }.uniq.each_slice(CHUNK) do |record_ids|
        siblings = Audited::Audit.unscoped.where(auditable_type: type, auditable_id: record_ids, action: %w[create destroy])
        raw_rows(siblings.select(:auditable_id, :entity_id, :audited_changes)).each do |record_id, entity_id, yaml|
          owner = entity_id&.to_i || yaml.to_s[OWNER_LINE, 1]&.to_i
          found[record_id] ||= owner if owner
        end
      end
      type_rows.reject { |id, _t, record_id| found[record_id] && assign(owners, id, found[record_id], type, :pass3) }
    end
  end

  # Records the owner for one audit row and counts it under its pass. Always true (used in reject).
  def assign(owners, audit_id, entity_id, type, pass)
    owners[audit_id] = entity_id
    counts = @counts[type]
    case pass
    when :pass1 then counts.pass1 += 1
    when :pass2 then counts.pass2 += 1
    when :pass3 then counts.pass3 += 1
    end
    true
  end

  # One UPDATE per owner and chunk; the entity_id IS NULL guard keeps a re-run from touching done rows
  def write(owners)
    owners.group_by { |_id, entity_id| entity_id }.each do |entity_id, pairs|
      pairs.map(&:first).each_slice(CHUNK) do |ids|
        Audited::Audit.unscoped.where(id: ids, entity_id: nil).update_all(entity_id:)
      end
    end
  end

  # The audited type's model when it has a table with entity_id; nil otherwise (a removed model such as
  # Holding, or a type without entity_id). The class comes from the app's own models: the type string is
  # only accepted when it names an ActiveRecord model.
  def model_for(type)
    return @models[type] if @models.key?(type)

    model = type.safe_constantize
    usable = model.is_a?(Class) && model < ActiveRecord::Base && model.table_exists? && model.column_names.include?("entity_id")
    logger.info("[AuditEntityBackfill] #{type}: no live-record lookup (no model with entity_id)") unless usable
    @models[type] = usable ? model : nil
  end

  # The raw column values, without deserializing audited_changes (pluck would YAML-load every row):
  # passes 2 and 3 only need the text of one top-level line
  def raw_rows(scope)
    Audited::Audit.connection.select_rows(scope.to_sql).map { |row| [row[0].to_i, *row[1..]] }
  end
end
