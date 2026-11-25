# Base for the document storage connectors — SharePoint / OneDrive, Google Drive, Box (document-storage-sync ①).
# What they share: CapHive's investor documents copied one way into the firm's own storage on the document events
# (IntegrationDocumentEvents), a Copy all now / hourly catch-up pass (DocumentStorageBackfill), a root folder chosen
# after sign-in and the kinds to copy (DocumentStorageSettings, the Storage tab). What each vendor adds: sign-in,
# its client (folders, uploads, resumable sessions, versions) and its mock.
#
# A vendor's client answers: locations, folders(location_id, folder_id), folder_name(location_id, folder_id),
# child_folder(parent_id, name), create_folder(parent_id, name), child_file(parent_id, name), file_exists?(id),
# upload_new(parent_id:, name:, io:, size:, mime:) → file id, upload_version(file_id:, io:, size:, mime:).
class DocumentStorageProvider < IntegrationProvider
  def capabilities = %i[push_events pull]
  def supported_events = IntegrationDocumentEvents.keys
  def default_subscriptions = IntegrationDocumentEvents.keys
  def owner_types = ["Entity"]
  def pass_interval = 60.minutes
  def same_account_on_reconnect? = true
  def document_storage? = true
  def sync_now_label = "Copy all now"
  def configured? = client_id.present? && client_secret.present?

  # The naming rules key (DocumentStorageNames)
  def vendor = key.to_sym

  # What a location is called on the Storage tab (a SharePoint library, a shared drive, a Box folder)
  def location_word = "Location"

  # @return a client bound to the connection's session, for the chosen root (nil while choosing it)
  def storage_client(_connection, _root = nil) = raise(NotImplementedError)

  def deliver_run(connection, run) = DocumentStorageSync.new(connection, self).deliver(run)

  def sync_pass(connection, run)
    check_access(connection)
    DocumentStorageBackfill.new(connection).call(run)
  end

  CHECK_EVERY = 1.day

  # Once a day the pass asks the vendor for the chosen folder (or the locations, before one is chosen): a revoked
  # access or a deleted folder shows on the connection even while no document changes (E15), and the session is
  # renewed — Box's refresh token expires after 60 days unused.
  def check_access(connection)
    checked = connection.settings_hash["access_checked_at"].presence
    return if checked && Time.zone.parse(checked.to_s) > CHECK_EVERY.ago

    root = DocumentStorageSettings.root(connection)
    client = storage_client(connection, root)
    if root.nil?
      client.locations
    elsif client.folder_name(root["location_id"], root["folder_id"]).nil?
      raise IntegrationProvider::Rejected.new("root folder gone",
                                              plain: "The folder #{root['path']} no longer exists in #{label}. Choose another on the Storage tab")
    end

    DocumentStorageSettings.merge!(connection, "access_checked_at" => Time.current.iso8601)
  end

  # Used by IntegrationOauthSession to renew an expired access token
  def token_request(connection, **params) = post_token(http_for(connection), connection.simulated?, **params)

  private

  # A vendor's token endpoint (OAuth 2 form post): its own URL and client credentials
  def token_url = raise(NotImplementedError)
  def mock_client_credentials = raise(NotImplementedError)

  def post_token(http, simulated, **params)
    id, secret = simulated ? mock_client_credentials : [client_id, client_secret]
    response = http.post(token_url, URI.encode_www_form(params.merge(client_id: id, client_secret: secret)),
                         "Content-Type" => "application/x-www-form-urlencoded", "Accept" => "application/json")
    json = JSON.parse(response.body.to_s.presence || "{}")
    return json if response.status == 200 && json["access_token"].present?
    raise IntegrationProvider::Transient, "HTTP #{response.status}" if response.status >= 500 || response.status == 429

    raise IntegrationProvider::Refused.new(json["error"].to_s.first(60), plain: "#{label} refused CapHive's access")
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "#{label} sent an unreadable answer"
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  def client_id = credential(:client_id)
  def client_secret = credential(:client_secret)

  def credential(name)
    test = Rails.env.test? ? self.class.test_credentials&.dig(name) : nil
    test || Rails.application.credentials.dig(:integrations, key.to_sym, name)
  end

  class << self
    attr_accessor :test_credentials
  end
end
