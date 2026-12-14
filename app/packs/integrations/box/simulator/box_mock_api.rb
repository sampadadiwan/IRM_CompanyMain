# Box's Content API and OAuth endpoints, mocked in process for simulated Box connections (document-storage-sync ⑧).
# Only what BoxClient and BoxProvider call, with Box's URLs, item shapes, error bodies ({ type: "error", status,
# code, message, context_info }), 409 item_name_in_use naming the conflicting item, form uploads on upload.box.com
# and chunked upload sessions checked by SHA-1 digests. Names are unique in a folder without regard to case.
# Worked examples BX E2, E4, X1–X3.
class BoxMockApi < DocumentStorageMockApi
  API_HOST = "api.box.com".freeze
  UPLOAD_HOST = "upload.box.com".freeze
  HOSTS = [API_HOST, UPLOAD_HOST].freeze
  CLIENT_ID = "simulatedboxclient0000000000000".freeze
  CLIENT_SECRET = "simulatedboxsecret0000000000000".freeze
  LOGIN = "ops@simulatedfund.example.com".freeze
  USER_ID = "19700001".freeze
  ROOT = "0".freeze

  def hosts = HOSTS

  private

  def route(request)
    path = request.path
    return oauth(request) if request.host == API_HOST && path.start_with?("/oauth2/")
    return error(401, "unauthorized", "Unauthorized") unless live_token?(request)
    return upload_api(request, path.delete_prefix("/api/2.0")) if request.host == UPLOAD_HOST

    case [request.request_method, path.delete_prefix("/2.0")]
    in ["GET", "/users/me"] then json(200, type: "user", id: USER_ID, name: "Fund Operations", login: LOGIN, status: "active")
    in ["GET", %r{\A/folders/(?<id>\d+)/items\z}] then folder_items(request, Regexp.last_match(:id))
    in ["GET", %r{\A/folders/(?<id>\d+)\z}] then get_folder(Regexp.last_match(:id))
    in ["POST", "/folders"] then create_folder(request)
    in ["GET", %r{\A/files/(?<id>\d+)\z}] then get_file(Regexp.last_match(:id))
    else error(404, "not_found", "Not Found")
    end
  end

  def upload_api(request, path)
    case [request.request_method, path]
    in ["POST", "/files/content"] then form_upload(request, nil)
    in ["POST", %r{\A/files/(?<id>\d+)/content\z}] then form_upload(request, Regexp.last_match(:id))
    in ["POST", "/files/upload_sessions"] then new_session(request, nil)
    in ["POST", %r{\A/files/(?<id>\d+)/upload_sessions\z}] then new_session(request, Regexp.last_match(:id))
    in ["PUT", %r{\A/files/upload_sessions/(?<id>[\w-]+)\z}] then upload_part(request, Regexp.last_match(:id))
    in ["POST", %r{\A/files/upload_sessions/(?<id>[\w-]+)/commit\z}] then commit(request, Regexp.last_match(:id))
    else error(404, "not_found", "Not Found")
    end
  end

  # ── OAuth ───────────────────────────────────────────────────────────────────────────────────────

  def oauth(request)
    params = request.POST
    return json(400, error: "invalid_client", error_description: "The client credentials are invalid") unless
      params["client_id"] == CLIENT_ID && params["client_secret"] == CLIENT_SECRET
    return json(200, {}) if request.path == "/oauth2/revoke"

    case params["grant_type"]
    when "authorization_code"
      payload = IntegrationSimulatedConsent.redeem!("box", params["code"].to_s)
      return json(400, error: "invalid_grant", error_description: "Auth code doesn't exist or is invalid for the client") unless
        payload && payload["redirect_uri"] == params["redirect_uri"]
    when "refresh_token"
      live = @connection&.credentials_hash&.dig("refresh_token")
      return json(400, error: "invalid_grant", error_description: "Refresh token has expired") unless live.present? && secure_eq(params["refresh_token"], live)
    else return json(400, error: "unsupported_grant_type", error_description: "Grant type is not supported")
    end
    # Box rotates the refresh token on every use
    json(200, access_token: new_token("T9cE5asGnuyYCCqIZFoWjFHvNbvVqHjl"), expires_in: 3600, token_type: "bearer",
              refresh_token: new_token("J7rxTiWOHMoSC1isKZKBZWizoRXjkQzig5C6jFgCVJ9bUnsUfGMinKBDLZWP9BgR"), restricted_to: [])
  end

  # ── Folders and files ───────────────────────────────────────────────────────────────────────────

  def folder?(id) = id.to_s == ROOT || drive.find("folders", id).present?

  def folder_items(request, id)
    return error(404, "not_found", "Not Found", context_info: { errors: [{ reason: "invalid_parameter", name: "folder" }] }) unless folder?(id)

    items = drive.children("folders", id) + drive.children("files", id)
    limit = request.GET.fetch("limit", 100).to_i.clamp(1, 1000)
    offset = request.GET["offset"].to_i
    json(200, total_count: items.size, entries: items.drop(offset).first(limit).map { |r| mini(r) }, offset:, limit:,
              order: [{ by: "type", direction: "ASC" }, { by: "name", direction: "ASC" }])
  end

  def get_folder(id)
    return json(200, type: "folder", id: ROOT, name: "All Files", item_status: "active") if id == ROOT

    record = drive.find("folders", id)
    record ? json(200, full(record)) : error(404, "not_found", "Not Found")
  end

  def get_file(id)
    record = drive.find("files", id)
    record ? json(200, full(record)) : error(404, "not_found", "Not Found")
  end

  def create_folder(request)
    body = json_body(request)
    parent = body.dig("parent", "id").to_s
    name = body["name"].to_s
    return error(404, "not_found", "Not Found") unless folder?(parent)
    return error(400, "bad_request", "Bad Request", context_info: { errors: [{ reason: "invalid_parameter", name: "name" }] }) if invalid_name?(name)

    existing = drive.any_child(parent, name)
    return conflict(existing) if existing

    json(201, full(drive.create_folder(parent, name)))
  rescue IntegrationSimulatorSchema::Invalid => e
    error(400, "bad_request", e.message)
  end

  def invalid_name?(name) = name.blank? || name.match?(%r{[/\\]}) || name.in?(%w[. ..]) || name != name.strip || name.length > 255

  # attributes (JSON) then file, as multipart/form-data
  def form_upload(request, file_id)
    boundary = request.content_type.to_s[/boundary=([^;]+)/, 1]
    parts = boundary ? body_bytes(request).split("--#{boundary}".b).filter_map { |p| form_part(p) }.to_h : {}
    return error(400, "bad_request", "API upload did not contain a file part") unless parts["file"]

    attributes = JSON.parse(parts["attributes"].to_s.force_encoding(Encoding::UTF_8).presence || "{}")
    content = parts["file"]
    if file_id
      file = drive.find("files", file_id)
      return error(404, "not_found", "Not Found") unless file

      return json(201, total_count: 1, entries: [full(drive.add_version(file, size: content.bytesize, sha256: Digest::SHA256.hexdigest(content)))])
    end

    parent = attributes.dig("parent", "id").to_s
    name = attributes["name"].to_s
    return error(404, "not_found", "Not Found") unless folder?(parent)
    return error(400, "bad_request", "Bad Request") if invalid_name?(name)

    existing = drive.any_child(parent, name)
    return conflict(existing) if existing

    json(201, total_count: 1, entries: [full(drive.create_file(parent, name, content, "application/octet-stream"))])
  rescue JSON::ParserError
    error(400, "bad_request", "Invalid attributes")
  rescue IntegrationSimulatorSchema::Invalid => e
    error(400, "bad_request", e.message)
  end

  def form_part(part)
    head, sep, body = part.partition("\r\n\r\n".b)
    return nil if sep.empty?

    name = head[/name="([^"]+)"/, 1]
    name && [name, body.delete_suffix("\r\n".b)]
  end

  def new_session(request, file_id)
    body = json_body(request)
    size = body["file_size"].to_i
    return error(400, "bad_request", "file_size is required") unless size.positive?

    if file_id
      return error(404, "not_found", "Not Found") unless drive.find("files", file_id)
    else
      parent = body["folder_id"].to_s
      return error(404, "not_found", "Not Found") unless folder?(parent)

      existing = drive.any_child(parent, body["file_name"].to_s)
      return conflict(existing) if existing
    end
    part_size = BoxClient.chunk_size
    session = drive.write("upload_sessions", { "parent_id" => body["folder_id"], "name" => body["file_name"], "file_id" => file_id,
                                               "size" => size.to_s, "part_size" => part_size.to_s, "received" => "0", "chunks" => "0" }.compact_blank)
    base = "https://#{UPLOAD_HOST}/api/2.0/files/upload_sessions/#{session.external_id}"
    json(201, type: "upload_session", id: session.external_id, part_size:, total_parts: (size.to_f / part_size).ceil, num_parts_processed: 0,
              session_expires_at: 1.day.from_now.utc.iso8601,
              session_endpoints: { upload_part: base, commit: "#{base}/commit", abort: base, list_parts: "#{base}/parts", status: base })
  rescue IntegrationSimulatorSchema::Invalid => e
    error(400, "bad_request", e.message)
  end

  def upload_part(request, id)
    session = drive.find("upload_sessions", id)
    return error(404, "not_found", "Upload session not found") unless session

    content = body_bytes(request)
    digest = request.get_header("HTTP_DIGEST").to_s.delete_prefix("sha=")
    return error(412, "sha1_mismatch", "The digest of the part doesn't match its content") unless digest == Digest::SHA1.base64digest(content)

    range = request.get_header("HTTP_CONTENT_RANGE").to_s.match(%r{\Abytes (\d+)-(\d+)/(\d+)\z})
    first = range && range[1].to_i
    return error(416, "range_not_satisfiable", "The part's range doesn't continue the upload") unless range && first == session.fields["received"].to_i

    running = Digest::SHA256.hexdigest("#{session.fields['digest']}#{Digest::SHA256.hexdigest(content)}")
    session.update!(fields: session.fields.merge("received" => (range[2].to_i + 1).to_s, "chunks" => (session.fields["chunks"].to_i + 1).to_s,
                                                 "digest" => running))
    json(200, part: { part_id: SecureRandom.hex(4).upcase, offset: first, size: content.bytesize, sha1: Digest::SHA1.hexdigest(content) })
  end

  def commit(request, id)
    session = drive.find("upload_sessions", id)
    return error(404, "not_found", "Upload session not found") unless session

    parts = Array(json_body(request)["parts"])
    return error(400, "bad_request", "Parts are missing") unless parts.size == session.fields["chunks"].to_i && session.fields["received"].to_i == session.fields["size"].to_i

    session.update!(deleted_at: Time.current)
    size = session.fields["size"].to_i
    digest = session.fields["digest"]
    if (file_id = session.fields["file_id"]).present?
      return json(201, total_count: 1, entries: [full(drive.add_version(drive.find("files", file_id), size:, sha256: digest))])
    end

    file = drive.write("files", { "name" => session.fields["name"], "parent_id" => session.fields["parent_id"], "size" => size.to_s,
                                  "sha256" => digest, "mime_type" => "application/octet-stream", "version" => "1" })
    json(201, total_count: 1, entries: [full(file)])
  end

  def mini(record)
    { type: record.record_type == "folders" ? "folder" : "file", id: record.external_id, name: record.fields["name"],
      etag: (record.fields["version"].to_i - 1).clamp(0, nil).to_s }
  end

  def full(record)
    base = mini(record).merge(item_status: "active", created_at: record.created_at.utc.iso8601, modified_at: record.updated_at.utc.iso8601,
                              parent: { type: "folder", id: record.fields["parent_id"] })
    return base if record.record_type == "folders"

    base.merge(size: record.fields["size"].to_i, sha1: Digest::SHA1.hexdigest(record.fields["sha256"].to_s),
               file_version: { type: "file_version", id: "#{record.external_id}#{record.fields['version']}" })
  end

  def conflict(existing)
    error(409, "item_name_in_use", "Item with the same name already exists", context_info: { conflicts: [mini(existing)] })
  end

  def error(status, code, message, context_info: nil, headers: {})
    body = { type: "error", status:, code:, message:, request_id: SecureRandom.hex(6) }
    body[:context_info] = context_info if context_info
    json(status, body, headers)
  end

  def fault_response(_request, fault)
    case fault["kind"]
    when "refused" then error(403, "access_denied_insufficient_permissions", "Access denied - insufficient permission")
    when "rate_limited" then error(429, "rate_limit_exceeded", "Request rate limit exceeded, please try again later", headers: { "Retry-After" => "2" })
    when "unavailable" then error(503, "unavailable", "Unavailable", headers: { "Retry-After" => "1" })
    else error(400, "bad_request", "Bad Request", context_info: { errors: [{ reason: "invalid_parameter", name: fault["field"].presence || "name" }] })
    end
  end
end
