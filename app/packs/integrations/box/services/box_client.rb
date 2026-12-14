# Box's Content API (document-storage-sync ⑤). Uses only the Faraday connection it is given (the network, or the
# simulated Box). Box has no lookup by name, so a folder's items are listed (at most 10 pages of 1,000); a folder
# created at the same moment by another request answers 409 item_name_in_use naming it, which is used.
# Worked examples BX H1–H4, E1–E4, X1–X3.
#
# Uploads: up to 50 MB one multipart request to upload.box.com; larger files a chunked upload session in the part
# size Box answers, each part with its SHA-1 digest, committed with the whole file's SHA-1. A new version is an
# upload to the file's own content.
class BoxClient < DocumentStorageClient
  API = "https://api.box.com/2.0".freeze
  UPLOAD = "https://upload.box.com/api/2.0".freeze
  UPLOAD_HOST = "upload.box.com".freeze
  ROOT = "0".freeze
  PAGE = 1000

  self.simple_upload_max = 50.megabytes
  self.chunk_size = 8.megabytes # Box answers the part size; this is only the simulated Box's

  # The signed-in user: { id, name, login }
  def me = json(:get, "#{API}/users/me", params: { "fields" => "id,name,login" }).last

  # Box has one tree per user: All Files
  def locations = [{ "id" => ROOT, "name" => "All Files" }]

  def folders(_location_id, folder_id)
    items(folder_id).select { |i| i["type"] == "folder" }.map { |i| { "id" => i["id"].to_s, "name" => i["name"].to_s } }
  end

  def folder_name(_location_id, folder_id)
    return "" if folder_id.to_s == ROOT

    status, folder = json(:get, "#{API}/folders/#{seg(folder_id)}", params: { "fields" => "id,name,item_status" }, ok: [404])
    status == 404 || folder["item_status"] == "trashed" ? nil : folder["name"].to_s
  end

  def child_folder(parent_id, name) = child(parent_id, name, "folder")
  def child_file(parent_id, name) = child(parent_id, name, "file")

  # BX E2 — created, or the folder of that name another request created (409 names it)
  def create_folder(parent_id, name)
    status, body = json(:post, "#{API}/folders", params: { "fields" => "id,name" }, body: { name:, parent: { id: parent_id.to_s } }, ok: [409])
    return body["id"].to_s if status == 201

    conflict = Array(body.dig("context_info", "conflicts")).find { |c| c["type"] == "folder" }
    conflict ? conflict["id"].to_s : rejected!("folder conflict #{name}", "Box has a file named #{name} where CapHive needs a folder")
  end

  def file_exists?(file_id)
    status, file = json(:get, "#{API}/files/#{seg(file_id)}", params: { "fields" => "id,item_status" }, ok: [404])
    status == 200 && file["item_status"] != "trashed"
  end

  # BX H1, H3 — a new file; @return its id
  def upload_new(parent_id:, name:, io:, size:, mime:)
    return chunked("#{UPLOAD}/files/upload_sessions", { folder_id: parent_id.to_s, file_size: size, file_name: name }, io, size) if size > simple_upload_max

    form_upload("#{UPLOAD}/files/content", { name:, parent: { id: parent_id.to_s } }, name, io, mime)
  end

  # BX H4 — a new version of the same file (Box keeps the old one in its version history)
  def upload_version(file_id:, io:, size:, mime:)
    return chunked("#{UPLOAD}/files/#{seg(file_id)}/upload_sessions", { file_size: size }, io, size) if size > simple_upload_max

    form_upload("#{UPLOAD}/files/#{seg(file_id)}/content", {}, "file", io, mime)
  end

  # Starts a chunked upload session: { id, part_size, total_parts, session_endpoints: { upload_part, commit } }
  def create_upload_session(url, body) = json(:post, url, body:).last

  private

  def form_upload(url, attributes, name, io, mime)
    boundary = "caphive-#{SecureRandom.hex(12)}"
    body = "--#{boundary}\r\nContent-Disposition: form-data; name=\"attributes\"\r\n\r\n#{attributes.to_json}\r\n" \
           "--#{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"#{name.to_s.delete('"\r\n')}\"\r\n" \
           "Content-Type: #{mime}\r\n\r\n".b << read_all(io).b << "\r\n--#{boundary}--\r\n".b
    response = request(:post, url, body:, params: { "fields" => "id,name,sha1,file_version" },
                                   headers: { "Content-Type" => "multipart/form-data; boundary=#{boundary}" })
    Array(parse(response.body)["entries"]).first&.dig("id")&.to_s || rejected!("no entries", "Box didn't return the uploaded file")
  end

  def chunked(url, body, io, size)
    session = create_upload_session(url, body)
    part_url = session.dig("session_endpoints", "upload_part").to_s
    commit_url = session.dig("session_endpoints", "commit").to_s
    [part_url, commit_url].each do |endpoint|
      host = URI.parse(endpoint).host.to_s
      rejected!("upload url host #{host}", "Box returned an upload address CapHive doesn't trust") unless host == UPLOAD_HOST
    end

    whole = Digest::SHA1.new
    parts = []
    each_part(io, size, session["part_size"].to_i) do |chunk, offset|
      whole.update(chunk)
      response = request(:put, part_url, body: chunk,
                                         headers: { "Content-Type" => "application/octet-stream", "Digest" => "sha=#{Digest::SHA1.base64digest(chunk)}",
                                                    "Content-Range" => "bytes #{offset}-#{offset + chunk.bytesize - 1}/#{size}" })
      parts << parse(response.body)["part"]
    end
    response = request(:post, commit_url, body: { parts: }.to_json,
                                          headers: { "Content-Type" => "application/json", "Digest" => "sha=#{whole.base64digest}" })
    # 202: Box is still assembling the parts; the delivery is retried as a whole
    transient!(response, "Box is still processing the upload") if response.status == 202
    Array(parse(response.body)["entries"]).first&.dig("id")&.to_s || rejected!("commit without entries", "Box didn't finish the upload")
  rescue URI::InvalidURIError
    rejected!("bad upload url", "Box returned an upload address CapHive doesn't trust")
  end

  def each_part(io, size, part_size)
    io.rewind
    part_size = chunk_size unless part_size.positive?
    offset = 0
    while offset < size
      chunk = io.read([part_size, size - offset].min).to_s
      raise IntegrationProvider::Transient, "the file ended early" if chunk.empty?

      yield chunk, offset
      offset += chunk.bytesize
    end
  end

  # Every item of a folder (at most 10 pages)
  def items(folder_id)
    out = []
    offset = 0
    10.times do
      body = json(:get, "#{API}/folders/#{seg(folder_id)}/items", params: { "fields" => "id,type,name", "limit" => PAGE, "offset" => offset }).last
      entries = Array(body["entries"])
      out.concat(entries)
      offset += entries.size
      break if entries.empty? || offset >= body["total_count"].to_i
    end
    out
  end

  # Box names are unique in a folder without regard to case
  def child(parent_id, name, type)
    items(parent_id).find { |i| i["type"] == type && i["name"].to_s.casecmp?(name.to_s) }&.dig("id")&.to_s
  end

  def seg(value) = ERB::Util.url_encode(value.to_s)

  def vendor_label = "Box"

  # Box answers { type: "error", status, code, message, context_info } (design ⑤ table)
  def classify!(response)
    error = parse_error(response)
    code = error["code"].to_s
    message = "#{response.status} #{code}: #{error['message']}"
    case response.status
    when 401 then refused!(message)
    when 403
      rejected!(message, "The Box account is out of storage") if code == "storage_limit_exceeded"
      refused!(message) # BX X1 — the folder was unshared from the connected user, or the app's access removed
    when 404 then rejected!(message, "Box couldn't find the folder or file (it may have been moved or deleted)")
    when 409 then rejected!(message, "Box says an item of that name already exists")
    when 429, 500..599 then transient!(response, message)
    end
    rejected!(message, "Box rejected the request (#{code.presence || response.status})")
  end
end
