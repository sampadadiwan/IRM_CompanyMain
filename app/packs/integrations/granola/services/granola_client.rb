# Thin client for Granola's public API (openspec/changes/granola-notes-sync, card ②). One way only: it has the two
# GET requests CapHive needs and nothing that could change Granola (D1, E12). Errors become the framework's:
# - Refused (never retried → Needs reconnecting): the key is wrong, or Granola blocks it (401, 403 — X1, X4, X12)
# - Transient (retried 1/2/5/10/15 min): rate limit, outage, timeout (X5)
# - Rejected (Failed, connection unchanged): any other answer
# The host is fixed, never taken from data (security item 15). A simulated connection's HTTP is the in-process mock.
class GranolaClient
  HOST = "public-api.granola.ai".freeze
  BASE = "https://#{HOST}/v1".freeze
  PAGE_SIZE = 30 # Granola's maximum
  NOTE_ID = /\Anot_[a-zA-Z0-9]{14}\z/
  # Plain words for each refusal, shown on the connection page and in the alert (LLD › Error Mapping)
  REFUSALS = {
    "INVALID_API_KEY" => "Granola rejected the API key",
    "MISSING_API_KEY" => "Granola rejected the API key",
    "SUBSCRIPTION_INACTIVE" => "Granola says the workspace's subscription is not active",
    "ACCOUNT_SUSPENDED" => "Granola says the key owner's account is suspended",
    "IP_ALLOWLIST_DENIED" => "Granola's IP allowlist blocks CapHive"
  }.freeze

  # Seconds between calls: Granola allows 5 a second sustained (security item 10)
  SPACING = 0.2

  def initialize(http:, api_key:, spacing: 0)
    @http = http
    @api_key = api_key
    @spacing = spacing
  end

  # One page of meetings that have a summary, newest first. @return [Hash] "notes", "hasMore", "cursor"
  def list_notes(created_after: nil, updated_after: nil, cursor: nil, page_size: PAGE_SIZE)
    params = { page_size:, cursor:, created_after: created_after&.utc&.iso8601, updated_after: updated_after&.utc&.iso8601 }.compact
    get("/notes?#{URI.encode_www_form(params)}")
  end

  # One meeting with its summary and attendees (never the transcript); nil when Granola no longer shows it to this key
  def get_note(id)
    raise IntegrationProvider::Rejected, "not a Granola note id" unless id.to_s.match?(NOTE_ID)

    get("/notes/#{id}", missing: nil)
  end

  private

  def get(path, **options)
    sleep(@spacing) if @called && @spacing.positive?
    @called = true
    response = @http.get("#{BASE}#{path}", nil, { "Authorization" => "Bearer #{@api_key}", "Accept" => "application/json" })
    json = parse(response.body)
    if response.status == 200
      # An unreadable answer is tried again, never taken for "no meetings": the read point would pass them by
      raise IntegrationProvider::Transient, "Granola sent an unreadable answer" if json.nil?

      return json
    end
    return options[:missing] if response.status == 404 && options.key?(:missing)

    raise_for(response, json)
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  def parse(text)
    json = JSON.parse(text.to_s)
    json if json.is_a?(Hash)
  rescue JSON::ParserError
    nil
  end

  # The message carries the status and Granola's code only — never the key or a meeting's content
  def raise_for(response, json)
    json ||= {}
    code = (json["code"] || (json["error"].is_a?(Hash) ? json["error"]["code"] : json["error"])).to_s.first(60)
    message = "Granola #{response.status} #{code}".strip
    case response.status
    when 401 then raise IntegrationProvider::Refused.new(message, plain: REFUSALS.fetch(code, REFUSALS["INVALID_API_KEY"]))
    when 403 then raise IntegrationProvider::Refused.new(message, plain: REFUSALS.fetch(code, "Granola doesn't allow this key to read notes"))
    when 429 then raise IntegrationProvider::Transient.new(message, retry_after: response.headers["Retry-After"].to_i)
    when 500.. then raise IntegrationProvider::Transient, message
    else raise IntegrationProvider::Rejected.new(message, plain: "Granola rejected the request (#{code.presence || response.status})")
    end
  end
end
