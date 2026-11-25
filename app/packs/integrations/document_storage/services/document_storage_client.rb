# What the three storage clients share (document-storage-sync ⑤): JSON requests through the Faraday connection
# they are given (the network, or the vendor's mock), one renewal of the session on 401, and the read of a
# Retry-After. Each vendor's client classifies its own error answers (classify!). Never builds its own connection.
class DocumentStorageClient
  # Bytes a resumable upload sends per request. Class-level so a feature can lower the thresholds to exercise
  # the resumable path with a small file.
  class_attribute :simple_upload_max, :chunk_size

  DEFAULT_RETRY = 30 # seconds, when a vendor rate limits without saying how long

  def initialize(http:, session:)
    @http = http
    @session = session
  end

  private

  # @return [Faraday::Response] for a 2xx (or a status listed in `ok`); raises a classified error otherwise
  def request(method, url, body: nil, headers: {}, params: nil, ok: [], auth: true, renewed: false)
    token = auth ? @session.access_token : nil
    all = headers.dup
    all["Authorization"] = "Bearer #{token}" if auth
    response = @http.run_request(method, url, body, all) do |req|
      req.params.update(params) if params
      req.options.open_timeout = 5
      req.options.timeout = 120
    end
    return response if response.status.between?(200, 299) || ok.include?(response.status)
    return renew_and_retry(method, url, body, headers, params, ok, token) if response.status == 401 && auth && !renewed

    classify!(response)
  rescue Faraday::Error => e
    raise IntegrationProvider::Transient, e.class.name
  end

  def json(method, url, body: nil, params: nil, ok: [], headers: {})
    response = request(method, url, body: body&.to_json, params:, ok:,
                                    headers: { "Content-Type" => "application/json", "Accept" => "application/json" }.merge(headers))
    [response.status, parse(response.body)]
  end

  def renew_and_retry(method, url, body, headers, params, ok, token)
    @session.renew!(token)
    request(method, url, body:, headers:, params:, ok:, renewed: true)
  end

  def parse(text)
    text.to_s.strip.empty? ? {} : JSON.parse(text.to_s)
  rescue JSON::ParserError
    raise IntegrationProvider::Transient, "#{vendor_label} sent an unreadable answer"
  end

  def parse_error(response)
    parsed = JSON.parse(response.body.to_s)
    parsed.is_a?(Hash) ? parsed : {}
  rescue JSON::ParserError
    {}
  end

  def retry_after(response)
    seconds = response.headers["Retry-After"].to_i
    seconds.positive? ? seconds : DEFAULT_RETRY
  end

  # Reads the whole of a small file; a resumable upload reads chunk by chunk
  def read_all(io)
    io.rewind
    io.read.to_s
  end

  def each_chunk(io, size)
    io.rewind
    offset = 0
    while offset < size
      chunk = io.read([chunk_size, size - offset].min).to_s
      raise IntegrationProvider::Transient, "the file ended early" if chunk.empty?

      yield chunk, offset
      offset += chunk.bytesize
    end
  end

  def transient!(response, message)
    raise IntegrationProvider::Transient.new(message.truncate(300), retry_after: retry_after(response))
  end

  def refused!(message) = raise(IntegrationProvider::Refused.new(message.truncate(300), plain: "#{vendor_label} refused CapHive's access"))
  def rejected!(message, plain) = raise(IntegrationProvider::Rejected.new(message.truncate(300), plain:))
end
