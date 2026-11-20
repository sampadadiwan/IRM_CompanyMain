# Base class and contract for every connector (Slack now; Salesforce, Dynamics, HubSpot, Xero next).
# A connector knows one external system: how to sign in to it, what it can do, and how to talk to it.
# Everything common (connections, health, alerts, Activity, matched records) lives outside it.
# openspec/changes/integration-connections — design card ① (catalogue and adapter contract).
class IntegrationProvider
  # Base error for anything a connector raises.
  class Error < StandardError; end

  # The other system refused CapHive's access (revoked, expired, app removed). Never retried; the
  # connection moves to Needs reconnecting. `message` is shown to admins, so it is plain words.
  class Refused < Error; end

  # A temporary failure (timeout, 5xx, rate limit). Retried with back-off; `retry_after` (seconds)
  # comes from the other system when it says how long to wait.
  class Transient < Error
    attr_reader :retry_after

    def initialize(message = nil, retry_after: nil)
      super(message)
      @retry_after = retry_after
    end
  end

  # The other system rejected what we sent for a reason that is not lost access (our bug).
  class Rejected < Error; end

  # What a successful sign-in returns. `credentials` is secret (stored encrypted); `settings` is not,
  # and always carries `granted_scopes` (design card ①).
  Grant = Data.define(:credentials, :expires_at, :external_account_id, :external_account_name, :name, :settings)

  CAPABILITIES = %i[push_events pull].freeze

  def key = raise(NotImplementedError)
  def label = raise(NotImplementedError)
  def description = ""
  def capabilities = []
  def supported_events = []
  def owner_types = ["Entity"]
  def coming_soon? = false

  # D16 — every connectable connector names its simulator: same contract, no network calls.
  def simulator_class = nil
  def simulator? = false

  # True when this region has the app credentials the connector needs (else "Coming soon").
  def configured? = false

  def push_events? = capabilities.include?(:push_events)
  def pull? = capabilities.include?(:pull)

  # Host the browser is sent to for sign-in; the start action refuses to redirect anywhere else.
  def authorize_host = raise(NotImplementedError)

  # Where the other system sends the browser back after consent. Always built from BASE_URL, never
  # from the request Host (security item 15).
  def redirect_uri
    "#{ENV.fetch('BASE_URL', 'http://localhost:3000').chomp('/')}/integrations/oauth/#{key}/callback"
  end

  def authorize_url(state:) = raise(NotImplementedError)

  # @return [Grant]
  def exchange_code(code:) = raise(NotImplementedError)

  # @return [Grant] for connectors whose tokens expire
  def refresh(_connection) = raise(NotImplementedError)

  # Ask the other system to forget CapHive's access. Errors are the caller's to swallow (E5).
  def revoke(_connection) = true

  def deliver_event(_connection, _payload) = raise(NotImplementedError)
  def test_message(_connection) = raise(NotImplementedError)

  # @return [Hash] {read:, written:, skipped:, failed:}
  def sync_pass(_connection, _run) = raise(NotImplementedError)
  def pass_interval = 1.hour
end
