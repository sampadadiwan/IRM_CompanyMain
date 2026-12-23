# ⑨ Contract checks (openspec/changes/integration-simulated-systems D8, card ⑨): the same HTTP requests a connector's
# client makes, with the response shape the real vendor documents, kept in app/packs/integrations/<key>/simulator/
# contracts.yml. Run against the in-process mock always (Cucumber), and against the vendor's sandbox only when the
# region has `integrations.<key>.sandbox` credentials — so a simulator can't quietly drift from the system it imitates.
#
#   contracts:
#     - name: webhook post accepted
#       covers: post_webhook                       # the client method this request stands for (catalogue check)
#       request: { method: POST, url: "{{credentials.webhook_url}}", headers: {…}, body: {…} | "text" }
#       expect: { status: 200, body_shape: "string" | { ok: boolean, error: "string?" } | [ { Id: string } ] }
#
# Placeholders fill from the simulated connection: {{credentials.x}}, {{settings.x}}, {{connection.x}},
# {{secret}} (the webhook secret) and {{signature}} (a webhook signature over the request body).
# body_shape compares keys and types, not values: string, number, boolean, object, array, null; "x?" = x or null;
# a Hash = an object with those keys (others allowed); [shape] = an array whose items have that shape.
# Worked examples H7, E12, X11.
class IntegrationContractChecks
  Result = Data.define(:name, :ok, :problems)

  # Client classes and the connectors whose contracts cover them (E12: every public method has a contract)
  CLIENTS = { "SlackClient" => %w[slack], "SalesforceClient" => %w[salesforce], "XeroClient" => %w[xero xero_ledger],
              "WebhookClient" => %w[webhook], "HubspotClient" => %w[hubspot], "DynamicsClient" => %w[dynamics],
              "TeamsClient" => %w[teams], "SharepointClient" => %w[sharepoint], "GoogleDriveClient" => %w[google_drive],
              "BoxClient" => %w[box],
              "QuickbooksClient" => %w[quickbooks], "ZohoBooksClient" => %w[zoho_books], "TallyClient" => %w[tally], "PlaidClient" => %w[plaid],
              "GranolaClient" => %w[granola] }.freeze

  TYPES = { "string" => String, "number" => Numeric, "boolean" => [TrueClass, FalseClass], "object" => Hash, "array" => Array,
            "null" => NilClass }.freeze

  # Public client methods that read the last answer rather than make a request
  NOT_REQUESTS = %i[usage day_remaining].freeze

  def self.contracts(key)
    path = Rails.root.join("app/packs/integrations/#{key}/simulator/contracts.yml")
    path.exist? ? Array(YAML.safe_load_file(path)["contracts"]) : []
  end

  # E12 — connectors with a mock but no contracts, and client methods no contract covers: [problem]
  def self.catalogue_problems
    problems = IntegrationMockApis.keys.filter_map { |key| "#{key} has a mock API but no contracts.yml" if contracts(key).empty? }
    CLIENTS.each do |client, keys|
      covered = keys.flat_map { |key| contracts(key).map { |c| c["covers"].to_s } }.to_set
      missing = client.constantize.public_instance_methods(false) - covered.map(&:to_sym) - NOT_REQUESTS
      problems << "#{client}##{missing.sort.join(', #')} has no contract" if missing.any?
    end
    problems
  end

  # X11 — the sandbox credentials of a connector, or nil (then live checks are skipped)
  def self.sandbox_credentials(key) = Rails.application.credentials.dig(:integrations, key.to_sym, :sandbox)

  def initialize(key, connection)
    @key = key
    @connection = connection
  end

  # H7 — every contract against the mock through the connector's own mock transport
  # @return [Array<Result>]
  def run
    http = IntegrationMockTransport.connection_for(provider_key: @key, connection: @connection)
    self.class.contracts(@key).map { |contract| check(http, contract) }
  end

  # D8 — the same contracts against the vendor's sandbox: an unsaved connection holding the sandbox credentials
  # ({ credentials: {…}, settings: {…}, external_account_id: … }) and the network. Nil without credentials (X11).
  def self.live(key)
    sandbox = sandbox_credentials(key)
    return nil if sandbox.blank?

    sandbox = sandbox.to_h.deep_stringify_keys
    connection = IntegrationConnection.new(provider: key, credentials: sandbox.fetch("credentials", {}).to_json,
                                           settings: sandbox.fetch("settings", {}), external_account_id: sandbox["external_account_id"])
    checks = new(key, connection)
    http = IntegrationProviders.fetch(key).real_http
    contracts(key).map { |contract| checks.send(:check, http, contract) }
  end

  # One contract (used by the drift check in features: a wrong shape must be reported)
  def check_one(contract)
    check(IntegrationMockTransport.connection_for(provider_key: @key, connection: @connection), contract)
  end

  private

  def check(http, contract)
    request = contract.fetch("request")
    body = render_body(request["body"])
    headers = (request["headers"] || {}).transform_values { |v| fill(v.to_s, body) }
    response = http.run_request(request.fetch("method").downcase.to_sym, fill(request.fetch("url"), body), body, headers)
    expect = contract.fetch("expect")
    problems = []
    problems << "status #{response.status}, expected #{expect['status']}" if expect["status"] && response.status != expect["status"].to_i
    problems.concat(shape_problems(parse(response.body.to_s), expect["body_shape"], "body")) if expect.key?("body_shape")
    Result.new(name: contract["name"], ok: problems.empty?, problems:)
  rescue StandardError => e
    Result.new(name: contract["name"], ok: false, problems: ["#{e.class}: #{e.message.truncate(120)}"])
  end

  def render_body(body)
    case body
    when nil then nil
    when String then fill(body, nil)
    else deep_fill(body).to_json
    end
  end

  def deep_fill(value)
    case value
    when Hash then value.transform_values { |v| deep_fill(v) }
    when Array then value.map { |v| deep_fill(v) }
    when String then fill(value, nil)
    else value
    end
  end

  def fill(text, body)
    text.gsub(/\{\{\s*([\w.]+)\s*\}\}/) do
      name = Regexp.last_match(1)
      case name
      when "secret" then @connection.credentials_hash["secret"].to_s
      when "signature" then WebhookSignature.header(@connection.connector.signing_secrets(@connection), body.to_s)
      when /\Acredentials\.(\w+)\z/ then @connection.credentials_hash[Regexp.last_match(1)].to_s
      when /\Asettings\.(\w+)\z/ then @connection.settings_hash[Regexp.last_match(1)].to_s
      when /\Aconnection\.(\w+)\z/ then @connection.public_send(Regexp.last_match(1)).to_s
      else raise ArgumentError, "unknown placeholder #{name}"
      end
    end
  end

  def parse(text)
    JSON.parse(text)
  rescue JSON::ParserError
    text
  end

  def shape_problems(value, shape, path)
    case shape
    when Hash
      return ["#{path} is #{type_name(value)}, expected an object"] unless value.is_a?(Hash)

      shape.flat_map { |key, inner| value.key?(key) || inner.to_s.end_with?("?") ? shape_problems(value[key], inner, "#{path}.#{key}") : ["#{path}.#{key} is missing"] }
    when Array
      return ["#{path} is #{type_name(value)}, expected an array"] unless value.is_a?(Array)

      value.first(5).each_with_index.flat_map { |item, i| shape_problems(item, shape.first, "#{path}[#{i}]") }
    else
      name = shape.to_s.delete_suffix("?")
      return [] if shape.to_s.end_with?("?") && value.nil?

      Array(TYPES.fetch(name)).any? { |klass| value.is_a?(klass) } ? [] : ["#{path} is #{type_name(value)}, expected #{shape}"]
    end
  end

  def type_name(value) = TYPES.find { |_, klass| Array(klass).any? { |k| value.is_a?(k) } }&.first || value.class.name
end
