# The folders and files of a simulated storage system (document-storage-sync ⑧), shared by the SharePoint, Google
# Drive and Box mocks. Records live in the simulator store under the vendor's record rules: folders and files point
# at their parent by id; a file keeps its size, SHA-256 and version count (never its bytes — the store holds
# 16 KB a record), and each upload session how much it has received. Names compare without case where the vendor
# does (SharePoint, Box) and exactly where it doesn't (Google Drive).
class DocumentStorageSimulatedDrive
  Node = Data.define(:record, :children)
  TREE_LIMIT = 500

  def initialize(connection, case_sensitive: false)
    @connection = connection
    @case_sensitive = case_sensitive
  end

  def records(type) = @connection.integration_simulated_records.live.of_type(type)
  def find(type, id) = records(type).find_by(external_id: id.to_s)

  def children(type, parent_id)
    records(type).select { |r| r.fields["parent_id"].to_s == parent_id.to_s }.sort_by { |r| r.fields["name"].to_s.downcase }
  end

  def child(type, parent_id, name)
    children(type, parent_id).select { |r| same_name?(r.fields["name"], name) }.min_by(&:id)
  end

  # Any item (folder or file) of that name in the folder — vendors that refuse a duplicate name check both
  def any_child(parent_id, name) = child("folders", parent_id, name) || child("files", parent_id, name)

  def create_folder(parent_id, name, extra = {})
    write("folders", { "name" => name, "parent_id" => parent_id }.merge(extra))
  end

  def create_file(parent_id, name, content, mime, extra = {})
    write("files", { "name" => name, "parent_id" => parent_id, "size" => content.bytesize.to_s, "sha256" => Digest::SHA256.hexdigest(content),
                     "mime_type" => mime.to_s.first(100), "version" => "1" }.merge(extra))
  end

  # A new version: size and digest of the new content, the version count up one
  def add_version(file, size:, sha256:, mime: nil)
    fields = file.fields.merge("size" => size.to_s, "sha256" => sha256.to_s, "version" => (file.fields["version"].to_i + 1).to_s)
    fields["mime_type"] = mime.to_s.first(100) if mime.present?
    file.update!(fields: IntegrationSimulatorSchema.for(@connection.provider).validate!("files", fields))
    file
  end

  def write(type, fields, external_id: nil)
    IntegrationSimulatedRecord.write!(@connection, type, fields, origin: "mock", external_id:)
  end

  # The path of a folder from its root, for the console ("Investor Documents / Showcase Fund I / …")
  def path(folder_id)
    names = []
    current = find("folders", folder_id)
    20.times do
      break unless current

      names.unshift(current.fields["name"])
      current = find("folders", current.fields["parent_id"])
    end
    names.join(" / ")
  end

  # The console's tree under one root: nested folders, then files, at most 500 nodes (live records only)
  def tree(root_id)
    folders = records("folders").to_a.group_by { |r| r.fields["parent_id"].to_s }
    files = records("files").to_a.group_by { |r| r.fields["parent_id"].to_s }
    count = 0
    build = lambda do |parent_id, depth|
      return [] if depth > 12

      (Array(folders[parent_id.to_s]).sort_by { |r| r.fields["name"].to_s.downcase } +
       Array(files[parent_id.to_s]).sort_by { |r| r.fields["name"].to_s.downcase }).filter_map do |record|
        count += 1
        next if count > TREE_LIMIT

        Node.new(record:, children: record.record_type == "folders" ? build.call(record.external_id, depth + 1) : [])
      end
    end
    build.call(root_id, 0)
  end

  private

  def same_name?(a, b)
    @case_sensitive ? a.to_s == b.to_s : a.to_s.casecmp?(b.to_s)
  end
end
