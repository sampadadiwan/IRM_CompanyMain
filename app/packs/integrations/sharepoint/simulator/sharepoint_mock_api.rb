# Microsoft Graph's drive API and Microsoft's token endpoint, mocked in process for simulated SharePoint / OneDrive
# connections (document-storage-sync ⑧). Only what SharepointClient and SharepointProvider call, with Graph's URLs,
# driveItem shapes, error bodies ({ error: { code, message } }), Retry-After on throttling, path addressing
# (items/{parent}:/{name}:) and resumable upload sessions whose chunks go to the tenant's SharePoint host.
# Worked examples SP E2, E4, E5, X1–X4.
class SharepointMockApi < DocumentStorageMockApi
  LOGIN = "login.microsoftonline.com".freeze
  GRAPH = "graph.microsoft.com".freeze
  UPLOAD = "simulated.sharepoint.com".freeze
  HOSTS = [LOGIN, GRAPH, UPLOAD].freeze
  CLIENT_ID = "simulated-sharepoint-client".freeze
  CLIENT_SECRET = "simulated-sharepoint-secret".freeze
  TENANT_NAME = "Simulated Fund Co".freeze
  UPN = "alex.wilber@simulatedfund.onmicrosoft.com".freeze
  USER_ID = "8d2b8c6f-5c34-4a0e-9a8b-5e6f00000001".freeze
  PREFIX = "/v1.0".freeze

  def hosts = HOSTS

  private

  def route(request)
    return token(request) if request.host == LOGIN && request.post? && request.path.end_with?("/oauth2/v2.0/token")
    return error(404, "itemNotFound", "The resource could not be found.") if request.host == LOGIN
    return upload_chunk(request) if request.host == UPLOAD
    return error(401, "InvalidAuthenticationToken", "Access token is empty or invalid.") unless live_token?(request)

    api(request, request.path.delete_prefix(PREFIX))
  end

  def api(request, path)
    case [request.request_method, path]
    in ["GET", "/me"] then json(200, id: USER_ID, displayName: "Alex Wilber", userPrincipalName: UPN, mail: UPN)
    in ["GET", "/me/drive"] then own_drive
    in ["GET", "/sites"] then sites
    in ["GET", %r{\A/sites/(?<site>[^/]+)/drives\z}] then site_drives(decode(Regexp.last_match(:site)))
    in ["GET" | "POST" | "PUT", %r{\A/drives/(?<drive>[^/]+)/items/(?<rest>.+)\z}]
      item_api(request, decode(Regexp.last_match(:drive)), Regexp.last_match(:rest))
    else error(400, "invalidRequest", "Invalid request")
    end
  end

  # items/{id}, items/{id}/children, items/{id}/content, items/{id}/createUploadSession,
  # items/{parent}:/{name}:, items/{parent}:/{name}:/content, items/{parent}:/{name}:/createUploadSession
  def item_api(request, drive_id, rest)
    return error(404, "itemNotFound", "The drive could not be found.") unless drive.find("drives", drive_id)

    if (m = rest.match(%r{\A(?<parent>[^/:]+):/(?<name>[^:]+):(?<action>/content|/createUploadSession)?\z}))
      parent = resolve(drive_id, decode(m[:parent]))
      return error(404, "itemNotFound", "The parent item could not be found.") unless parent

      name = decode(m[:name])
      case [request.request_method, m[:action]]
      in ["GET", nil] then by_path(drive_id, parent, name)
      in ["PUT", "/content"] then put_new(request, drive_id, parent, name)
      in ["POST", "/createUploadSession"] then new_session(request, drive_id, parent:, name:)
      else error(405, "invalidRequest", "Method not allowed")
      end
    else
      m = rest.match(%r{\A(?<id>[^/]+)(?<action>/children|/content|/createUploadSession)?\z})
      return error(400, "invalidRequest", "Invalid request") unless m

      id = resolve(drive_id, decode(m[:id]))
      return error(404, "itemNotFound", "The resource could not be found.") unless id

      case [request.request_method, m[:action]]
      in ["GET", nil] then item(drive_id, id)
      in ["GET", "/children"] then children(drive_id, id)
      in ["POST", "/children"] then create_folder(request, drive_id, id)
      in ["PUT", "/content"] then put_version(request, id)
      in ["POST", "/createUploadSession"] then new_session(request, drive_id, file_id: id)
      else error(405, "invalidRequest", "Method not allowed")
      end
    end
  end

  # ── OAuth ───────────────────────────────────────────────────────────────────────────────────────

  def token(request)
    params = request.POST
    return oauth_error("invalid_client", "AADSTS7000215: Invalid client secret provided.") unless
      params["client_id"] == CLIENT_ID && params["client_secret"] == CLIENT_SECRET

    case params["grant_type"]
    when "authorization_code"
      payload = IntegrationSimulatedConsent.redeem!("sharepoint", params["code"].to_s)
      return oauth_error("invalid_grant", "AADSTS70008: The provided authorization code has expired.") unless
        payload && payload["redirect_uri"] == params["redirect_uri"]

      tokens
    when "refresh_token"
      live = @connection&.credentials_hash&.dig("refresh_token")
      return oauth_error("invalid_grant", "AADSTS700082: The refresh token has expired.") unless live.present? && secure_eq(params["refresh_token"], live)

      tokens
    else oauth_error("unsupported_grant_type", "AADSTS70003: The app requested an unsupported grant type.")
    end
  end

  # Microsoft rotates the refresh token on each use
  def tokens
    json(200, token_type: "Bearer", scope: "User.Read Files.ReadWrite.All Sites.ReadWrite.All profile openid email",
              expires_in: 3599, access_token: new_token("eyJ0eXAi"), refresh_token: new_token("0.AQ"))
  end

  def oauth_error(code, description) = json(400, error: code, error_description: description, error_codes: [70_008])

  # ── Drives ──────────────────────────────────────────────────────────────────────────────────────

  def own_drive
    record = drive.records("drives").find { |d| d.fields["name"] == "OneDrive" }
    return error(404, "itemNotFound", "The user's OneDrive could not be found.") unless record

    json(200, drive_json(record))
  end

  def libraries = drive.records("drives").select { |d| d.fields["drive_type"] == "documentLibrary" }
  def site_id(name) = "#{UPLOAD},#{Digest::UUID.uuid_v5(Digest::UUID::DNS_NAMESPACE, name.to_s)},#{Digest::UUID.uuid_v5(Digest::UUID::URL_NAMESPACE, name.to_s)}"

  def sites
    names = libraries.map { |d| d.fields["site"].presence || "Documents" }.uniq.sort
    json(200, value: names.map { |name| { id: site_id(name), displayName: name, webUrl: "https://#{UPLOAD}/sites/#{name.parameterize}" } })
  end

  def site_drives(site)
    drives = libraries.select { |d| site_id(d.fields["site"].presence || "Documents") == site }
    return error(404, "itemNotFound", "The site could not be found.") if drives.empty?

    json(200, value: drives.map { |d| drive_json(d) })
  end

  def drive_json(record)
    { id: record.external_id, name: record.fields["name"].to_s.split(" / ").last, driveType: record.fields["drive_type"],
      owner: { user: { displayName: "Alex Wilber" } }, quota: { total: 1_099_511_627_776, used: 0, state: "normal" } }
  end

  # ── Items ───────────────────────────────────────────────────────────────────────────────────────

  # "root" and "root:<drive>" are the library's top; any other id must be a live folder or file of this drive
  def resolve(drive_id, id)
    return "root:#{drive_id}" if ["root", "root:#{drive_id}"].include?(id)

    record = drive.find("folders", id) || drive.find("files", id)
    record && record.fields["drive_id"] == drive_id ? id : nil
  end

  def item(drive_id, id)
    return json(200, root_json(drive_id)) if id.start_with?("root:")

    record = drive.find("folders", id) || drive.find("files", id)
    json(200, item_json(record))
  end

  def by_path(_drive_id, parent, name)
    record = drive.any_child(parent, name)
    record ? json(200, item_json(record)) : error(404, "itemNotFound", "The resource could not be found.")
  end

  def children(_drive_id, id)
    items = drive.children("folders", id) + drive.children("files", id)
    json(200, "@odata.context" => "https://#{GRAPH}/v1.0/$metadata#Collection(driveItem)", value: items.map { |r| item_json(r) })
  end

  def create_folder(request, drive_id, parent)
    body = json_body(request)
    name = body["name"].to_s
    return error(400, "invalidRequest", "Invalid request: name is required") if name.blank?
    return error(400, "invalidRequest", "The name contains characters that aren't allowed.") if name.match?(%r{["*:<>?/\\|]})

    if drive.any_child(parent, name)
      return error(409, "nameAlreadyExists", "The specified item name already exists.") if body["@microsoft.graph.conflictBehavior"] == "fail"

      name = "#{name} 1"
    end
    json(201, item_json(drive.create_folder(parent, name, "drive_id" => drive_id)))
  rescue IntegrationSimulatorSchema::Invalid => e
    error(400, "invalidRequest", e.message)
  end

  # SP H1, E4 — a new file of up to 250 MB in one request; conflictBehavior=fail refuses a used name (409)
  def put_new(request, drive_id, parent, name)
    return error(409, "nameAlreadyExists", "The specified item name already exists.") if
      request.GET["@microsoft.graph.conflictBehavior"] == "fail" && drive.any_child(parent, name)
    return error(400, "invalidRequest", "The name contains characters that aren't allowed.") if name.match?(%r{["*:<>?/\\|]})

    content = body_bytes(request)
    json(201, item_json(drive.create_file(parent, name, content, request.content_type, "drive_id" => drive_id)))
  rescue IntegrationSimulatorSchema::Invalid => e
    error(400, "invalidRequest", e.message)
  end

  # SP H5 — a new version of a file
  def put_version(request, id)
    file = drive.find("files", id)
    return error(400, "invalidRequest", "Content can only be written to a file.") unless file

    content = body_bytes(request)
    json(200, item_json(drive.add_version(file, size: content.bytesize, sha256: Digest::SHA256.hexdigest(content), mime: request.content_type)))
  end

  # SP H4 — an upload session; its uploadUrl is on the tenant's SharePoint host and needs no token
  def new_session(request, drive_id, parent: nil, name: nil, file_id: nil)
    item = json_body(request)["item"] || {}
    return error(409, "nameAlreadyExists", "The specified item name already exists.") if parent && drive.any_child(parent, name) && item["@microsoft.graph.conflictBehavior"] == "fail"
    return error(400, "invalidRequest", "Content can only be written to a file.") if file_id && !drive.find("files", file_id)

    session = drive.write("upload_sessions", { "drive_id" => drive_id, "parent_id" => parent, "name" => name, "file_id" => file_id,
                                               "received" => "0", "chunks" => "0" }.compact)
    json(200, uploadUrl: "https://#{UPLOAD}/_api/v2.0/drives/#{drive_id}/items/uploadSession?guid=#{session.external_id}",
              expirationDateTime: 1.day.from_now.utc.iso8601, nextExpectedRanges: ["0-"])
  rescue IntegrationSimulatorSchema::Invalid => e
    error(400, "invalidRequest", e.message)
  end

  # A chunk: Content-Range must continue where the last ended; the last one creates the file or its new version
  def upload_chunk(request)
    session = drive.find("upload_sessions", request.GET["guid"].to_s)
    return error(404, "itemNotFound", "The upload session was not found.") unless session

    range = request.get_header("HTTP_CONTENT_RANGE").to_s.match(%r{\Abytes (\d+)-(\d+)/(\d+)\z})
    return error(400, "invalidRange", "Missing or invalid Content-Range header.") unless range

    first, last, total = range.captures.map(&:to_i)
    content = body_bytes(request)
    received = session.fields["received"].to_i
    return error(416, "invalidRange", "The uploaded fragment overlaps data already received.") unless first == received && last - first + 1 == content.bytesize

    digest = Digest::SHA256.hexdigest("#{session.fields['digest']}#{Digest::SHA256.hexdigest(content)}")
    fields = session.fields.merge("received" => (last + 1).to_s, "chunks" => (session.fields["chunks"].to_i + 1).to_s, "size" => total.to_s,
                                  "digest" => digest)
    session.update!(fields:)
    return json(202, expirationDateTime: 1.day.from_now.utc.iso8601, nextExpectedRanges: ["#{last + 1}-"]) if last + 1 < total

    finish_session(session, total, digest)
  end

  def finish_session(session, total, digest)
    session.update!(deleted_at: Time.current)
    if (file = session.fields["file_id"].presence && drive.find("files", session.fields["file_id"]))
      return json(200, item_json(drive.add_version(file, size: total, sha256: digest)))
    end

    file = drive.write("files", { "name" => session.fields["name"], "parent_id" => session.fields["parent_id"], "drive_id" => session.fields["drive_id"],
                                  "size" => total.to_s, "sha256" => digest, "mime_type" => "application/octet-stream", "version" => "1" })
    json(201, item_json(file))
  end

  def root_json(drive_id)
    { id: "root:#{drive_id}", name: "root", root: {}, folder: { childCount: drive.children("folders", "root:#{drive_id}").size },
      parentReference: { driveId: drive_id } }
  end

  def item_json(record)
    base = { id: record.external_id, name: record.fields["name"], createdDateTime: record.created_at.utc.iso8601,
             lastModifiedDateTime: record.updated_at.utc.iso8601, eTag: "\"{#{record.external_id}},#{record.fields['version'] || 1}\"",
             webUrl: "https://#{UPLOAD}/#{record.fields['name'].to_s.parameterize}",
             parentReference: { driveId: record.fields["drive_id"], id: record.fields["parent_id"] } }
    if record.record_type == "folders"
      base.merge(folder: { childCount: drive.children("folders", record.external_id).size + drive.children("files", record.external_id).size })
    else
      base.merge(size: record.fields["size"].to_i, file: { mimeType: record.fields["mime_type"], hashes: { sha256Hash: record.fields["sha256"].to_s.upcase } })
    end
  end

  def error(status, code, message, headers = {})
    json(status, { error: { code:, message:, innerError: { "request-id" => SecureRandom.uuid, date: Time.current.utc.iso8601 } } }, headers)
  end

  # Faults in Graph's own words: a revoked permission (403), throttling with Retry-After, the service down,
  # a name refused
  def fault_response(_request, fault)
    case fault["kind"]
    when "refused" then error(403, "accessDenied", "Access denied. You do not have permission to perform this action or access this resource.")
    when "rate_limited" then error(429, "activityLimitReached", "The request has been throttled", "Retry-After" => "2")
    when "unavailable" then error(503, "serviceNotAvailable", "The service is not available. Try the request again after a delay.", "Retry-After" => "1")
    else error(400, "invalidRequest", "The name #{fault['field'].presence || 'given'} contains characters that aren't allowed.")
    end
  end
end
