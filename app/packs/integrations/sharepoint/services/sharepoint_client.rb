# Microsoft Graph's drive API, for SharePoint document libraries and OneDrive (document-storage-sync ⑤). Uses only
# the Faraday connection it is given (the network, or the simulated tenant). Every call is under
# https://graph.microsoft.com/v1.0 except the chunk uploads of a resumable upload session, which go to the
# uploadUrl Graph returns — accepted only on Microsoft's own hosts. Worked examples SP H1–H5, E1–E6, X1–X4.
#
# Uploads: up to 4 MB one PUT (…:/name:/content); larger files an upload session in 3.2 MB chunks (multiples of
# 320 KiB, as Graph requires) with Content-Range. A new version is a PUT to the item's own content.
class SharepointClient < DocumentStorageClient
  BASE = "https://graph.microsoft.com/v1.0".freeze
  UPLOAD_HOST = /(\A|\.)(sharepoint\.com|graph\.microsoft\.com|onedrive\.com|1drv\.com|sharepoint-df\.com)\z/
  SITE_LIMIT = 20
  PAGE = 200

  self.simple_upload_max = 4.megabytes
  self.chunk_size = 10 * 320.kilobytes

  def initialize(http:, session:, drive_id: nil)
    super(http:, session:)
    @drive_id = drive_id
  end

  # The signed-in user (id, displayName, userPrincipalName, mail)
  def me = json(:get, "#{BASE}/me", params: { "$select" => "id,displayName,userPrincipalName,mail" }).last

  # The user's OneDrive and the document libraries of up to 20 SharePoint sites they can reach: [{id, name}]
  def locations
    own = json(:get, "#{BASE}/me/drive", params: { "$select" => "id,name,driveType" }, ok: [404]).then do |status, d|
      status == 404 ? [] : [{ "id" => d["id"].to_s, "name" => "OneDrive" }]
    end
    sites = Array(json(:get, "#{BASE}/sites", params: { "search" => "*", "$select" => "id,displayName", "$top" => SITE_LIMIT }).last["value"])
    own + sites.first(SITE_LIMIT).flat_map { |site| site_drives(site) }
  end

  def site_drives(site)
    Array(json(:get, "#{BASE}/sites/#{seg(site['id'])}/drives", params: { "$select" => "id,name,driveType" }).last["value"]).map do |d|
      { "id" => d["id"].to_s, "name" => "#{site['displayName']} / #{d['name']}" }
    end
  end

  # Subfolders of a folder ("root" for the library's top): [{id, name}], every page
  def folders(location_id, folder_id)
    url = "#{BASE}/drives/#{seg(location_id)}/items/#{seg(folder_id)}/children"
    params = { "$select" => "id,name,folder", "$top" => PAGE, "$orderby" => "name" }
    out = []
    10.times do
      body = json(:get, url, params:).last
      out.concat(Array(body["value"]).select { |item| item.key?("folder") }.map { |item| { "id" => item["id"].to_s, "name" => item["name"].to_s } })
      url = body["@odata.nextLink"].to_s
      break if url.blank? || !url.start_with?("#{BASE}/")

      params = nil
    end
    out
  end

  # A folder's name (nil when it no longer exists)
  def folder_name(location_id, folder_id)
    status, item = json(:get, "#{BASE}/drives/#{seg(location_id)}/items/#{seg(folder_id)}", params: { "$select" => "id,name,folder,root" }, ok: [404])
    if status == 404 || !item.key?("folder")
      nil
    else
      (item.key?("root") ? "" : item["name"].to_s)
    end
  end

  def child_folder(parent_id, name) = child(parent_id, name, folder: true)
  def child_file(parent_id, name) = child(parent_id, name, folder: false)

  # E2 — created, or the one another request created a moment ago (conflictBehavior fail → 409)
  def create_folder(parent_id, name)
    body = { name:, folder: {}, "@microsoft.graph.conflictBehavior" => "fail" }
    status, item = json(:post, "#{drive_url}/items/#{seg(parent_id)}/children", body:, ok: [409])
    return item["id"].to_s if [201, 200].include?(status)

    child_folder(parent_id, name) || rejected!("folder conflict #{name}", "SharePoint wouldn't create the folder #{name}")
  end

  def file_exists?(file_id)
    status, item = json(:get, "#{drive_url}/items/#{seg(file_id)}", params: { "$select" => "id,file,deleted" }, ok: [404])
    status == 200 && item.key?("file") && !item.key?("deleted")
  end

  # H1, H3 — a new file; @return its item id
  def upload_new(parent_id:, name:, io:, size:, mime:)
    target = "#{drive_url}/items/#{seg(parent_id)}:/#{seg(name)}:"
    return upload_session("#{target}/createUploadSession", io, size, name:) if size > simple_upload_max

    response = request(:put, "#{target}/content", body: read_all(io), params: { "@microsoft.graph.conflictBehavior" => "fail" },
                                                  headers: { "Content-Type" => mime })
    parse(response.body)["id"].to_s
  end

  # H5 — a new version of the same item (SharePoint keeps the old one in its version history)
  def upload_version(file_id:, io:, size:, mime:)
    return upload_session("#{drive_url}/items/#{seg(file_id)}/createUploadSession", io, size, name: nil) if size > simple_upload_max

    request(:put, "#{drive_url}/items/#{seg(file_id)}/content", body: read_all(io), headers: { "Content-Type" => mime })
    file_id
  end

  # Starts an upload session; the chunks go to the uploadUrl Graph returns (H4)
  def create_upload_session(url, name: nil)
    item = { "@microsoft.graph.conflictBehavior" => name ? "fail" : "replace" }
    item["name"] = name if name
    json(:post, url, body: { item: }).last
  end

  private

  def upload_session(url, io, size, name:)
    session = create_upload_session(url, name:)
    upload_url = session["uploadUrl"].to_s
    host = URI.parse(upload_url).host.to_s
    rejected!("upload url host #{host}", "SharePoint returned an upload address CapHive doesn't trust") unless host.match?(UPLOAD_HOST)

    item = nil
    each_chunk(io, size) do |chunk, offset|
      # The upload URL carries its own credential: no Authorization header (Graph refuses one there)
      response = request(:put, upload_url, body: chunk, auth: false,
                                           headers: { "Content-Length" => chunk.bytesize.to_s,
                                                      "Content-Range" => "bytes #{offset}-#{offset + chunk.bytesize - 1}/#{size}" })
      item = parse(response.body) if [200, 201].include?(response.status)
    end
    item&.dig("id").presence&.to_s || rejected!("upload session ended without an item", "SharePoint didn't finish the upload")
  rescue URI::InvalidURIError
    rejected!("bad upload url", "SharePoint returned an upload address CapHive doesn't trust")
  end

  def child(parent_id, name, folder:)
    status, item = json(:get, "#{drive_url}/items/#{seg(parent_id)}:/#{seg(name)}:", params: { "$select" => "id,name,folder,file" }, ok: [404])
    return nil if status == 404

    item["id"].to_s if folder ? item.key?("folder") : item.key?("file")
  end

  def drive_url
    raise IntegrationProvider::Rejected.new("no drive", plain: "Choose the folder CapHive copies into on the Storage tab first") if @drive_id.blank?

    "#{BASE}/drives/#{seg(@drive_id)}"
  end

  # A path segment: ids and names percent-encoded (a name with spaces, &, #, Unicode)
  def seg(value) = ERB::Util.url_encode(value.to_s)

  def vendor_label = "SharePoint"

  # Graph answers { error: { code, message } } (design ⑤ table)
  def classify!(response)
    error = parse_error(response)["error"] || {}
    code = error["code"].to_s
    message = "#{response.status} #{code}: #{error['message']}"
    case response.status
    when 401, 403 then refused!(message) # SP X1 — access removed or the folder's permission revoked
    when 404 then rejected!(message, "SharePoint couldn't find the folder or file (it may have been moved or deleted)")
    when 409 then rejected!(message, "SharePoint says a file of that name already exists")
    when 413 then rejected!(message, "SharePoint refused the file as too large")
    when 507 then rejected!(message, "The SharePoint library is full")
    when 423, 429, 500..599 then transient!(response, message) # SP E5 — locked, throttled, unavailable
    end
    rejected!(message, "SharePoint rejected the request (#{code.presence || response.status})")
  end
end
