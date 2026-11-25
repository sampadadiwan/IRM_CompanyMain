# The SharePoint / OneDrive connector (document-storage-sync ⑦): a firm's Microsoft 365 account signed in through
# the region's multitenant Microsoft Entra app (delegated Files.ReadWrite.All and Sites.ReadWrite.All), a document
# library or OneDrive folder chosen on the Storage tab, and CapHive's investor documents copied into it through
# Microsoft Graph. Real and simulated connections run this same code; only the HTTP connection differs.
# Worked examples SP H1–H5, E1–E6, X1–X4.
class SharepointProvider < DocumentStorageProvider
  LOGIN_HOST = "login.microsoftonline.com".freeze
  TENANT = "organizations".freeze # work or school accounts of any tenant (multitenant app)
  SCOPES = "offline_access openid profile User.Read Files.ReadWrite.All Sites.ReadWrite.All".freeze

  def key = "sharepoint"
  def label = "SharePoint / OneDrive"
  def description = "Investor documents copied into a SharePoint library or OneDrive folder"
  def authorize_host = LOGIN_HOST
  def location_word = "Library"

  def simulated_default_choice = { "account" => "simulated" }
  def simulated_connection_name = "SharePoint · #{SharepointMockApi::UPN} (simulated)"

  def simulated_consent_text
    { request: "CapHive is requesting access to the simulated Microsoft 365 tenant #{SharepointMockApi::TENANT_NAME}.",
      detail: "CapHive will be able to create folders and files in the SharePoint libraries and OneDrive you can use.",
      prompt: "Account" }
  end

  def authorize_url(state:)
    "https://#{LOGIN_HOST}/#{TENANT}/oauth2/v2.0/authorize?#{URI.encode_www_form(client_id:, response_type: 'code', redirect_uri:,
                                                                                 response_mode: 'query', scope: SCOPES, state:)}"
  end

  # SP H1 — the grant names the signed-in user (the reconnect check compares this account, S6)
  def exchange_code(code:, simulated: false, entity_id: nil, redirect_uri: self.redirect_uri)
    http = simulated ? http_for_simulated_signin(entity_id) : real_http
    json = post_token(http, simulated, grant_type: "authorization_code", code:, redirect_uri:, scope: SCOPES)
    session = Struct.new(:access_token) { def renew!(_) = raise(IntegrationProvider::Refused, "no renewal during sign-in") }
    me = SharepointClient.new(http:, session: session.new(json["access_token"])).me
    raise IntegrationProvider::Rejected, "Microsoft returned no user" if me["id"].blank?

    account = (me["userPrincipalName"].presence || me["mail"].presence || me["displayName"]).to_s.first(200)
    settings = { "granted_scopes" => json["scope"].to_s.split, "account_name" => me["displayName"].to_s.first(200),
                 "kinds" => DocumentStorageKinds.defaults }
    settings["simulated"] = true if simulated
    Grant.new(credentials: { "access_token" => json["access_token"], "refresh_token" => json["refresh_token"] }, expires_at: nil,
              external_account_id: me["id"].to_s.first(100), external_account_name: account,
              name: "SharePoint · #{account}#{' (simulated)' if simulated}".truncate(100), settings:)
  end

  def token_request(connection, **params) = super(connection, scope: SCOPES, **params)

  def storage_client(connection, root = nil)
    SharepointClient.new(http: http_for(connection), session: IntegrationOauthSession.new(connection, self), drive_id: root&.dig("location_id"))
  end

  private

  def token_url = "https://#{LOGIN_HOST}/#{TENANT}/oauth2/v2.0/token"
  def mock_client_credentials = [SharepointMockApi::CLIENT_ID, SharepointMockApi::CLIENT_SECRET]
end
