# Keeps an OAuth connection's session (salesforce-connector D7, xero-connector D5): the access token
# expires; the renewal token gets a new one. Renewal runs under the connection's row lock, so two jobs
# that hit an expired session together renew once — the second finds the token already changed and
# uses it. When the vendor returns a new renewal token (Xero rotates it on every use) it is stored in
# the same write. A refused renewal is Refused (the connection moves to Needs reconnecting).
# Worked examples: salesforce-connector E17, E22, X9; xero-connector E14, E15, X9.
class IntegrationOauthSession
  attr_reader :connection

  def initialize(connection, provider)
    @connection = connection
    @provider = provider
  end

  def access_token = connection.credentials_hash["access_token"].to_s
  def instance_url = connection.settings_hash["instance_url"].to_s

  def renew!(failed_token)
    connection.with_lock do
      connection.reload
      return access_token unless access_token == failed_token # another job renewed already

      json = @provider.token_request(connection, grant_type: "refresh_token", refresh_token: connection.credentials_hash["refresh_token"])
      credentials = connection.credentials_hash.merge("access_token" => json.fetch("access_token"))
      credentials["refresh_token"] = json["refresh_token"] if json["refresh_token"].present? # rotation
      connection.update!(credentials: credentials.to_json)
    end
    access_token
  end
end
