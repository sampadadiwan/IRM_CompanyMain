# CKYC 2.0 verifying officers are the fund's own employees tagged "CkycOfficer", not a separate list
# (openspec/changes/archive/2026-12-24-ckyc-2-0-digio, task 9.10, assumption A5 revised). Each officer's designation, employee
# code and CKYC number are kept in the user's json_fields (keys ckyc_officer_*). An officer on an old list
# whose name matches exactly one active employee of the fund is tagged and given those details; anyone else
# is reported and dropped (only staging had a list).
class MoveCkycOfficersToUsers < ActiveRecord::Migration[8.1]
  TAG = "CkycOfficer".freeze

  def up
    move_lists if column_exists?(:entity_settings, :ckyc_officers)
    remove_column :entity_settings, :ckyc_officers
  end

  def down
    add_column :entity_settings, :ckyc_officers, :json
  end

  private

  def move_lists
    select_rows("SELECT entity_id, ckyc_officers FROM entity_settings WHERE ckyc_officers IS NOT NULL").each do |entity_id, raw|
      officers = raw.is_a?(String) ? JSON.parse(raw) : raw
      Array(officers).each { |officer| move(entity_id, officer) if officer.is_a?(Hash) && officer["name"].present? }
    end
  end

  def move(entity_id, officer)
    rows = select_rows(<<~SQL.squish)
      SELECT id, tag_list, json_fields FROM users WHERE entity_id = #{entity_id.to_i} AND active = TRUE AND deleted_at IS NULL
        AND TRIM(CONCAT(COALESCE(first_name, ''), ' ', COALESCE(last_name, ''))) = #{connection.quote(officer['name'].to_s.squish)}
    SQL
    if rows.size != 1
      say "Entity #{entity_id}: officer #{officer['name'].inspect} matches #{rows.size} employees; not moved, tag them by hand"
      return
    end

    id, tag_list, json = rows.first
    tags = (tag_list.to_s.split(",").map(&:strip) + [TAG]).compact_blank.uniq
    fields = (json.is_a?(String) ? JSON.parse(json) : json) || {}
    fields.merge!("ckyc_officer_designation" => officer["designation"], "ckyc_officer_emp_code" => officer["emp_code"],
                  "ckyc_officer_ckyc_id" => officer["ckyc_id"])
    execute("UPDATE users SET tag_list = #{connection.quote(tags.join(','))}, json_fields = #{connection.quote(fields.to_json)} WHERE id = #{id.to_i}")
    say "Entity #{entity_id}: #{officer['name']} (user #{id}) tagged #{TAG}"
  end
end
