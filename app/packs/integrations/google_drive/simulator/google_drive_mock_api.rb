# The Google Drive API v3 and Google's OAuth endpoints, mocked in process for simulated Google Drive connections
# (document-storage-sync ⑧). Only what GoogleDriveClient and GoogleDriveProvider call, with Drive's URLs, file
# shapes, error bodies ({ error: { code, message, errors: [{ reason }] } }), the subset of its query language the
# client writes (name =, 'id' in parents, mimeType = / !=, trashed =, joined by and), multipart and resumable
# uploads (308 Resume Incomplete with Range). Names are case-sensitive and may repeat in a folder, as in Drive.
# Worked examples GD E2, E4, E5, X1–X4.
class GoogleDriveMockApi < DocumentStorageMockApi
  OAUTH = "oauth2.googleapis.com".freeze
  API = "www.googleapis.com".freeze
  HOSTS = [OAUTH, API].freeze
  CLIENT_ID = "simulated-google-client.apps.googleusercontent.com".freeze
  CLIENT_SECRET = "simulated-google-secret".freeze
  EMAIL = "ops@simulatedfund.example.com".freeze
  PERMISSION_ID = "04812345678901234567".freeze
  FOLDER = GoogleDriveClient::FOLDER
  QUOTED = "'((?:[^'\\\\]|\\\\.)*)'".freeze
  CLAUSES = {
    name: /\Aname\s*=\s*#{QUOTED}/o, parent: /\A#{QUOTED}\s+in\s+parents/o, mime: /\AmimeType\s*(!?=)\s*'([^']*)'/,
    trashed: /\Atrashed\s*=\s*(true|false)/
  }.freeze

  def hosts = HOSTS

  private

  def case_sensitive? = true

  def route(request)
    return oauth(request) if request.host == OAUTH
    return error(401, "authError", "Request had invalid authentication credentials.") unless live_token?(request)

    path = request.path
    case [request.request_method, path]
    in ["GET", "/drive/v3/about"] then json(200, kind: "drive#about", user: { kind: "drive#user", displayName: "Fund Operations",
                                                                              emailAddress: EMAIL, permissionId: PERMISSION_ID, me: true })
    in ["GET", "/drive/v3/drives"] then shared_drives
    in ["GET", "/drive/v3/files"] then list(request)
    in ["POST", "/drive/v3/files"] then create_folder(request)
    in ["GET", %r{\A/drive/v3/files/(?<id>[^/]+)\z}] then get_file(decode(Regexp.last_match(:id)))
    in ["POST", "/upload/drive/v3/files"] then upload(request, nil)
    in ["PATCH", %r{\A/upload/drive/v3/files/(?<id>[^/]+)\z}] then upload(request, decode(Regexp.last_match(:id)))
    in ["PUT", %r{\A/upload/drive/v3/files(?:/[^/]+)?\z}] then upload_chunk(request)
    else error(404, "notFound", "Not Found")
    end
  end

  # ── OAuth ───────────────────────────────────────────────────────────────────────────────────────

  def oauth(request)
    return json(200, {}) if request.post? && request.path == "/revoke"
    return json(404, error: "not_found") unless request.post? && request.path == "/token"

    params = request.POST
    return json(401, error: "invalid_client", error_description: "The OAuth client was not found.") unless
      params["client_id"] == CLIENT_ID && params["client_secret"] == CLIENT_SECRET

    case params["grant_type"]
    when "authorization_code"
      payload = IntegrationSimulatedConsent.redeem!("google_drive", params["code"].to_s)
      return json(400, error: "invalid_grant", error_description: "Bad Request") unless payload && payload["redirect_uri"] == params["redirect_uri"]

      json(200, access_token: new_token("ya29"), expires_in: 3599, refresh_token: new_token("1//0g"), scope: GoogleDriveProvider::SCOPES,
                token_type: "Bearer", id_token: "simulated.id.token")
    when "refresh_token"
      live = @connection&.credentials_hash&.dig("refresh_token")
      return json(400, error: "invalid_grant", error_description: "Token has been expired or revoked.") unless live.present? && secure_eq(params["refresh_token"], live)

      json(200, access_token: new_token("ya29"), expires_in: 3599, scope: GoogleDriveProvider::SCOPES, token_type: "Bearer")
    else json(400, error: "unsupported_grant_type", error_description: "Invalid grant_type")
    end
  end

  # ── Drives and files ────────────────────────────────────────────────────────────────────────────

  def shared_drives
    json(200, kind: "drive#driveList", drives: drive.records("drives").order(:id).map { |d| { kind: "drive#drive", id: d.external_id, name: d.fields["name"] } })
  end

  def list(request)
    clauses = parse_query(request.GET["q"].to_s)
    return error(400, "invalid", "Invalid Value", location: "q") unless clauses

    records = (clauses[:mime]&.first == "=" && clauses[:mime].last == FOLDER ? [] : drive.records("files").to_a) +
              (clauses[:mime]&.first == "!=" && clauses[:mime].last == FOLDER ? [] : drive.records("folders").to_a)
    records.select! { |r| r.fields["parent_id"].to_s == clauses[:parent] } if clauses[:parent]
    records.select! { |r| r.fields["name"].to_s == clauses[:name] } if clauses[:name]
    records.reject! { |r| r.fields["trashed"] == "true" } if clauses[:trashed] == "false"
    records.sort_by!(&:id) if request.GET["orderBy"].to_s.start_with?("createdTime")
    json(200, kind: "drive#fileList", incompleteSearch: false, files: records.first(1000).map { |r| file_json(r) })
  end

  # The clauses the client writes, joined by "and"; nil for anything else (Drive answers 400 Invalid Value)
  def parse_query(query)
    rest = query.strip
    out = {}
    until rest.empty?
      key, match = CLAUSES.lazy.map { |k, re| [k, rest.match(re)] }.find { |_, m| m }
      return nil unless match

      out[key] = case key
                 when :name, :parent then match[1].gsub(/\\(.)/, '\1')
                 when :mime then [match[1], match[2]]
                 else match[1]
                 end
      rest = match.post_match.strip
      rest = rest.delete_prefix("and").strip if rest.start_with?("and ")
    end
    out
  end

  def get_file(id)
    return json(200, file_json(nil, id: id)) if id == "root"

    record = drive.find("folders", id) || drive.find("files", id) || drive.find("drives", id)
    record ? json(200, file_json(record)) : error(404, "notFound", "File not found: #{id}.", location: "fileId")
  end

  def create_folder(request)
    body = json_body(request)
    parent = Array(body["parents"]).first.to_s
    return error(400, "invalid", "Invalid Value", location: "mimeType") unless body["mimeType"] == FOLDER
    return error(404, "notFound", "File not found: #{parent}.", location: "fileId") unless parent?(parent)

    json(200, file_json(drive.create_folder(parent, body["name"].to_s)))
  rescue IntegrationSimulatorSchema::Invalid => e
    error(400, "invalid", e.message)
  end

  def parent?(id) = id == "root" || drive.find("folders", id).present? || drive.find("drives", id).present?

  # multipart (metadata + content), media (content only, PATCH), or resumable (metadata, then chunks)
  def upload(request, file_id)
    case request.GET["uploadType"]
    when "multipart" then multipart(request)
    when "media" then media(request, file_id)
    when "resumable" then start_session(request, file_id)
    else error(400, "badContent", "Unsupported upload type")
    end
  end

  def multipart(request)
    boundary = request.content_type.to_s[/boundary=([^;]+)/, 1]
    parts = boundary ? body_bytes(request).split("--#{boundary}".b).filter_map { |part| split_part(part) } : []
    return error(400, "badContent", "Multipart request must contain metadata and media") unless parts.size == 2

    metadata = JSON.parse(parts.first.last.force_encoding(Encoding::UTF_8))
    parent = Array(metadata["parents"]).first.to_s.presence || "root"
    return error(404, "notFound", "File not found: #{parent}.", location: "fileId") unless parent?(parent)

    json(200, file_json(drive.create_file(parent, metadata["name"].to_s, parts.last.last, parts.last.first)))
  rescue JSON::ParserError
    error(400, "parseError", "Parse Error")
  rescue IntegrationSimulatorSchema::Invalid => e
    error(400, "invalid", e.message)
  end

  # [content type, body] of one multipart part, or nil for the preamble and the closing "--"
  def split_part(part)
    head, sep, body = part.partition("\r\n\r\n".b)
    return nil if sep.empty?

    [head[/Content-Type:\s*([^\r\n;]+)/i, 1].to_s, body.delete_suffix("\r\n".b)]
  end

  def media(request, file_id)
    file = drive.find("files", file_id)
    return error(404, "notFound", "File not found: #{file_id}.", location: "fileId") unless file

    content = body_bytes(request)
    json(200, file_json(drive.add_version(file, size: content.bytesize, sha256: Digest::SHA256.hexdigest(content), mime: request.content_type)))
  end

  def start_session(request, file_id)
    metadata = json_body(request)
    return error(404, "notFound", "File not found: #{file_id}.", location: "fileId") if file_id && !drive.find("files", file_id)

    parent = Array(metadata["parents"]).first.to_s.presence
    return error(404, "notFound", "File not found: #{parent}.", location: "fileId") if parent && !parent?(parent)

    session = drive.write("upload_sessions", { "parent_id" => parent, "name" => metadata["name"], "file_id" => file_id,
                                               "size" => request.get_header("HTTP_X_UPLOAD_CONTENT_LENGTH").to_s,
                                               "mime_type" => request.get_header("HTTP_X_UPLOAD_CONTENT_TYPE").to_s.first(100),
                                               "received" => "0", "chunks" => "0" }.compact_blank)
    path = file_id ? "/upload/drive/v3/files/#{file_id}" : "/upload/drive/v3/files"
    [200, { "Location" => "https://#{API}#{path}?uploadType=resumable&upload_id=#{session.external_id}", "Content-Type" => "text/plain" }, [""]]
  rescue IntegrationSimulatorSchema::Invalid => e
    error(400, "invalid", e.message)
  end

  def upload_chunk(request)
    session = drive.find("upload_sessions", request.GET["upload_id"].to_s)
    return error(404, "notFound", "Upload session not found") unless session

    range = request.get_header("HTTP_CONTENT_RANGE").to_s.match(%r{\Abytes (\d+)-(\d+)/(\d+)\z})
    return error(400, "badContent", "Invalid Content-Range") unless range

    first, last, total = range.captures.map(&:to_i)
    content = body_bytes(request)
    received = session.fields["received"].to_i
    return [308, { "Range" => "bytes=0-#{received - 1}" }, [""]] unless first == received && last - first + 1 == content.bytesize

    digest = Digest::SHA256.hexdigest("#{session.fields['digest']}#{Digest::SHA256.hexdigest(content)}")
    session.update!(fields: session.fields.merge("received" => (last + 1).to_s, "chunks" => (session.fields["chunks"].to_i + 1).to_s,
                                                 "size" => total.to_s, "digest" => digest))
    return [308, { "Range" => "bytes=0-#{last}", "Content-Type" => "text/plain" }, [""]] if last + 1 < total

    session.update!(deleted_at: Time.current)
    if (file_id = session.fields["file_id"]).present?
      file = drive.find("files", file_id)
      return json(200, file_json(drive.add_version(file, size: total, sha256: digest)))
    end

    json(200, file_json(drive.write("files", { "name" => session.fields["name"], "parent_id" => session.fields["parent_id"] || "root",
                                               "size" => total.to_s, "sha256" => digest, "mime_type" => session.fields["mime_type"].presence || "application/octet-stream",
                                               "version" => "1" })))
  end

  def file_json(record, id: nil)
    return { kind: "drive#file", id:, name: "My Drive", mimeType: FOLDER, parents: [], trashed: false } unless record

    folder = record.record_type != "files"
    base = { kind: "drive#file", id: record.external_id, name: record.fields["name"], mimeType: folder ? FOLDER : record.fields["mime_type"],
             parents: record.record_type == "drives" ? [] : [record.fields["parent_id"]], trashed: record.fields["trashed"] == "true",
             createdTime: record.created_at.utc.iso8601(3), modifiedTime: record.updated_at.utc.iso8601(3) }
    return base if folder

    base.merge(size: record.fields["size"].to_s, version: record.fields["version"].to_s, sha256Checksum: record.fields["sha256"].to_s,
               headRevisionId: "0B#{Digest::MD5.hexdigest("#{record.external_id}-#{record.fields['version']}").first(20)}")
  end

  def error(status, reason, message, location: nil, headers: {})
    detail = { domain: "global", reason:, message: }
    if location
      detail[:locationType] = "parameter"
      detail[:location] = location
    end
    json(status, { error: { code: status, message:, errors: [detail] } }, headers)
  end

  def fault_response(_request, fault)
    case fault["kind"]
    when "refused" then error(403, "insufficientFilePermissions", "The user does not have sufficient permissions for this file.")
    when "rate_limited" then error(403, "userRateLimitExceeded", "User Rate Limit Exceeded", headers: { "Retry-After" => "2" })
    when "unavailable" then error(503, "backendError", "Backend Error")
    else error(400, "invalid", "Invalid Value", location: fault["field"].presence || "name")
    end
  end
end
