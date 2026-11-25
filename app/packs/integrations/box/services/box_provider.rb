# The Box connector (document-storage-sync ⑦): a firm's Box user signed in through the region's Box OAuth app
# (root_readwrite), a folder chosen on the Storage tab, and CapHive's investor documents copied into it. Box rotates
# the refresh token on every renewal (IntegrationOauthSession stores the new one in the same write). Real and
# simulated connections run this same code; only the HTTP connection differs. Worked examples BX H1–H4, E1–E4, X1–X3.
class BoxProvider < DocumentStorageProvider
  AUTHORIZE_HOST = "account.box.com".freeze
  TOKEN_URL = "https://api.box.com/oauth2/token".freeze
  REVOKE_URL = "https://api.box.com/oauth2/revoke".freeze

  def key = "box"
  def label = "Box"
  def description = "Investor documents copied into a Box folder"
  def authorize_host = AUTHORIZE_HOST
  def location_word = "Folder tree"

  def simulated_default_choice = { "account" => "simulated" }
  def simulated_connection_name = "Box · #{BoxMockApi::LOGIN} (simulated)"

  def simulated_consent_text
    { request: "CapHive would like to access your simulated Box account #{BoxMockApi::LOGIN}.",
      detail: "Read and write all files and folders stored in Box.", prompt: "Account" }
  end

  def authorize_url(state:)
    "https://#{AUTHORIZE_HOST}/api/oauth2/authorize?#{URI.encode_www_form(response_type: 'code', client_id:, redirect_uri:, state:)}"
  end

  # BX H1 — the grant names the Box user (the reconnect check compares it, S6)
  def exchange_code(code:, simulated: false, entity_id: nil, redirect_uri: self.redirect_uri)
    http = simulated ? http_for_simulated_signin(entity_id) : real_http
    json = post_token(http, simulated, grant_type: "authorization_code", code:, redirect_uri:)
    session = Struct.new(:access_token) { def renew!(_) = raise(IntegrationProvider::Refused, "no renewal during sign-in") }
    me = BoxClient.new(http:, session: session.new(json["access_token"])).me
    raise IntegrationProvider::Rejected, "Box returned no user" if me["id"].blank?

    account = (me["login"].presence || me["name"]).to_s.first(200)
    settings = { "granted_scopes" => ["root_readwrite"], "account_name" => me["name"].to_s.first(200), "kinds" => DocumentStorageKinds.defaults }
    settings["simulated"] = true if simulated
    Grant.new(credentials: { "access_token" => json["access_token"], "refresh_token" => json["refresh_token"] }, expires_at: nil,
              external_account_id: me["id"].to_s.first(100), external_account_name: account,
              name: "Box · #{account}#{' (simulated)' if simulated}".truncate(100), settings:)
  end

  def revoke(connection)
    token = connection.credentials_hash["access_token"].to_s
    return true if token.blank?

    id, secret = connection.simulated? ? mock_client_credentials : [client_id, client_secret]
    http_for(connection).post(REVOKE_URL, URI.encode_www_form(client_id: id, client_secret: secret, token:),
                              "Content-Type" => "application/x-www-form-urlencoded")
    true
  end

  def storage_client(connection, _root = nil)
    BoxClient.new(http: http_for(connection), session: IntegrationOauthSession.new(connection, self))
  end

  private

  def token_url = TOKEN_URL
  def mock_client_credentials = [BoxMockApi::CLIENT_ID, BoxMockApi::CLIENT_SECRET]
end
