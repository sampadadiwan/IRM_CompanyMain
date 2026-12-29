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
  # (openspec/changes/archive/2026-12-24-ckyc-direct-cersai-1-3). CKYC_PATH and the api_* CKYC methods below are the old route through a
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

  # The fund has no usable KRA connection (none, not tested, no server, UAT in production, or outside India)
  class KraNotSetUp < StandardError; end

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

  # KRA record for the row's PAN and date of birth (of incorporation for a company), from CVL with the fund's own
  # login. There is no other route: without a usable connection nothing is called (X1, E1, E2, E3).
  #
  # The answer is Kra::Cvl::Translator's hash, built from CVL's GetPanStatus (holder + state) and the holder's
  # SolicitPANDetailsFetchALLKRA (KYC_DATA). Example, with made-up values:
  #   { "personal_information" => { "pan_number" => "ABCDE1234F", "name" => "ASHA RAO", "dob" => "04-10-1990" },
  #     "contact_information"  => { "email_address" => "...", "mobile_number" => "...",
  #                                 "permanent_address" => { "city" => "MUMBAI", ... }, "correspondence_address" => { ... } },
  #     "kyc_information"      => { "status" => "Validated (held by NDML)", "status_code" => "007", "cvl_status_code" => "107" },
  #     "other_details"        => { "APP_NO" => "1234567890", "APP_REGNO" => "1234567890", "APP_KRA_INFO" => "NDML", ... } }
  # kyc_information.status is the state ("Under Process", "Registered", "On Hold", "Rejected", "Not Available",
  # "Deactivated", "Validated"), with " (held by <KRA>)" when CVL does not hold the record. other_details is every
  # KYC_DATA field that is not mapped above; APP_NO is the KRA application number. No record gives {} and a failure
  # gives { "error_details" => { "error_description" => ... } }. KycData#registry_status and #registry_number read
  # kyc_information.status and other_details.APP_NO (kyc-registry-status-filters H1, H2, E10).
  def get_kra_pan_response(kra_data)
    connection = kra_data.entity&.kra_connection
    raise KraNotSetUp, "No usable KRA connection for entity #{kra_data.entity_id}" unless connection&.usable?

    cvl_kra_lookup(kra_data, connection)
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
end
