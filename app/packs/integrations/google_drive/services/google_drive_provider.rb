# The Google Drive connector (document-storage-sync ⑦): a firm's Google account signed in through the region's
# Google Cloud OAuth client (the drive scope, so an existing folder in My Drive or a shared drive can be chosen),
# the folder chosen on the Storage tab, and CapHive's investor documents copied into it. Real and simulated
# connections run this same code; only the HTTP connection differs. Worked examples GD H1–H5, E1–E6, X1–X4.
class GoogleDriveProvider < DocumentStorageProvider
  AUTHORIZE_HOST = "accounts.google.com".freeze
  TOKEN_URL = "https://oauth2.googleapis.com/token".freeze
  REVOKE_URL = "https://oauth2.googleapis.com/revoke".freeze
  SCOPES = "openid email https://www.googleapis.com/auth/drive".freeze

  def key = "google_drive"
  def label = "Google Drive"
  def description = "Investor documents copied into a Google Drive folder, including shared drives"
  def authorize_host = AUTHORIZE_HOST
  def location_word = "Drive"

  def simulated_default_choice = { "account" => "simulated" }
  def simulated_connection_name = "Google Drive · #{GoogleDriveMockApi::EMAIL} (simulated)"

  def simulated_consent_text
    { request: "CapHive wants to access your simulated Google Account #{GoogleDriveMockApi::EMAIL}.",
      detail: "See, edit, create and delete the Google Drive files and folders you choose for CapHive, including shared drives.",
      prompt: "Account" }
  end

  # access_type=offline and prompt=consent so Google returns a refresh token on every sign-in (a reconnect too)
  def authorize_url(state:)
    "https://#{AUTHORIZE_HOST}/o/oauth2/v2/auth?#{URI.encode_www_form(client_id:, redirect_uri:, response_type: 'code', scope: SCOPES,
                                                                      access_type: 'offline', prompt: 'consent', include_granted_scopes: 'true', state:)}"
  end

  # GD H1 — the grant names the Google account by its Drive permission id (the reconnect check compares it, S6)
  def exchange_code(code:, simulated: false, entity_id: nil, redirect_uri: self.redirect_uri)
    http = simulated ? http_for_simulated_signin(entity_id) : real_http
    json = post_token(http, simulated, grant_type: "authorization_code", code:, redirect_uri:)
    session = Struct.new(:access_token) { def renew!(_) = raise(IntegrationProvider::Refused, "no renewal during sign-in") }
    user = GoogleDriveClient.new(http:, session: session.new(json["access_token"])).about
    raise IntegrationProvider::Rejected, "Google returned no account" if user["permissionId"].blank?

    account = (user["emailAddress"].presence || user["displayName"]).to_s.first(200)
    settings = { "granted_scopes" => json["scope"].to_s.split, "account_name" => user["displayName"].to_s.first(200),
                 "kinds" => DocumentStorageKinds.defaults }
    settings["simulated"] = true if simulated
    Grant.new(credentials: { "access_token" => json["access_token"], "refresh_token" => json["refresh_token"] }, expires_at: nil,
              external_account_id: user["permissionId"].to_s.first(100), external_account_name: account,
              name: "Google Drive · #{account}#{' (simulated)' if simulated}".truncate(100), settings:)
  end

  # Google keeps a refresh token until it is revoked; a renewal answers only a new access token
  def revoke(connection)
    token = connection.credentials_hash["refresh_token"].presence || connection.credentials_hash["access_token"]
    http_for(connection).post(REVOKE_URL, URI.encode_www_form(token:), "Content-Type" => "application/x-www-form-urlencoded") if token.present?
    true
  end

  def storage_client(connection, _root = nil)
    GoogleDriveClient.new(http: http_for(connection), session: IntegrationOauthSession.new(connection, self))
  end

  private

  def token_url = TOKEN_URL
  def mock_client_credentials = [GoogleDriveMockApi::CLIENT_ID, GoogleDriveMockApi::CLIENT_SECRET]
end
