# Live (not simulated) connection checks for developers setting up and testing a connector against the
# real system: is the region ready, does a real connection's sign-in still work and do the vendor's
# read-only answers still match our contracts, run the connector's own actions now, and write a report of
# what happened for manual review. Driven by lib/tasks/integrations_live.rake; the step-by-step guides
# are docs/modules/integrations/live_testing/<key>.md.
#
# Nothing here touches a simulated connection (they never leave CapHive; use integrations:simulate:*).
# Every write to the external system (exercise) is a dry run unless execute: true.
class IntegrationLiveCheck
  class Error < StandardError; end

  # App credentials each connector reads from Rails credentials (integrations.<key>.<name>). Optional ones
  # have a default; the readiness check reports them but doesn't fail on them.
  CREDENTIALS = {
    # slack-firm-owned-app D10 — no region keys: each firm saves its own Slack app's keys (SlackApp)
    "slack" => { required: [] },
    "teams" => { required: [] },
    "webhook" => { required: [] },
    "salesforce" => { required: %i[client_id client_secret] },
    "hubspot" => { required: %i[client_id client_secret] },
    "dynamics" => { required: %i[client_id client_secret] },
    "xero" => { required: %i[client_id client_secret] },
    "xero_ledger" => { required: %i[client_id client_secret], from: :xero },
    "quickbooks" => { required: %i[client_id client_secret], optional: { environment: "production (or sandbox)" } },
    "zoho_books" => { required: %i[client_id client_secret], optional: { accounts_host: "accounts.zoho.in; use the data centre of the test organisation" } },
    "tally" => { required: [] },
    "plaid" => { required: %i[client_id secret], optional: { environment: "production (or sandbox)" } },
    "granola" => { required: [] },
    "sharepoint" => { required: %i[client_id client_secret] },
    "google_drive" => { required: %i[client_id client_secret] },
    "box" => { required: %i[client_id client_secret] }
  }.freeze

  STEPS = %w[test_message sync send_all reconcile].freeze
  REPORT_DIR = "tmp/integration_live".freeze

  Line = Data.define(:level, :text) do
    def to_s = "#{{ ok: '[ok]     ', missing: '[MISSING]', warn: '[warn]   ', info: '[info]   ' }.fetch(level)} #{text}"
  end

  def self.guide_path(key) = "docs/modules/integrations/live_testing/#{key}.md"

  def self.provider(key)
    IntegrationProviders.fetch(key.to_s)
  rescue IntegrationProviders::Unknown
    raise Error, "Unknown connector #{key.inspect}. Known: #{CREDENTIALS.keys.join(', ')}"
  end

  # A real connection by id (simulated ones are refused: they never reach the real system)
  def self.real_connection(id)
    connection = IntegrationConnection.find_by(id:) || raise(Error, "No connection #{id}")
    raise Error, "Connection #{id} is simulated; live checks need a real connection (see #{guide_path(connection.provider)})" if connection.simulated?

    connection
  end

  # ── 1. Readiness: can this region make a real connection? ────────────────────────────────────────
  # @return [Array<Line>]
  def self.readiness(key)
    provider = provider(key)
    spec = CREDENTIALS.fetch(provider.key, { required: [] })
    from = spec[:from] || provider.key.to_sym
    lines = [Line.new(:info, "#{provider.label} (#{provider.key}) — guide: #{guide_path(provider.key)}")]

    spec[:required].each do |name|
      present = Rails.application.credentials.dig(:integrations, from, name).present?
      lines << Line.new(present ? :ok : :missing, "credentials integrations.#{from}.#{name}")
    end
    spec.fetch(:optional, {}).each do |name, default|
      value = Rails.application.credentials.dig(:integrations, from, name)
      lines << Line.new(:info, "credentials integrations.#{from}.#{name} = #{value.presence || "(not set; defaults to #{default})"}")
    end
    lines << Line.new(provider.configured? ? :ok : :missing, "connector reports configured? = #{provider.configured?}")
    lines << firm_app_line if provider.try(:firm_app?)
    lines.concat(address_lines(provider))
    lines << sandbox_line(provider)
    counts = connections(provider.key).map(&:status).tally
    lines << Line.new(:info, "real connections: #{counts.presence || 'none yet'}")
    lines
  end

  # slack-firm-owned-app — Slack needs no region keys; each firm creates its own app from CapHive's description
  def self.firm_app_line
    ready = SlackApp.where.not(saved_at: nil).count
    Line.new(:info, "no region keys: each firm sets up its own Slack app (Integrations › Slack › Set up your Slack app); " \
                    "firms with saved app details: #{ready}")
  end

  # BASE_URL builds redirect URIs and every "Open in CapHive" link in messages, so it is checked for all connectors
  def self.address_lines(provider)
    base = ENV.fetch("BASE_URL", nil)
    lines = [Line.new(base.present? ? :ok : :warn, "BASE_URL = #{base.presence || '(unset: http://localhost:3000 is used)'}")]
    return lines << Line.new(:info, "connected by a form (an address the firm pastes in); no app registration") if provider.connect_by_form?
    return lines << Line.new(:info, "connected with an API key the firm pastes in; no app registration") if provider.connect_by_key?
    return lines << Line.new(:info, "books arrive as an uploaded export; no app registration") if provider.uploads_exports?

    lines << Line.new(:info, "register this redirect URI with the vendor app: #{provider.redirect_uri}")
    # Connect links (portfolio companies): the founder's return address is registered beside the admin one
    lines << Line.new(:info, "and this one, for connect links sent to founders: #{provider.link_redirect_uri}") if provider.respond_to?(:link_redirect_uri) && provider.owner_types.include?("Investor")
    lines
  end

  def self.sandbox_line(provider)
    if IntegrationContractChecks.sandbox_credentials(provider.key).present?
      Line.new(:ok, "sandbox credentials integrations.#{provider.key}.sandbox (contracts can run live)")
    else
      Line.new(:info, "no integrations.#{provider.key}.sandbox credentials (integrations:live:contracts will skip)")
    end
  end

  # ── 2. Contracts against the vendor's sandbox (credentials integrations.<key>.sandbox) ─────────────
  # @return [Array<IntegrationContractChecks::Result>, nil] nil when there are no sandbox credentials
  def self.contracts(key) = IntegrationContractChecks.live(provider(key).key)

  # Real connections of one connector (or all), newest first
  def self.connections(key = nil)
    scope = IntegrationConnection.order(id: :desc).includes(:entity)
    scope = scope.where(provider: provider(key).key) if key.present?
    scope.reject(&:simulated?)
  end

  def initialize(connection, user: nil, execute: false, out: $stdout)
    @connection = connection
    @provider = connection.connector
    @user = user || connection.connected_by
    @execute = execute
    @out = out
  end

  # ── 3. Probe: read-only. Renews the sign-in (OAuth connectors) and runs the connector's GET contracts with
  # this connection's own credentials. Nothing is written to the external system. ──────────────────────
  # @return [Array<Line>]
  def probe
    lines = [Line.new(:info, "#{@connection.name} (connection #{@connection.id}, #{@connection.status})")]
    lines << Line.new(@connection.deliverable? ? :ok : :warn, "status #{@connection.status}#{" — #{@connection.last_error}" if @connection.last_error.present?}")
    lines << Line.new(IntegrationProviders.enabled?(@connection.entity, @provider) ? :ok : :missing,
                      "#{@provider.label} switched on for #{@connection.entity.name} (Admin › Entities › Enabled integrations)")
    lines << renew_line
    lines.concat(contract_lines)
  end

  # ── 4. Exercise: the connector's own actions now (Send test message, Sync now, Send all figures, Reconcile)
  # Writes to the external system, so a dry run unless execute: true. ──────────────────────────────────
  def applicable_steps
    steps = []
    steps << "test_message" if @provider.test_message?
    steps << "sync" if @provider.method(:sync_pass).owner != IntegrationProvider
    steps << "send_all" if @provider.send_all?
    steps << "reconcile" if @connection.provider == "xero_ledger"
    steps
  end

  # @return [Array<Line>]
  def exercise(steps = nil)
    steps = steps.presence || applicable_steps
    unknown = steps - applicable_steps
    raise Error, "#{@provider.label} has no #{unknown.join(', ')} step. Steps here: #{applicable_steps.join(', ')}" if unknown.any?
    raise Error, "Connection #{@connection.id} is #{@connection.status}; reconnect it first" unless @connection.deliverable?
    raise Error, IntegrationProviders.not_enabled_message(@provider) unless @connection.provider_enabled?
    return steps.map { |step| Line.new(:info, "dry run: would run #{step} on #{@connection.name}. Re-run with EXECUTE=1.") } unless @execute

    steps.map { |step| send(:"run_#{step}") }
  end

  # ── 5. Report: everything CapHive recorded for this connection since a time, as markdown for review ───
  # @return [String] the report's path
  def report(since: 1.day.ago)
    FileUtils.mkdir_p(Rails.root.join(REPORT_DIR))
    path = Rails.root.join(REPORT_DIR, "#{@connection.provider}-#{@connection.id}-#{Time.current.strftime('%Y%m%d%H%M%S')}.md")
    File.write(path, IntegrationLiveReport.new(@connection, since:).markdown)
    path.relative_path_from(Rails.root).to_s
  end

  private

  def renew_line
    return Line.new(:info, "no renewable sign-in for #{@provider.label} (nothing to renew)") unless @provider.respond_to?(:token_request) && @connection.credentials_hash["refresh_token"].present?

    IntegrationOauthSession.new(@connection, @provider).renew!(@connection.credentials_hash["access_token"].to_s)
    Line.new(:ok, "sign-in renewed: #{@provider.label} accepted CapHive's renewal token")
  rescue IntegrationProvider::Refused => e
    Line.new(:missing, "#{@provider.label} refused the renewal (#{e.message}); the connection needs reconnecting")
  rescue IntegrationProvider::Error, Faraday::Error => e
    Line.new(:warn, "renewal failed: #{e.class}: #{e.message}")
  end

  # The connector's read-only contracts with this connection's credentials and the real network
  def contract_lines
    gets = IntegrationContractChecks.contracts(@connection.provider).select { |c| c.dig("request", "method").to_s.upcase == "GET" }
    if gets.empty?
      next_step = applicable_steps.first ? "use exercise (#{applicable_steps.join(', ')}) instead" : "nothing to call"
      return [Line.new(:info, "no read-only contracts for #{@provider.label}; #{next_step}")]
    end

    checks = IntegrationContractChecks.new(@connection.provider, @connection.reload)
    http = @provider.real_http
    gets.map do |contract|
      result = checks.send(:check, http, contract)
      Line.new(result.ok ? :ok : :warn, "GET #{contract['name']}#{": #{result.problems.join('; ')}" unless result.ok}")
    rescue StandardError => e
      Line.new(:warn, "GET #{contract['name']}: #{e.class}: #{e.message.to_s.first(200)}")
    end
  end

  # As Integrations › Send test message (IntegrationConnectionsController#deliver_test_message)
  def run_test_message
    run = IntegrationSyncRun.create!(entity_id: @connection.entity_id, integration_connection: @connection, kind: "test_message",
                                     trigger: "manual", status: "running", created_by: @user, queued_at: Time.current,
                                     started_at: Time.current, attempts: 1)
    @provider.test_run(@connection, run)
    run.update!(status: "succeeded", finished_at: Time.current)
    @connection.record_success!
    Line.new(:ok, "test_message: sent (Activity entry #{run.id}). Check it arrived in #{@provider.label}.")
  rescue IntegrationProvider::Error => e
    run&.update!(status: "failed", finished_at: Time.current, error_message: "#{@provider.label}: #{e.class.name.demodulize}".first(255),
                 error_detail: e.message.to_s.first(2000))
    # The same consequences as the screen's button: refused → Needs reconnecting; unavailable → a failure
    case e
    when IntegrationProvider::Refused then @connection.mark_needs_reconnect!("#{@provider.label} refused the test message")
    when IntegrationProvider::Transient then @connection.record_failure!("#{@provider.label} was unavailable")
    end
    Line.new(:missing, "test_message: #{e.class.name.demodulize} — #{e.plain || e.message}")
  end

  # As Sync now, but in this process so the result is known when it returns
  def run_sync
    before = @connection.integration_sync_runs.maximum(:id).to_i
    IntegrationPassJob.perform_now(@connection.id, "manual", @user&.id)
    run = @connection.integration_sync_runs.where("id > ?", before).where(kind: "pass").order(:id).last
    return Line.new(:warn, "sync: no pass entry was recorded (paused, switched off or already running?)") unless run

    counts = "read #{run.read_count.to_i}, written #{run.written_count.to_i}, skipped #{run.skipped_count.to_i}, failed #{run.failed_count.to_i}"
    Line.new(run.status == "succeeded" ? :ok : :warn, "sync: #{run.status} (Activity entry #{run.id}; #{counts})#{" — #{run.error_message}" if run.error_message}")
  end

  # As Send all figures: queued for the delivery job (Sidekiq), so the report shows its result
  def run_send_all
    run = IntegrationSendAll.call(@connection, @user)
    Line.new(:ok, "send_all: queued (Activity entry #{run.id}); Sidekiq delivers it — run the report once it finishes")
  end

  # As the Reconcile tab: CapHive's figure beside Xero's, per mapped account and month
  def run_reconcile
    rows = Array(XeroLedgerReconcile.new(@connection).call)
    open = rows.select { |row| row.respond_to?(:settled?) && !row.settled? }
    return Line.new(:ok, "reconcile: #{rows.size} account-months compared, all settled") if open.empty?

    detail = open.first(10).map { |r| "#{r.month} #{r.code} #{r.label}: CapHive #{r.caphive} vs Xero #{r.xero}" }.join("; ")
    Line.new(:warn, "reconcile: #{open.size} of #{rows.size} account-months differ — #{detail}")
  rescue IntegrationProvider::Error => e
    Line.new(:warn, "reconcile: #{e.plain || e.message}")
  end
end
