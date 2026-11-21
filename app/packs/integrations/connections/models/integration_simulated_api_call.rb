# Every request between CapHive and a mocked vendor API, in both directions, with secrets masked
# (openspec/changes/integration-simulated-systems, card ⑦ and D10). Kept for the last 1,000 calls per
# connection. Worked examples H4, H8.
class IntegrationSimulatedApiCall < ApplicationRecord
  KEEP = 1_000
  BODY_LIMIT = 16.kilobytes
  SECRET_PARAMS = %w[code client_secret access_token token refresh_token].freeze

  belongs_to :entity
  belongs_to :integration_connection, optional: true

  validates :direction, inclusion: { in: %w[outbound inbound] }

  scope :newest_first, -> { order(id: :desc) }

  def self.record!(entity_id:, connection:, direction:, method:, url:, request_headers:, request_body:,
                   status:, response_headers:, response_body:, duration_ms:, fault: nil)
    call = create!(entity_id:, integration_connection: connection, direction:, http_method: method.to_s.upcase,
                   url: mask_url(url), request_headers: mask_headers(request_headers), request_body: mask_body(request_body),
                   status:, response_headers: mask_headers(response_headers), response_body: mask_body(response_body),
                   duration_ms:, fault_applied: fault)
    prune!(connection) if connection
    call
  end

  # H4 — the webhook's secret path segment and secret query values are masked
  def self.mask_url(url)
    uri = URI.parse(url.to_s)
    # Only Slack's webhook path holds a secret; other vendors' paths (Salesforce /services/data/…) are kept
    uri.path = uri.path.sub(%r{\A(/services/[^/]+/[^/]+/)(.+)\z}) { "#{::Regexp.last_match(1)}***" } if uri.host == "hooks.slack.com"
    if uri.query
      params = Rack::Utils.parse_query(uri.query).to_h { |k, v| [k, SECRET_PARAMS.include?(k) ? "[masked]" : v] }
      uri.query = Rack::Utils.build_query(params)
    end
    uri.to_s.first(2048)
  rescue URI::InvalidURIError
    "[unparseable url]"
  end

  def self.mask_headers(headers)
    headers.to_h.to_h do |name, value|
      case name.to_s.downcase
      when "authorization" then [name, value.to_s.start_with?("Basic") ? "Basic [client credentials]" : "Bearer …#{value.to_s.last(4)}"]
      when "x-slack-signature" then [name, "v0=…#{value.to_s.last(6)}"]
      else [name, value.to_s.first(500)]
      end
    end
  end

  def self.mask_body(body)
    text = body.to_s
    SECRET_PARAMS.each do |param|
      text = text.gsub(/("#{param}"\s*:\s*")[^"]*(")/, "\\1[masked]\\2").gsub(/(\b#{param}=)[^&\s]*/, "\\1[masked]")
    end
    text = text.gsub(%r{(https://hooks\.slack\.com/services/[^/"]+/[^/"]+/)[^"\s]+}, "\\1***")
    text.first(BODY_LIMIT)
  end

  def self.prune!(connection)
    cutoff = where(integration_connection_id: connection.id).newest_first.offset(KEEP).pick(:id)
    where(integration_connection_id: connection.id).where(id: ..cutoff).delete_all if cutoff
  end
end
