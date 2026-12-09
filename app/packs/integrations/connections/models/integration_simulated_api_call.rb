# Every request between CapHive and a mocked vendor API, in both directions, with secrets masked
# (openspec/changes/integration-simulated-systems, card ⑦ and D10). Kept for the last 1,000 calls per
# connection. Worked examples H4, H8.
class IntegrationSimulatedApiCall < ApplicationRecord
  KEEP = 1_000
  BODY_LIMIT = 16.kilobytes
  # sig: a Teams Workflows address's signature (teams-alerts X5)
  # plaid-bank-feed: Plaid sends its secret and tokens in the JSON body
  SECRET_PARAMS = %w[code client_secret access_token token refresh_token sig secret public_token link_token].freeze

  belongs_to :entity
  belongs_to :integration_connection, optional: true

  validates :direction, inclusion: { in: %w[outbound inbound] }

  scope :newest_first, -> { order(id: :desc) }

  def self.record!(entity_id:, connection:, direction:, method:, url:, request_headers:, request_body:,
                   status:, response_headers:, response_body:, duration_ms:, fault: nil)
    tax = tax_id_fields(connection)
    call = create!(entity_id:, integration_connection: connection, direction:, http_method: method.to_s.upcase,
                   url: mask_url(mask_tax_url(url, tax)), request_headers: mask_headers(request_headers),
                   request_body: mask_tax_request(mask_body(request_body), tax),
                   status:, response_headers: mask_headers(response_headers), response_body: mask_tax_body(mask_body(response_body), tax),
                   duration_ms:, fault_applied: fault)
    prune!(connection) if connection
    call
  end

  # integration-field-mapping D7 — investors' tax ids (a match key's field) are personal data: masked in the
  # logged query (`PAN__c IN (…)`) and in the answer ("PAN__c":"…")
  def self.tax_id_fields(connection)
    keys = connection&.settings_hash&.dig("field_mapping", "match_keys")
    Array(keys).select { |k| k.is_a?(Hash) && k["key"] == "tax_id" && k["field"].to_s.match?(/\A\w+\z/) }.pluck("field")
  end

  def self.mask_tax_url(url, fields)
    return url if url.blank? || fields.empty?

    uri = URI.parse(url.to_s)
    return url unless uri.query

    params = Rack::Utils.parse_query(uri.query).to_h do |k, v|
      case k
      when "q" then [k, fields.reduce(v.to_s) { |soql, f| soql.gsub(/(\b#{f}\s+IN\s*\()[^)]*/i, "\\1[masked]") }]
      # crm-connectors-hubspot-dynamics S7 — Dataverse: `pan eq '…' or pan eq '…'`
      when "$filter" then [k, fields.reduce(v.to_s) { |odata, f| odata.gsub(/(\b#{f}\s+eq\s+)'(?:[^']|'')*'/i, "\\1'[masked]'") }]
      else [k, v]
      end
    end
    uri.query = Rack::Utils.build_query(params)
    uri.to_s
  rescue URI::InvalidURIError, ArgumentError # Rack's query errors are ArgumentErrors
    # Never let masking fail the call it logs; an unreadable query can't be shown, so it isn't kept
    url.to_s.sub(/\?.*\z/, "?[query not shown]")
  end

  # crm-connectors-hubspot-dynamics S7 — HubSpot search filters carry the values in the request body:
  # {"propertyName":"pan","operator":"IN","values":[…]}
  def self.mask_tax_request(body, fields)
    return body if body.blank? || fields.empty?

    fields.reduce(body.to_s) { |out, f| out.gsub(/("propertyName"\s*:\s*"#{f}"[^}]*?"values?"\s*:\s*)(\[[^\]]*\]|"[^"]*")/, "\\1\"[masked]\"") }
  end

  def self.mask_tax_body(body, fields)
    return body if body.blank? || fields.empty?

    fields.reduce(body.to_s) { |out, f| out.gsub(/("#{f}"\s*:\s*")[^"]*(")/, "\\1[masked]\\2") }
  end

  # H4 — the webhook's secret path segment and secret query values are masked
  def self.mask_url(url)
    uri = URI.parse(url.to_s)
    # Only Slack's webhook path holds a secret; other vendors' paths (Salesforce /services/data/…) are kept
    uri.path = uri.path.sub(%r{\A(/services/[^/]+/[^/]+/)(.+)\z}) { "#{::Regexp.last_match(1)}***" } if uri.host == "hooks.slack.com"
    # crm-connectors-hubspot-dynamics S4, X15 — HubSpot puts tokens in the path of its token lookup and revoke
    uri.path = uri.path.sub(%r{\A(/oauth/v1/(?:access|refresh)-tokens/).+\z}, "\\1***") if uri.host == "api.hubapi.com"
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
    # Bodies arrive as bytes (Rack input, Faraday): read them as UTF-8 so a "·" or "₹" logs on every database
    text = body.to_s.dup.force_encoding(Encoding::UTF_8)
    # document-storage-sync — a file's bytes (an upload) are logged as their size, not as scrambled text
    return "[#{body.to_s.bytesize} bytes of file content]" unless text.valid_encoding?

    text = text.scrub("?")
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
