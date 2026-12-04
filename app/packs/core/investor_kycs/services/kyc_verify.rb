class KycVerify
  include HTTParty

  # Raised when Digio can't be reached or answers with something that isn't a usable reply (timeout,
  # connection error, 5xx, non-JSON). CkycKraService turns it into "the registry isn't responding".
  class RegistryUnavailable < StandardError; end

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

  # Digio's KRA fetch endpoint. get_pan_details, which we used to call, now answers API_DEPRECATED.
  KRA_FETCH_PATH = "/v3/client/kyc/kra/download_pan".freeze

  # API to fetch KRA details using PAN and DOB.
  # H1/E2/E3: Digio wants the date day-first (DD/MM/YYYY) - the date of incorporation for a company goes in
  # the same field. fetch_type "E" asks for data only, no images. service_provider is the KRA agency set for the
  # entity (EntitySetting#kra_service_provider: NDML, CDSL or CAMS).
  def get_kra_pan_response(kra_data)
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

  # The Digio account KRA calls use (CKYC 2.0 calls each fund manager's own connection, Ckyc::Client). Digio's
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
    raise RegistryUnavailable, "Digio returned HTTP #{response.code}" if response.code.to_i >= 500

    parsed = JSON.parse(response.body.to_s)
    raise RegistryUnavailable, "Digio returned an unexpected body" unless parsed.is_a?(Hash)

    parsed
  rescue JSON::ParserError
    raise RegistryUnavailable, "Digio returned a non-JSON body (HTTP #{response&.code})"
  rescue *NETWORK_ERRORS => e
    raise RegistryUnavailable, "Digio could not be reached: #{e.class}"
  end

  # Stores the request and response data in the KYC data object
  def store_kyc_data(kyc_data, response, request: nil)
    now = Time.zone.now
    kyc_data.request_data ||= {}
    kyc_data.response_data ||= {}
    kyc_data.request_data[now] = request if request
    kyc_data.response_data[now] = response
  end

  # API methods below

  def api_verify_pan_exists(pan)
    HTTParty.post("#{BASE_URL}/v3/client/kyc/fetch_id_data/PAN", headers: auth_headers_json, body: { id_no: pan, unique_request_id: SecureRandom.hex(10) }.to_json)
  end

  def api_verify_pan_card(file_path)
    HTTParty.post("#{BASE_URL}/v3/client/kyc/analyze/file/idcard", headers: auth_headers_multipart, body: { unique_request_id: SecureRandom.hex(10), front_part: File.new(file_path), should_verify: "true" })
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
