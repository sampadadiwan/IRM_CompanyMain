# Hard-delete an entity and everything it owns — a demo firm made by fund_clone, a test firm, a client
# off-boarded for good. Dry run unless EXECUTE=1: the dry run does every delete inside a transaction and
# rolls it back, so its report is exactly what the real run does.
#
#   bin/rails entity:purge ENTITY_ID=2001              # dry run: rows per table, files
#   bin/rails entity:purge ENTITY_ID=2001 EXECUTE=1    # delete
#
# Refuses (deletes nothing) when rows of another entity point at this one: it is an LP of another firm,
# its users have access elsewhere, it has child entities. Those rows are listed; they are another firm's
# data and are never touched. Shared LP entities and LP logins a demo clone reuses are kept.
# Rows are deleted without model callbacks: nothing is emailed, no job queued. Logic: EntityPurge
# (app/packs/core/entities/services/entity_purge.rb), also behind Entity#really_destroy!.
namespace :entity do
  desc "Hard-delete ENTITY_ID and every row, file and search entry it owns (dry run unless EXECUTE=1)"
  task purge: :environment do
    id = ENV.fetch("ENTITY_ID") { abort "ENTITY_ID is required" }
    # A soft-deleted entity can be purged too
    entity = Entity.with_deleted.find_by(id: id) || abort("Entity #{id} not found")
    execute = ENV["EXECUTE"] == "1"
    puts "Purging entity #{entity.id} #{entity.name.inspect}#{'  [DRY RUN — rolled back at the end]' unless execute}"
    result = EntityPurge.new(entity, execute: execute, out: $stdout).run
    exit(1) if result.refused?
  rescue EntityPurge::Refused => e
    abort e.message
  end
end
