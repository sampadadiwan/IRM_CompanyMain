# Favorites pinned for a whole firm, report favorites and long links (openspec/changes/archive/2026-11-28-entity-level-favorites, D1-D4).
# Order matters on MySQL: the unique [user_id, url] index goes before url becomes text.
class AddEntityLevelToFavorites < ActiveRecord::Migration[8.1]
  # Migration-local model: the app's Favorite gains validations and callbacks this backfill must not run
  class MigrationFavorite < ActiveRecord::Base
    self.table_name = "favorites"
  end

  UNUSED_COLUMNS = %i[favoritable_type favoritable_id favoritor_type favoritor_id scope blocked].freeze

  # Steps must run in this order with backfills between them (index off before url becomes text, columns before
  # their backfill, backfill before NOT NULL), so they are not folded into one bulk change_table
  # rubocop:disable-next Rails/BulkChangeTable
  def up
    remove_index :favorites, %i[user_id url], if_exists: true
    change_column :favorites, :url, :text, null: false

    add_reference :favorites, :entity, foreign_key: true, null: true
    add_column :favorites, :level, :string, limit: 10, null: false, default: "user"
    add_reference :favorites, :report, foreign_key: true, null: true
    add_column :favorites, :target_digest, :string, limit: 64

    # E12 — existing favorites belong to their creator's firm and stay "Only me"
    execute "UPDATE favorites SET entity_id = (SELECT users.entity_id FROM users WHERE users.id = favorites.user_id)"
    # A favorite whose user has no firm could never be listed under the firm scope (D10); drop it so entity_id can be required
    execute "DELETE FROM favorites WHERE entity_id IS NULL"

    MigrationFavorite.reset_column_information
    MigrationFavorite.find_each { |favorite| favorite.update_column(:target_digest, Digest::SHA256.hexdigest(favorite.url)) }

    change_column_null :favorites, :entity_id, false
    change_column_null :favorites, :target_digest, false
    add_index :favorites, %i[user_id entity_id level target_digest], unique: true, name: "index_favorites_on_owner_level_target"
    add_index :favorites, %i[entity_id level]

    UNUSED_COLUMNS.each { |column| remove_column :favorites, column, if_exists: true }
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
