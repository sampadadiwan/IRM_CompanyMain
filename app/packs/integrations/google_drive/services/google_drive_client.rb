# The Google Drive API v3, for My Drive and shared drives (document-storage-sync ⑤). Uses only the Faraday
# connection it is given (the network, or the simulated Drive). Every request passes supportsAllDrives, so a shared
# drive's folders work as My Drive's do. Folder and file names reach Drive's query language only quoted and escaped.
# Worked examples GD H1–H5, E1–E6, X1–X4.
#
# Uploads: up to 5 MB one multipart request; larger files a resumable session in 4 MB chunks (multiples of
# 256 KiB, as Drive requires), each answered 308 until the last. A new version is the same file's media replaced
# (Drive keeps the previous one as a revision).
class GoogleDriveClient < DocumentStorageClient
  API = "https://www.googleapis.com/drive/v3".freeze
  UPLOAD = "https://www.googleapis.com/upload/drive/v3".freeze
  UPLOAD_HOST = "www.googleapis.com".freeze
  FOLDER = "application/vnd.google-apps.folder".freeze
  ALL_DRIVES = { "supportsAllDrives" => "true" }.freeze
  PAGE = 200

  self.simple_upload_max = 5.megabytes
  self.chunk_size = 16 * 256.kilobytes

  # The signed-in user: { displayName, emailAddress, permissionId }
  def about = json(:get, "#{API}/about", params: { "fields" => "user(displayName,emailAddress,permissionId)" }).last["user"].to_h

  # My Drive and the shared drives the user can reach: [{id, name}]
  def locations
    drives = []
    token = nil
    5.times do
      body = json(:get, "#{API}/drives", params: { "pageSize" => 100, "pageToken" => token }.compact).last
      drives.concat(Array(body["drives"]).map { |d| { "id" => d["id"].to_s, "name" => "#{d['name']} (shared drive)" } })
      token = body["nextPageToken"].presence
      break unless token
    end
    [{ "id" => "root", "name" => "My Drive" }] + drives
  end

  # Subfolders of a folder (a location's top is its own id: "root" or the shared drive's id): [{id, name}]
  def folders(_location_id, folder_id)
    list("'#{escape(folder_id)}' in parents and mimeType = '#{FOLDER}' and trashed = false").map { |f| { "id" => f["id"].to_s, "name" => f["name"].to_s } }
  end

  # A folder's name (nil when gone or in the trash); a location's top answers ""
  def folder_name(location_id, folder_id)
    return "" if folder_id == location_id

    status, file = json(:get, "#{API}/files/#{seg(folder_id)}", params: ALL_DRIVES.merge("fields" => "id,name,mimeType,trashed"), ok: [404])
    status == 404 || file["trashed"] || file["mimeType"] != FOLDER ? nil : file["name"].to_s
  end

  def child_folder(parent_id, name) = child(parent_id, name, "mimeType = '#{FOLDER}'")
  def child_file(parent_id, name) = child(parent_id, name, "mimeType != '#{FOLDER}'")

  def create_folder(parent_id, name)
    json(:post, "#{API}/files", params: ALL_DRIVES.merge("fields" => "id"), body: { name:, mimeType: FOLDER, parents: [parent_id] }).last["id"].to_s
  end

  def file_exists?(file_id)
    status, file = json(:get, "#{API}/files/#{seg(file_id)}", params: ALL_DRIVES.merge("fields" => "id,trashed,mimeType"), ok: [404])
    status == 200 && !file["trashed"] && file["mimeType"] != FOLDER
  end

  # GD H1, H3 — a new file in the folder; @return its id
  def upload_new(parent_id:, name:, io:, size:, mime:)
    metadata = { name:, parents: [parent_id] }
    return resumable(:post, "#{UPLOAD}/files", metadata, io, size, mime) if size > simple_upload_max

    boundary = "caphive-#{SecureRandom.hex(12)}"
    body = multipart(boundary, metadata, read_all(io), mime)
    response = request(:post, "#{UPLOAD}/files", body:, params: ALL_DRIVES.merge("uploadType" => "multipart", "fields" => "id"),
                                                 headers: { "Content-Type" => "multipart/related; boundary=#{boundary}" })
    parse(response.body)["id"].to_s
  end

  # GD H5 — the same file's content replaced; Drive keeps the old content as a revision
  def upload_version(file_id:, io:, size:, mime:)
    if size > simple_upload_max
      resumable(:patch, "#{UPLOAD}/files/#{seg(file_id)}", {}, io, size, mime)
      return file_id
    end

    request(:patch, "#{UPLOAD}/files/#{seg(file_id)}", body: read_all(io), params: ALL_DRIVES.merge("uploadType" => "media", "fields" => "id"),
                                                       headers: { "Content-Type" => mime })
    file_id
  end

  # Starts a resumable upload; @return the session URI Drive answers in Location (GD H4)
  def start_resumable(method, url, metadata, size, mime)
    response = request(method, url, body: metadata.to_json, params: ALL_DRIVES.merge("uploadType" => "resumable", "fields" => "id"),
                                    headers: { "Content-Type" => "application/json; charset=UTF-8", "X-Upload-Content-Type" => mime,
                                               "X-Upload-Content-Length" => size.to_s })
    response.headers["Location"].to_s
  end

  private

  def resumable(method, url, metadata, io, size, mime)
    session = start_resumable(method, url, metadata, size, mime)
    host = URI.parse(session).host.to_s
    rejected!("upload url host #{host}", "Google Drive returned an upload address CapHive doesn't trust") unless host == UPLOAD_HOST

    file = nil
    each_chunk(io, size) do |chunk, offset|
      response = request(:put, session, body: chunk, ok: [308],
                                        headers: { "Content-Length" => chunk.bytesize.to_s,
                                                   "Content-Range" => "bytes #{offset}-#{offset + chunk.bytesize - 1}/#{size}" })
      file = parse(response.body) unless response.status == 308
    end
    file&.dig("id").presence&.to_s || rejected!("resumable upload ended without a file", "Google Drive didn't finish the upload")
  rescue URI::InvalidURIError
    rejected!("bad upload url", "Google Drive returned an upload address CapHive doesn't trust")
  end

  def child(parent_id, name, type_clause)
    list("name = '#{escape(name)}' and '#{escape(parent_id)}' in parents and #{type_clause} and trashed = false",
         order: "createdTime").first&.dig("id")&.to_s
  end

  # Every page of a files.list query (at most 10)
  def list(query, order: "name")
    files = []
    token = nil
    10.times do
      params = ALL_DRIVES.merge("q" => query, "fields" => "nextPageToken,files(id,name,mimeType)", "pageSize" => PAGE.to_s, "orderBy" => order,
                                "includeItemsFromAllDrives" => "true", "corpora" => "allDrives")
      params["pageToken"] = token if token
      body = json(:get, "#{API}/files", params:).last
      files.concat(Array(body["files"]))
      token = body["nextPageToken"].presence
      break unless token
    end
    files
  end

  def multipart(boundary, metadata, content, mime)
    "--#{boundary}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n#{metadata.to_json}\r\n--#{boundary}\r\n" \
    "Content-Type: #{mime}\r\n\r\n".b << content.b << "\r\n--#{boundary}--".b
  end

  # Drive's query language: a quoted string escapes \ and '
  def escape(value) = value.to_s.gsub("\\", "\\\\\\\\").gsub("'", "\\\\'")

  def seg(value) = ERB::Util.url_encode(value.to_s)

  def vendor_label = "Google Drive"

  # Drive answers { error: { code, message, errors: [{ reason }] } } (design ⑤ table)
  def classify!(response)
    error = parse_error(response)["error"] || {}
    reason = Array(error["errors"]).first&.dig("reason").to_s
    message = "#{response.status} #{reason}: #{error['message']}"
    case response.status
    when 401 then refused!(message)
    when 403
      transient!(response, message) if %w[userRateLimitExceeded rateLimitExceeded sharingRateLimitExceeded].include?(reason) # GD E5
      rejected!(message, "Google Drive storage is full") if reason == "storageQuotaExceeded"
      refused!(message) # GD X1 — the folder's permission was removed, or the app's access revoked
    when 404 then rejected!(message, "Google Drive couldn't find the folder or file (it may have been moved or deleted)")
    when 429, 500..599 then transient!(response, message)
    end
    rejected!(message, "Google Drive rejected the request (#{reason.presence || response.status})")
  end
end
