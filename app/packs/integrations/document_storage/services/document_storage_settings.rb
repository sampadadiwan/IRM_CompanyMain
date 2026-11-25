# A storage connection's own settings (document-storage-sync ②), kept in the connection's settings JSON:
#   root   — the folder CapHive copies into, chosen after sign-in: { location_id, location_name, folder_id, path }
#   kinds  — the document kinds it copies (DocumentStorageKinds keys; a new connection: the defaults)
#   cursor — when the last scheduled catch-up pass started (it looks at documents changed since)
#   backfill_pending — a Copy all now that queued its first batch and has more to queue
module DocumentStorageSettings
  module_function

  def root(connection)
    root = connection.settings_hash["root"]
    root.is_a?(Hash) && root["folder_id"].present? ? root : nil
  end

  def root_path(connection) = root(connection)&.dig("path").to_s

  def kinds(connection)
    kinds = connection.settings_hash["kinds"]
    kinds.is_a?(Array) ? kinds & DocumentStorageKinds.keys : DocumentStorageKinds.defaults
  end

  def kind_on?(connection, key) = kinds(connection).include?(key.to_s)

  def set_root!(connection, location_id:, location_name:, folder_id:, path:)
    root = { "location_id" => location_id.to_s.first(255), "location_name" => location_name.to_s.first(255),
             "folder_id" => folder_id.to_s.first(255), "path" => path.to_s.first(400) }
    merge!(connection, "root" => root)
  end

  def set_kinds!(connection, keys)
    merge!(connection, "kinds" => DocumentStorageKinds.keys & Array(keys).map(&:to_s))
  end

  def merge!(connection, values)
    connection.with_lock do
      connection.update!(settings: connection.settings_hash.merge(values))
    end
  end
end
