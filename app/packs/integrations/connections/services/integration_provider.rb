# Base class and contract for every connector (Slack now; Salesforce, Dynamics, HubSpot, Xero next).
# A connector knows one external system: how to sign in to it, what it can do, and how to talk to it.
# Everything common (connections, health, alerts, Activity, matched records) lives outside it.
# openspec/changes/integration-connections — design card ① (catalogue and adapter contract).
class IntegrationProvider
  # Base error for anything a connector raises. `plain` is what admins read in Activity when the
  # connector can say it better than the default ("Salesforce rejected field Paid__c").
  class Error < StandardError
    attr_reader :plain

    def initialize(message = nil, plain: nil)
      super(message)
      @plain = plain
    end
  end

  # The other system refused CapHive's access (revoked, expired, app removed). Never retried; the
  # connection moves to Needs reconnecting. `message` is shown to admins, so it is plain words.
  class Refused < Error; end

  # A temporary failure (timeout, 5xx, rate limit). Retried with back-off; `retry_after` (seconds)
  # comes from the other system when it says how long to wait.
  class Transient < Error
    attr_reader :retry_after

    def initialize(message = nil, retry_after: nil, plain: nil)
      super(message, plain:)
      @retry_after = retry_after
    end
  end

  # The other system rejected what we sent for a reason that is not lost access (our bug). `counts`
  # (written/skipped/failed) lets a partly failed batch keep its numbers in Activity.
  class Rejected < Error
    attr_reader :counts

    def initialize(message = nil, plain: nil, counts: nil)
      super(message, plain:)
      @counts = counts
    end
  end

  # A sign-in refused for a reason the admin signing in can fix; `plain` is shown to them as is. Every other
  # sign-in failure shows the generic "didn't accept the sign-in" (slack-firm-owned-app X5, X6)
  class SignInRefused < Rejected; end

  # A pass that shouldn't run now (salesforce-connector E18 — the org's API allowance is low); the
  # Activity entry is Skipped with the message
  class Skip < Error; end

  # An inbound request that isn't validly signed by the other system (slack-capture X1, X2, X16)
  class InboundInvalid < Error; end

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

  # Simulated systems (integration-simulated-systems D1/D2): our code and clients are always real; a
  # connector with a mock vendor API can run simulated connections, whose requests go to the mock.
  def simulatable? = IntegrationMockApis::REGISTRY.key?(key)

  # What a simulated sign-in picks by default, and the name it produces (for dry runs)
  def simulated_default_choice = {}

  # The simulated consent page (integration-simulated-systems D4): what the person may pick, and the words
  def simulated_consent_choices
    [{ "label" => simulated_connection_name.delete_suffix(" (simulated)"), "value" => "default", "choice" => simulated_default_choice }]
  end

  def simulated_consent_text
    { request: "CapHive is requesting permission to access your simulated #{label}.",
      detail: "CapHive will be able to read and write the data this connection needs.", prompt: "Account" }
  end

  # CRMs whose accounts are matched to investors and whose pulled records are reviewed (salesforce-connector ②⑦)
  def matching? = false

  # FM ④ — the other system's description of an object, for checking a field mapping (nil: no such object).
  # Every CRM answers in one common shape with Salesforce's type words (crm-connectors-hubspot-dynamics ①).
  def describe_object(_connection, _object) = raise(NotImplementedError)

  # ── CRM connectors (crm-connectors-hubspot-dynamics ①): each CRM's own defaults and words. Salesforce's are
  # the defaults here, so a Salesforce connection behaves and reads exactly as before. ──
  def crm_defaults = IntegrationFieldCatalogue::SALESFORCE_DEFAULTS
  # The object whose fields match keys name, and what the CRM calls an LP's record
  def account_object = "Account"
  def account_word = "Account"
  def deal_word = "opportunity"
  def compatible_types = IntegrationFieldMappingCheck::COMPATIBLE
  def match_field_example = "PAN__c"
  def inbound_currency_hint = "e.g. CurrencyIsoCode (multi-currency orgs)"
  # Set when the CRM links a figures record to the LP by association rather than a lookup field (HubSpot)
  def account_link_note = nil
  # S6 — a reconnect must sign in to the same portal / org (false keeps today's behaviour)
  def same_account_on_reconnect? = false

  # Sign-in input beyond the click (Dynamics: the org URL), checked before any redirect and carried in the
  # signed state; raises Rejected (with plain words) when it isn't acceptable. entity: the firm signing in
  # (Slack: its own app's Client ID, slack-firm-owned-app D5)
  def sign_in_extra(_params, _connection, entity: nil) = {}
  def authorize_url_for(state:, extra: {}) = authorize_url(state:)

  # accounting-connectors ① — `extra` also carries what the vendor adds to the sign-in callback (callback_params);
  # redirect_uri is the founder's return address for a connect link
  def exchange_code_for(code:, simulated:, entity_id:, extra: {}, redirect_uri: nil)
    redirect_uri ? exchange_code(code:, simulated:, entity_id:, redirect_uri:) : exchange_code(code:, simulated:, entity_id:)
  end

  # accounting-connectors ① — what the vendor sends back beside code and state (QuickBooks: realmId; Zoho: the
  # accounts server of the user's data centre), checked; raises Rejected when it isn't acceptable. Hash-like params.
  def callback_params(_params) = {}

  # What CapHive's copy of the vendor's consent page adds to the callback for a simulated sign-in (string keys)
  # (entity_id:, choice:)
  def simulated_callback_params(**) = {}

  # Connectors whose accounts are mapped to CapHive targets on a Mapping tab (Xero: accounts → KPIs)
  def maps_accounts? = false

  # ── Company books (accounting-connectors ①): each accounting system's own words. Xero's are the defaults,
  # so a Xero connection reads exactly as before. ──
  # The vendor's own name and what it calls the books a sign-in can see, for messages
  # ("That Xero organisation is already connected to Orbit Labs", "That QuickBooks company …")
  def vendor_name = label
  def organisation_word = "organisation"
  def organisation_phrase = "#{vendor_name} #{organisation_word}"
  # The system's account type → the standard KPI it suggests on the Mapping tab
  def account_suggestions = IntegrationAccountMapping::SUGGESTIONS
  # The Mapping tab's explanation of when figures arrive, and its empty-list hint
  def mapping_note = "Each day CapHive reads the last three closed months, adds up each KPI's accounts and sends the figures through the KPI import as unapproved KPIs."
  def mapping_empty_note = "No accounts yet. They appear after the first fetch (Sync now)."
  # Books that arrive as an uploaded export rather than through an API (Tally)
  def uploads_exports? = false
  # The sweep starts a pass when one is due (false: passes run only on Sync now or an upload)
  def scheduled_passes? = true

  # Connectors that keep records in step in the other system (Salesforce): "Send all figures"
  def send_all? = false

  # CRMs whose sent records are read back each pass and put right when edited there (salesforce-two-way-sync)
  def read_back? = false

  # ── Read back (crm-two-way-read-back; IntegrationCrmReadBack runs them with the pass's API client) ──
  # The given matched account ids that the CRM still answers (a deleted or merged-away one is left out)
  def existing_account_ids(_connection, _api, _ids) = raise(NotImplementedError)
  # The records CapHive sent, read by the mapping's external id: { external id => { mapped field => value } }
  def read_back_records(_connection, _api, _mapping, _external_ids) = raise(NotImplementedError)
  # The rows CapHive would send now for these commitments: [rows, not matched count]
  def read_back_rows(connection, scope, mapping) = IntegrationCrmRows.for(connection, scope, mapping)
  # Sends rows and remembers the accepted ones (their fingerprints); @return the failure messages
  def send_rows(_connection, _api, _rows, _mapping) = raise(NotImplementedError)

  # Connectors whose Send test message makes sense (Slack); CRMs have none
  def test_message? = false
  # slack-firm-owned-app D7 — post the test message as a welcome on every connect and reconnect
  def welcome_on_connect? = false
  # slack-firm-owned-app D6 — after a sign-in made or reconnected the connection (before the welcome)
  def connected(_connection, simulated: false) = nil

  # The per-channel investor-details switch (Slack D14)
  def investor_details_opt_in? = false

  # Events a new connection is subscribed to (Slack: none until the admin picks; CRMs: all they support)
  def default_subscriptions = []

  # Starting data that depends on the firm (added to seed.yml's rows on create and reset)
  def simulated_dynamic_seed(_connection) = []
  def simulated_connection_name = "#{label} (simulated)"

  # The HTTP connection a client must use for this connection: the network, or the vendor's
  # in-process mock for a simulated connection. Clients never build their own.
  def http_for(connection)
    return IntegrationMockTransport.connection_for(provider_key: key, connection:) if connection&.simulated?

    real_http
  end

  # For a simulated sign-in, before the connection exists
  def http_for_simulated_signin(entity_id)
    IntegrationMockTransport.connection_for(provider_key: key, entity_id:)
  end

  def real_http
    Faraday.new(request: { open_timeout: 5, timeout: 10 })
  end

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

  # The CapHive-hosted copy of the vendor's consent page, for simulated sign-in (D4)
  def simulated_authorize_url(state:)
    "/integration_simulators/consent/#{key}?#{URI.encode_www_form(state:)}"
  end

  # @return [Grant]
  def exchange_code(code:, simulated: false, entity_id: nil, redirect_uri: nil) = raise(NotImplementedError)

  # Connectors whose sign-in lists several accounts to choose from (Xero organisations)
  def chooses_organisation? = false

  # @return [Grant] for connectors whose tokens expire
  def refresh(_connection) = raise(NotImplementedError)

  # Ask the other system to forget CapHive's access. Errors are the caller's to swallow (E5).
  def revoke(_connection) = true

  def deliver_event(_connection, _payload) = raise(NotImplementedError)
  def test_message(_connection) = raise(NotImplementedError)

  # What the delivery job and Send test message call: the Activity entry is passed for connectors that
  # need its id (the webhook's delivery id, stable across retries — integration-webhook-out D5)
  def deliver_run(connection, run) = deliver_event(connection, run.payload)
  def test_run(connection, _run) = test_message(connection)

  # Connectors added by a form rather than a sign-in (webhook endpoints, Teams channels)
  def connect_by_form? = false
  # granola-notes-sync ① — connectors connected by pasting an API key the other system issued (Granola): their own form
  # checks the key before saving, and Reconnect opens the same form
  def connect_by_key? = false
  # plaid-bank-feed D2 — connectors whose sign-in is the vendor's own popup (Plaid Link) handled by their own controller,
  # not the OAuth redirect; a simulated connection is made by simulated_form_grant (IntegrationSimulation)
  def link_sign_in? = false
  # Where a fund-owned connector is connected from (catalogue card and About page); Xero fund books' by default
  def fund_connect_hint = "Connect from a fund's page: Financial statements › Ledger, once its ledger is on"
  def fund_belongs_text = "Each fund (from its Ledger page)"

  # integration-instant-sync — the other system can tell CapHive to sync now (a Flow, workflow or Power Automate call)
  def push_sync? = false

  # granola-notes-sync X12 — true when this connector's refusals say why in plain words ("the subscription is not
  # active"); Activity, the connection page and last_error then show that instead of "refused CapHive's access"
  def explains_refusals? = false

  # The steps shown on the Instant sync tab: [[title, text]]
  def push_setup_steps = []

  # webhook-out-v2 H1 — notification connectors may be limited to some of the firm's funds (Slack, Teams, webhook)
  def fund_filter? = false

  # webhook-out-v2 H3 — what this connector sent (or would send) for an Activity entry, for the Message view; nil = none
  def message_preview(_connection, _run) = nil

  # Form connectors whose messages carry a signature from a secret CapHive issues (webhook); Teams has none
  def signs_messages? = false

  # What the connection page shows as a form connector's address (the webhook's URL; Teams: its host only)
  def display_address(connection) = connection.settings_hash["url"]

  # A simulated connection of a form connector (IntegrationSimulation): [grant, secret or nil]
  def simulated_form_grant(_owner) = grant_for(name: simulated_connection_name, url: nil, simulated: true)

  # ── Capture (slack-capture card ⑦): connectors that accept "save this to CapHive" requests ──
  def capture? = false

  # The workspace key inbound requests are routed by (Slack: team id), from a grant
  def inbound_account_key(_grant) = nil

  # Has the connection granted what capture needs? (E9, X15)
  def capture_ready?(_connection) = false

  # verify_inbound!(request) → simulated? (true / false) or raises InboundInvalid
  # parse_inbound(request, simulated:) → InboundRequest
  # render(reply, inbound) → [status, json]
  # lookup_user_email(connection, external_user_id) → String or nil
  # open_form(connection, inbound, defaults) → true
  def help_text = ""
  def usage_text = ""

  # @return [Hash] {read:, written:, skipped:, failed:}
  def sync_pass(_connection, _run) = raise(NotImplementedError)
  def pass_interval = 1.hour
end
