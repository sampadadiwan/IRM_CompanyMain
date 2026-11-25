# Copies one CapHive document to a storage connection (document-storage-sync ⑤). Runs inside IntegrationDeliveryJob,
# so a temporary failure is retried after 1, 2, 5, 10 and 15 minutes, a refusal moves the connection to Needs
# reconnecting with one alert, and every outcome is the document's own Activity entry.
#
# - Idempotent: the remote file id and the SHA-256 of what was sent are kept on an IntegrationRecordLink per
#   (connection, document). Sent again unchanged: skipped. Changed: a new version of the same remote file.
# - Deleted in CapHive: recorded in Activity; the copy in storage is kept (one-way, never deletes).
# - Deleted in storage: copied again as a new file.
# - A name already used by a file CapHive didn't put there: this document gets "<name> (<document id>)" — CapHive
#   never overwrites a file it didn't create.
# - One copy at a time per document (a short Redis lock), so two events for one document can't make two files.
# Worked examples H1–H8, E4–E12, X1–X6.
class DocumentStorageSync
  EXTERNAL_TYPE = "file".freeze
  LOCK_TTL = 30.minutes
  FOLDER_LOCK_TTL = 60.seconds
  FOLDER_LOCK_WAIT = 15.seconds

  def self.link_for(connection, document)
    IntegrationRecordLink.find_by(integration_connection_id: connection.id, local_type: "Document", local_id: document.id,
                                  external_type: EXTERNAL_TYPE)
  end

  def initialize(connection, provider)
    @connection = connection
    @provider = provider
    @label = provider.label
    @folder_ids = {}
  end

  # @return [Hash] counts and the plain-words detail for Activity
  def deliver(run)
    # X1 — only a document of this connection's own firm, whatever the entry says
    document = Document.with_deleted.find_by(id: run.subject_id, entity_id: @connection.entity_id) if run.subject_type == "Document"
    return skipped("The document no longer exists in CapHive") unless document
    return deleted(document) if document.deleted_at || run.event_name == IntegrationDocumentEvents::DELETED

    kind = DocumentStorageKinds.for(document)
    return skipped("Not a document kind CapHive copies") unless kind
    return skipped("#{kind.label} are switched off for this connection") unless DocumentStorageSettings.kind_on?(@connection, kind.key)
    return skipped("Waiting for approval in CapHive") unless DocumentStorageKinds.released?(document)

    root = DocumentStorageSettings.root(@connection) ||
           raise(IntegrationProvider::Rejected.new("no root folder", plain: "Choose the folder CapHive copies into on the Storage tab first"))
    placement = DocumentStoragePath.new(@provider.vendor).for(document, kind) || skip_owner_gone!

    with_document_lock(document) { copy(document, root, placement) }
  end

  private

  def copy(document, root, placement)
    with_file(document) do |io, size, sha|
      link = self.class.link_for(@connection, document)
      return skipped("Already copied, unchanged", link:) if link && link.fingerprint == sha # E4

      client = @provider.storage_client(@connection, root)
      if link && client.file_exists?(link.external_id)
        client.upload_version(file_id: link.external_id, io:, size:, mime: mime(document))
        link.touch_sync!(sha)
        return written("New version of #{display(root, placement, link_name(link, placement))}") # H6
      end

      link&.destroy! # E10 — deleted in storage: copy again
      copy_new(document, client, root, placement, io, size, sha)
    end
  end

  def copy_new(document, client, root, placement, io, size, sha)
    parent = ensure_folders(client, root, placement.folders)
    name = DocumentStorageNames.fit_path(@provider.vendor, placement.folders, placement.filename, root_path: root["path"].to_s)
    if (existing = client.child_file(parent, name))
      return adopt(document, client, existing, root, placement, name, io, size, sha) if ours?(existing, document)

      name = DocumentStorageNames.with_suffix(name, document.id) # E9 — another file has the name
      existing = client.child_file(parent, name)
      return adopt(document, client, existing, root, placement, name, io, size, sha) if existing && ours?(existing, document)
      raise IntegrationProvider::Rejected.new("name taken", plain: "#{name} already exists in #{@label} and wasn't put there by CapHive") if existing
    end

    file_id = client.upload_new(parent_id: parent, name:, io:, size:, mime: mime(document))
    link!(document, file_id, sha)
    written("Copied to #{display(root, placement, name)}") # H1
  end

  # A file CapHive put there for this document whose link was lost (E11): a new version of it, linked again
  def adopt(document, client, file_id, root, placement, name, io, size, sha)
    client.upload_version(file_id:, io:, size:, mime: mime(document))
    link!(document, file_id, sha)
    written("New version of #{display(root, placement, name)}")
  end

  # The file is linked to this document on this connection (never another's, X1)
  def ours?(file_id, document)
    link = IntegrationRecordLink.find_for_external(@connection, EXTERNAL_TYPE, file_id)
    link.present? && link.local_type == "Document" && link.local_id == document.id
  end

  def link!(document, file_id, sha)
    IntegrationRecordLink.link!(@connection, document, external_type: EXTERNAL_TYPE, external_id: file_id, origin: "caphive", fingerprint: sha)
  rescue IntegrationRecordLink::Conflict
    raise IntegrationProvider::Transient, "link conflict for document #{document.id}" # another copy finished first; next try sees it
  end

  # Each folder looked up by name and created when missing, under one lock per connection so two documents for a
  # new investor can't both create its folder (Google Drive allows two folders of one name, E12)
  def ensure_folders(client, root, folders)
    parent = root["folder_id"]
    folders.each_with_index do |name, i|
      key = folders.first(i + 1).join("/")
      parent = @folder_ids[key] ||= client.child_folder(parent, name) || with_folder_lock { client.child_folder(parent, name) || client.create_folder(parent, name) }
    end
    parent
  end

  def with_file(document)
    raise IntegrationProvider::Rejected.new("no file", plain: "The document has no file in CapHive") if document.file.nil?

    document.file.download do |tempfile|
      sha = Digest::SHA256.file(tempfile.path).hexdigest
      tempfile.rewind
      yield tempfile, tempfile.size, sha
    end
  rescue Shrine::FileNotFound, Errno::ENOENT => e
    raise IntegrationProvider::Transient, "file not readable yet: #{e.class}" # E5 — still moving into storage
  end

  def with_document_lock(document)
    key = "integrations:document_storage:#{@connection.id}:#{document.id}"
    token = SecureRandom.hex(8)
    acquired = Sidekiq.redis { |r| r.call("SET", key, token, "NX", "EX", LOCK_TTL.to_i) } == "OK"
    raise IntegrationProvider::Transient, "document #{document.id} is being copied" unless acquired

    begin
      yield
    ensure
      Sidekiq.redis { |r| r.call("GET", key) == token && r.call("DEL", key) }
    end
  end

  def with_folder_lock
    key = "integrations:document_storage:#{@connection.id}:folders"
    token = SecureRandom.hex(8)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + FOLDER_LOCK_WAIT
    until Sidekiq.redis { |r| r.call("SET", key, token, "NX", "EX", FOLDER_LOCK_TTL.to_i) } == "OK"
      raise IntegrationProvider::Transient, "folders are being created" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

      sleep 0.1
    end
    begin
      yield
    ensure
      Sidekiq.redis { |r| r.call("GET", key) == token && r.call("DEL", key) }
    end
  end

  # H8 — one-way: a deletion in CapHive is recorded, the copy is kept
  def deleted(document)
    link = self.class.link_for(@connection, document)
    return skipped("Deleted in CapHive; it was never copied") unless link

    when_deleted = document.deleted_at ? " on #{I18n.l(document.deleted_at.to_date)}" : ""
    skipped("Deleted in CapHive#{when_deleted}; the copy in #{@label} is kept")
  end

  def skip_owner_gone!
    raise IntegrationProvider::Rejected.new("owner gone", plain: "The document's fund or investor no longer exists in CapHive")
  end

  def mime(document) = document.file&.mime_type.presence || "application/octet-stream"
  def link_name(_link, placement) = placement.filename

  def display(root, placement, name)
    ([root["path"].presence || root["location_name"]] + placement.folders + [name]).compact_blank.join(" / ").truncate(250)
  end

  def written(detail) = { written: 1, detail: }
  def skipped(detail, link: nil) = { skipped: 1, detail: }.tap { link&.update_columns(last_synced_at: Time.current) }
end
