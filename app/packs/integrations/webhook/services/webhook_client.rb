# Posts one signed message to a webhook endpoint (openspec/changes/integration-webhook-out D6, D7).
# - Real connections: resolves the host itself, refuses if any address is private (WebhookAddress),
#   and connects to the checked IP (Net::HTTP#ipaddr=) with the host name kept for SNI and the
#   certificate check, so DNS can't be re-pointed between the check and the post. Redirects are never
#   followed; open 5 s, read 10 s; at most 256 KB of the answer is read.
# - Simulated connections: the same request through the connector's mock transport (no network).
# Answers become the connector error kinds the delivery job already handles (Slack's taxonomy).
# Worked examples H2, E1–E3, X6–X8.
class WebhookClient
  OPEN_TIMEOUT = 5
  READ_TIMEOUT = 10
  MAX_ANSWER_BYTES = 256.kilobytes
  USER_AGENT = "CapHive-Webhooks/1.0".freeze
  REFUSED_STATUSES = [401, 403, 410].freeze

  REDIRECTED = "The endpoint redirected; give CapHive the final address".freeze

  Answer = Data.define(:status, :retry_after)

  # http: a Faraday connection (the mock transport) for a simulated connection; nil for the network
  def initialize(http: nil)
    @http = http
  end

  # url: the endpoint; body: the JSON text that was signed; headers: the X-CapHive-* headers
  def post(url, body, headers)
    headers = { "Content-Type" => "application/json", "User-Agent" => USER_AGENT }.merge(headers)
    answer = @http ? post_simulated(url, body, headers) : post_network(url, body, headers)
    classify!(answer)
  end

  private

  def post_simulated(url, body, headers)
    response = @http.post(url) do |req|
      req.headers.update(headers)
      req.body = body
    end
    Answer.new(status: response.status, retry_after: response.headers["Retry-After"])
  end

  # E1 — the address is checked again before every delivery; nothing is sent when it now resolves
  # to a private network
  def post_network(url, body, headers)
    uri = WebhookAddress.parse!(url)
    ip = WebhookAddress.resolve!(uri.host)
    http = Net::HTTP.new(uri.host, uri.port)
    http.ipaddr = ip
    http.use_ssl = true
    http.verify_mode = OpenSSL::SSL::VERIFY_PEER
    http.open_timeout = OPEN_TIMEOUT
    http.read_timeout = READ_TIMEOUT
    http.write_timeout = READ_TIMEOUT
    request = Net::HTTP::Post.new(uri.request_uri.presence || "/", headers)
    request.body = body
    http.start do |conn|
      conn.request(request) do |response|
        read_capped(response)
        return Answer.new(status: response.code.to_i, retry_after: response["Retry-After"])
      end
    end
  rescue WebhookAddress::Invalid => e
    raise IntegrationProvider::Rejected.new(e.message, plain: e.message)
  rescue Net::OpenTimeout, Net::ReadTimeout, Net::WriteTimeout, Timeout::Error
    raise IntegrationProvider::Transient.new("timeout", plain: "The endpoint didn't answer within #{READ_TIMEOUT} seconds")
  rescue OpenSSL::SSL::SSLError => e
    raise IntegrationProvider::Rejected.new("tls: #{e.class.name}", plain: "The endpoint's HTTPS certificate wasn't accepted")
  rescue SystemCallError, SocketError, IOError => e
    raise IntegrationProvider::Transient.new(e.class.name, plain: "CapHive couldn't reach the endpoint")
  end

  # The answer body is never used; read at most 256 KB so a huge answer can't hold the job
  def read_capped(response)
    read = 0
    response.read_body do |chunk|
      read += chunk.bytesize
      break if read >= MAX_ANSWER_BYTES
    end
  rescue IOError
    nil
  end

  def classify!(answer)
    status = answer.status
    return true if (200..299).cover?(status)

    if status == 429 || status >= 500
      raise IntegrationProvider::Transient.new("HTTP #{status}", plain: "The endpoint was unavailable (#{status})",
                                                                 retry_after: retry_after_seconds(answer.retry_after))
    end
    raise IntegrationProvider::Refused, "HTTP #{status}" if self.class::REFUSED_STATUSES.include?(status) # X6
    raise IntegrationProvider::Rejected.new("HTTP #{status}", plain: REDIRECTED) if (300..399).cover?(status) # X8

    raise IntegrationProvider::Rejected.new("HTTP #{status}", plain: "The endpoint rejected it (#{status})") # X7
  end

  # E3 — seconds, or an HTTP date; capped at an hour so a receiver can't park a job forever
  def retry_after_seconds(value)
    return nil if value.blank?

    seconds = value.to_s.match?(/\A\d+\z/) ? value.to_i : (Time.httpdate(value.to_s) - Time.current).ceil
    seconds.clamp(0, 3600)
  rescue ArgumentError
    nil
  end
end
