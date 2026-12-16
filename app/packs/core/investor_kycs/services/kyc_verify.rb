class KycVerify
  include HTTParty

  # Raised when Digio can't be reached or answers with something that isn't a usable reply (timeout,
  # connection error, 5xx, non-JSON). CkycKraService turns it into "the registry isn't responding", or, when a 5xx
  # carried Digio's JSON reply (reply), explains it with Digio's own message.
  class RegistryUnavailable < StandardError
    # reason: why a direct CERSAI call gave no usable answer (:timeout, :unverified, ...); nil for Digio calls
    attr_reader :reply, :reason

    def initialize(message = nil, reply: nil, reason: nil)
      super(message)
      @reply = reply
      @reason = reason
    end
  end

  # Without these a hung Digio call held the web request for Net::HTTP's 60 s default
  TIMEOUTS = { open_timeout: 10, read_timeout: 30 }.freeze
  NETWORK_ERRORS = [Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNREFUSED, Errno::ECONNRESET, Errno::EHOSTUNREACH,
                    SocketError, OpenSSL::SSL::SSLError, EOFError].freeze

  BASE_URL = ENV.fetch("DIGIO_BASE_URL", nil)
  AUTH_TOKEN = Base64.strict_encode64("#{Rails.application.credentials[:DIGIO_CLIENT_ID]}:#{Rails.application.credentials[:DIGIO_SECRET]}")

  def verify_pan_exists(pan, kyc_data)
    response = api_verify_pan_exists(pan)
    json_response = JSON.parse(response.body)
    store_kyc_data(kyc_data, json_response)
    json_response
  end

  def verify_bank(full_name, account_number, ifsc)
    HTTParty.post("#{BASE_URL}/client/verify/bank_account", headers: auth_headers_json, body: { unique_request_id: SecureRandom.hex(10), beneficiary_account_no: account_number, beneficiary_ifsc: ifsc, beneficiary_name: full_name }.to_json)
  end

  def verify_pan_card(file)
    file.download do |tmp_file|
      file_path = tmp_file.path
      response = api_verify_pan_card(file_path)
      JSON.parse(response.body)
    end
  end

  # CKYC 1.0 calls go straight to CERSAI's v1.3 API, signed with the fund's own key (Ckyc::Cersai::Gateway), and come
  # back in the hash shape Digio's v1.3 answers had, which is what CkycKraService reads
  # (openspec/changes/ckyc-direct-cersai-1-3). CKYC_PATH and the api_* CKYC methods below are the old route through a
  # fund's DigiCKYC service: kept, not called.
  CKYC_PATH = "/digio-ckyc/v4/client/kyc/ckyc".freeze

  # The fund has no usable CKYC connection (none, not Live and tested, no signing key, or outside India)
  class CkycNotSetUp < StandardError; end

  # CERSAI refused the fund's own set-up: its IP, signature, FI code or the request time (Ckyc::Cersai::Refusal).
  # Nothing about the investor was checked.
  class CkycSetupRefused < StandardError
    attr_reader :kind, :registry_text

    def initialize(registry_text, kind:)
      @registry_text = registry_text
      @kind = kind
      super("CERSAI refused the fund's setup (#{kind}): #{registry_text}")
    end
  end

  # CVL refused the fund's own KRA login, keys, IP or privileges (Kra::Cvl). Nothing about the investor was checked.
  class KraSetupRefused < StandardError
    attr_reader :code, :registry_text

    def initialize(code, registry_text = nil)
      @code = code
      @registry_text = registry_text
      super(["CVL refused the fund's KRA account", code, registry_text].compact_blank.join(": "))
    end
  end

  # Search by PAN (H7). One record: search_response.ckyc_reference_id; several: search_results
  def search_ckyc(ckyc_data)
    ckyc_call(ckyc_data) { |gateway| gateway.search(pan: ckyc_data.PAN) }
  end

  # Sends an OTP to the record's registered mobile, if the mobile typed matches it. The reply's request_id
  # is what the download (and a resend) is made against.
  def send_otp(ckyc_data)
    ckyc_call(ckyc_data) { |gateway| gateway.request_otp(reference_id: ckyc_data.external_identifier, mobile: ckyc_data.phone) }
  end

  # A business (legal entity) record: CERSAI sends no OTP, it checks the date of incorporation against the record
  def download_business_ckyc(ckyc_data)
    ckyc_call(ckyc_data) { |gateway| gateway.download_business(reference_id: ckyc_data.external_identifier, incorporated_on: ckyc_data.birth_date) }
  end

  # Downloads the record with the OTP (H15: the only call that fetches a record for an individual)
  def download_ckyc_response(otp, ckyc_data, request_id)
    ckyc_call(ckyc_data) { |gateway| gateway.validate_otp(request_id:, otp:) }
  end

  # A resend keeps the pending request's number. CERSAI answers it with text: "OTP re-sent successfully ...".
  def resend_ckyc_otp(ckyc_data, request_id)
    ckyc_call(ckyc_data) { |gateway| gateway.resend_otp(request_id:) }
  end

  # Digio's KRA fetch endpoint. get_pan_details, which we used to call, now answers API_DEPRECATED.
  KRA_FETCH_PATH = "/v3/client/kyc/kra/download_pan".freeze

  # API to fetch KRA details using PAN and DOB.
  # H1/E2/E3: Digio wants the date day-first (DD/MM/YYYY) - the date of incorporation for a company goes in
  # the same field. fetch_type "E" asks for data only, no images. service_provider is the KRA agency set for the
  # entity (EntitySetting#kra_service_provider: NDML, CDSL or CAMS).
  def get_kra_pan_response(kra_data)
    # A fund with its own tested CVL login is looked up at CVL, with no fallback to Digio (kra-direct-cvl D1)
    connection = kra_data.entity&.kra_connection
    return cvl_kra_lookup(kra_data, connection) if connection&.usable?

    request_body = {
      pan_no: kra_data.PAN,
      dob: kra_data.birth_date&.strftime("%d/%m/%Y"),
      fetch_type: "E",
      unique_request_id: SecureRandom.hex(10),
      service_provider: kra_data.entity&.entity_setting&.kra_service_provider
    }.compact

    json_response = parse_registry_response { api_get_kra_pan_response(request_body) }
    store_kyc_data(kra_data, json_response, request: request_body)
    json_response
  end

  private

  # The call log gets the inquiry and the fetch, whether or not the lookup finished
  def cvl_kra_lookup(kra_data, connection)
    gateway = Kra::Cvl::Gateway.new(connection)
    gateway.lookup(pan: kra_data.PAN, date: kra_data.birth_date)
  ensure
    gateway&.exchanges&.each { |exchange| store_kyc_data(kra_data, exchange[:response], request: exchange[:request]) }
  end

  # One CKYC 1.0 step. The call log gets the gateway's summary of what was asked and the answer without its
  # photos and documents, never the XML, keys, signature or OTP (H16).
  def ckyc_call(ckyc_data)
    connection = ckyc_data.entity&.ckyc_connection
    raise CkycNotSetUp, "No usable CKYC connection for entity #{ckyc_data.entity_id}" unless connection&.usable?

    gateway = Ckyc::Cersai::Gateway.new(connection)
    response = yield gateway
    store_kyc_data(ckyc_data, Ckyc::Cersai::Translator.without_files(response), request: gateway.last_exchange)
    response
  end

  # Stable per investor KYC and carries no PAN, name or phone
  def ckyc_customer_id(ckyc_data)
    "KYC-#{ckyc_data.investor_kyc_id}"
  end

  def ckyc_fi_code(ckyc_data)
    ckyc_data.entity&.entity_setting&.fi_code
  end

  # [base URL, Basic auth] of the fund's DigiCKYC service
  def ckyc_service(ckyc_data)
    connection = ckyc_data.entity&.ckyc_connection
    raise CkycNotSetUp, "No usable CKYC connection for entity #{ckyc_data.entity_id}" unless connection&.usable?

    [connection.service_url.to_s.chomp("/"), Base64.strict_encode64("#{connection.api_client_id}:#{connection.api_client_secret}")]
  end

  def auth_headers_json
    {
      "authorization" => "Basic #{AUTH_TOKEN}",
      "Content-Type" => "application/json"
    }
  end

  def auth_headers_multipart
    {
      "authorization" => "Basic #{AUTH_TOKEN}",
      "Content-Type" => "multipart/form-data"
    }
  end

  # The Digio account KRA calls use (CKYC calls each fund's own DigiCKYC service: #ckyc_service, Ckyc::Client). Digio's
  # sandbox has no real registry data, so staging carries the live account's keys as DIGIO_CLIENT_ID_PROD /
  # DIGIO_SECRET_PROD with DIGIO_BASE_URL_PROD, and its KRA calls go to live Digio (paid, real records).
  # Production's own account is already live. Without those keys (development) the environment's own account is
  # used, which is the sandbox.
  def digio_credentials
    live_id = Rails.application.credentials[:DIGIO_CLIENT_ID_PROD]
    live_secret = Rails.application.credentials[:DIGIO_SECRET_PROD]
    live_url = ENV.fetch("DIGIO_BASE_URL_PROD", nil)
    return [BASE_URL, AUTH_TOKEN] if Rails.env.production? || [live_id, live_secret, live_url].any?(&:blank?)

    [live_url, Base64.strict_encode64("#{live_id}:#{live_secret}")]
  end

  # Runs one Digio call and returns its JSON body. A 4xx with a JSON body is a normal "no" from the
  # registry (not found, wrong OTP, ...) and is returned for the caller to explain; anything else is
  # RegistryUnavailable.
  def parse_registry_response
    response = yield
    # A 5xx may still carry Digio's reply, e.g. WEBERR-001 when CVL refuses the KRA login set up in KRA Hub
    raise RegistryUnavailable.new("Digio returned HTTP #{response.code}", reply: json_reply(response)) if response.code.to_i >= 500

    parsed = JSON.parse(response.body.to_s)
    raise RegistryUnavailable, "Digio returned an unexpected body" unless parsed.is_a?(Hash)

    parsed
  rescue JSON::ParserError
    raise RegistryUnavailable, "Digio returned a non-JSON body (HTTP #{response&.code})"
  rescue *NETWORK_ERRORS => e
    raise RegistryUnavailable, "Digio could not be reached: #{e.class}"
  end

  # The body as a Hash when it is a JSON object, else nil
  def json_reply(response)
    parsed = JSON.parse(response.body.to_s)
    parsed if parsed.is_a?(Hash)
  rescue JSON::ParserError
    nil
  end

  # Stores the request and response data in the KYC data object, under one key per call. The key is the time to
  # the second, as KycData#log_registry_event writes it, with " #2" etc. added for calls in the same second (a
  # CKYC search and its OTP request usually are): a bare time key would let one call's entry overwrite the other's.
  def store_kyc_data(kyc_data, response, request: nil)
    kyc_data.request_data ||= {}
    kyc_data.response_data ||= {}
    now = Time.zone.now.to_s
    taken = (kyc_data.request_data.keys + kyc_data.response_data.keys).map(&:to_s)
    key = taken.include?(now) ? "#{now} ##{taken.uniq.count { |k| k.start_with?(now) } + 1}" : now
    kyc_data.request_data[key] = request if request
    kyc_data.response_data[key] = response
  end

  # API methods below

  def api_verify_pan_exists(pan)
    HTTParty.post("#{BASE_URL}/v3/client/kyc/fetch_id_data/PAN", headers: auth_headers_json, body: { id_no: pan, unique_request_id: SecureRandom.hex(10) }.to_json)
  end

  def api_verify_pan_card(file_path)
    HTTParty.post("#{BASE_URL}/v3/client/kyc/analyze/file/idcard", headers: auth_headers_multipart, body: { unique_request_id: SecureRandom.hex(10), front_part: File.new(file_path), should_verify: "true" })
  end

  def api_search_ckyc(request_body, service)
    base_url, auth_token = service
    HTTParty.post("#{base_url}#{CKYC_PATH}/search", headers: { "authorization" => "Basic #{auth_token}", 'Content-Type' => 'application/json' }, body: request_body.to_json, **TIMEOUTS)
  end

  def api_send_otp(request_body, service)
    base_url, auth_token = service
    HTTParty.post("#{base_url}#{CKYC_PATH}/get_otp", headers: { "authorization" => "Basic #{auth_token}", 'Content-Type' => 'application/json' }, body: request_body.to_json, **TIMEOUTS)
  end

  def api_download_ckyc_response(request_body, service)
    base_url, auth_token = service
    HTTParty.post("#{base_url}#{CKYC_PATH}/download", headers: { "authorization" => "Basic #{auth_token}", 'Content-Type' => 'application/json' }, body: request_body.to_json, **TIMEOUTS)
  end

  # deserialize_codes: state/country (and other KRA codes) come back as names, e.g. "Maharashtra" not "006" (H2)
  # Logs the URL and HTTP status of every KRA call - never the PAN or date of birth
  def api_get_kra_pan_response(request_body)
    base_url, auth_token = digio_credentials
    url = "#{base_url}#{KRA_FETCH_PATH}"
    Rails.logger.info("KRA fetch: POST #{url}")
    response = HTTParty.post(url, query: { deserialize_codes: true }, body: request_body.to_json, **TIMEOUTS,
                                  headers: { "authorization" => "Basic #{auth_token}", "Content-Type" => "application/json" })
    Rails.logger.info("KRA fetch: HTTP #{response.code}")
    response
  end
end
