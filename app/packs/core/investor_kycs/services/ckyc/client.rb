# The one door to a fund's CapHive-hosted Digio CKYC 2.0 service (design ③). One method per v4
# endpoint; returns the parsed JSON body or raises a typed error. Never reads entity settings or
# KYCs - CkycConnection#client builds it with the service address and API login.
#
# Errors:
# - Unavailable: timeout, refused connection, 5xx, non-JSON body (the registry is "down")
# - Refused:     401/403 - the API login for this fund's service is wrong or revoked
# A 4xx with a JSON body is a normal "no" from the registry (not found, wrong OTP, validation) and
# is returned for the caller to explain.
#
# openspec/changes/archive/2026-12-24-ckyc-2-0-digio/design.md#-registry-client · lld.md#external-integrations
module Ckyc
  class Client
    class Error < StandardError; end

    class Unavailable < Error
      attr_reader :reason

      def initialize(message = nil, reason: :down)
        @reason = reason
        super(message)
      end
    end

    class Refused < Error; end

    PREFIX = "/digio-ckyc/v4/client/kyc".freeze
    PATHS = {
      search: "#{PREFIX}/ckyc/search",
      initiate: "#{PREFIX}/ckyc/download/initiate",
      download: "#{PREFIX}/ckyc/download",
      register: "#{PREFIX}/ckyc/register",
      customer: "#{PREFIX}/ckyc/customer/%<customer_ref>s",
      probable_matches: "#{PREFIX}/ckyc/ckyc_upload/probable_match/%<customer_ref>s",
      decide: "#{PREFIX}/ckyc/ckyc_upload/probable_match/submit_decision"
    }.freeze

    TIMEOUTS = { open_timeout: 10, read_timeout: 30 }.freeze

    # The HTTP status of the last call: a 4xx with a JSON body comes back as a normal answer, so callers
    # that need to know whether it was accepted check this (see #refused_answer?)
    attr_reader :last_status

    # Whether an answer means "not accepted": an HTTP 4xx, or a body that says it failed
    def refused_answer?(answer)
      last_status.to_i >= 400 || answer["success"] == false || answer["error_message"].present? ||
        answer["status"].to_s.upcase == "FAILED"
    end
    REGISTER_TIMEOUTS = { open_timeout: 10, read_timeout: 60 }.freeze

    NETWORK_ERRORS = [
      Timeout::Error, Errno::ECONNREFUSED, Errno::ECONNRESET, Errno::EHOSTUNREACH, Errno::ENETUNREACH,
      Errno::ETIMEDOUT, Errno::EPIPE, Errno::ECONNABORTED,
      SocketError, EOFError, Net::OpenTimeout, Net::ReadTimeout, OpenSSL::SSL::SSLError, IOError
    ].freeze

    # Keys whose values never reach a stored call log (PII, OTPs, images, documents)
    SECRET_KEYS = %w[otp b64_photo base64_file photo data image_data file].freeze
    MASKED_KEYS = %w[pan id_no id_value matched_ovd_number dob mobile_no mobile_number email].freeze
    # A PAN under any other key (e.g. an image's reference_id) is masked too
    PAN_SHAPE = /\A[A-Z]{5}[0-9]{4}[A-Z]\z/

    CUSTOMER_TYPES = { "individual" => "INDIVIDUAL", "legal_entity" => "LEGAL_ENTITY" }.freeze
    OTP_CHANNELS = %w[MOBILE EMAIL].freeze
    DECISIONS = %w[CM NM].freeze

    attr_reader :base_url, :calls

    def initialize(base_url:, client_id:, client_secret:, branch_code: nil)
      @base_url = base_url.to_s.chomp("/")
      @auth = Base64.strict_encode64("#{client_id}:#{client_secret}")
      @branch_code = branch_code
      # Redacted request/response pairs of this client's calls, for KycData / CkycSubmission logs
      @calls = []
    end

    # Search the registry by PAN (the only search CapHive offers in this release)
    def search(customer_ref:, customer_type:, pan:)
      post_json(:search, {
                  customer_id: customer_ref,
                  customer_type: CUSTOMER_TYPES.fetch(customer_type.to_s, "INDIVIDUAL"),
                  id_values: [{ id_type: "PAN", id_no: pan }]
                })
    end

    # Opens the download journey. consent_type nil lets the service pick (OTP when the record has a
    # mobile/email). For a legal entity the OTP is dispatched here.
    def initiate(customer_ref:, ckyc_id:, customer_type:, consent_type: nil, auth_values: nil)
      body = { customer_id: customer_ref, ckyc_id:, customer_type: CUSTOMER_TYPES.fetch(customer_type.to_s, "INDIVIDUAL") }
      body[:consent_type] = consent_type if consent_type
      body[:auth_values] = auth_values if auth_values
      post_json(:initiate, body)
    end

    # Completes the journey with one consent proof and returns the record. With none of otp,
    # b64_photo or base64_file and consent on file, the record is returned straight away.
    def download(customer_ref:, request_id:, otp: nil, otp_channel: nil, b64_photo: nil, base64_file: nil)
      body = { customer_id: customer_ref, request_id:, validate: "Y" }
      if otp
        body[:otp] = otp
        body[:otp_channel] = OTP_CHANNELS.include?(otp_channel.to_s) ? otp_channel.to_s : "MOBILE"
      end
      body[:b64_photo] = b64_photo if b64_photo
      body[:base64_file] = base64_file if base64_file
      post_json(:download, body)
    end

    # Registration and modification (is_update_operation in the payload). files: { "file01.jpg" => io }
    def register(customer_ref:, payload:, files:)
      form = { customer_id: customer_ref, register_ckyc_request: payload.to_json }
      form[:branch_code] = @branch_code if @branch_code.present?
      files.each { |name, io| form[name] = io }
      request(:register, payload, timeouts: REGISTER_TIMEOUTS) do
        HTTParty.post(url(:register), headers: headers.except("Content-Type"), multipart: true, body: form, **REGISTER_TIMEOUTS)
      end
    end

    def customer_status(customer_ref)
      post_json(:customer, {}, customer_ref:)
    end

    def probable_matches(customer_ref)
      post_json(:probable_matches, {}, customer_ref:)
    end

    def decide(customer_ref:, response:, ckyc_number: nil, remarks: nil)
      raise ArgumentError, "decision must be CM or NM" unless DECISIONS.include?(response)

      body = { customer_id: customer_ref, response: }
      body[:ckyc_number] = ckyc_number if ckyc_number
      body[:fi_remarks] = remarks if remarks
      post_json(:decide, body)
    end

    # Masks PII and drops images/OTPs from a request or response before it is stored or logged
    def self.redact(value)
      case value
      when Hash
        value.each_with_object({}) do |(k, v), h|
          key = k.to_s
          h[k] = if SECRET_KEYS.include?(key) && v.present? then "[FILTERED]"
                 elsif MASKED_KEYS.include?(key) && v.is_a?(String) && v.length > 4 && v.exclude?("*") then "#{'*' * (v.length - 4)}#{v[-4..]}"
                 else redact(v)
                 end
        end
      when Array then value.map { |v| redact(v) }
      when PAN_SHAPE then "******#{value[-4..]}"
      else value
      end
    end

    private

    def post_json(name, body, **path_args)
      request(name, body) do
        HTTParty.post(url(name, **path_args), headers:, body: body.to_json, **TIMEOUTS)
      end
    end

    def request(name, body, timeouts: TIMEOUTS)
      started = Time.current
      @last_status = nil
      response = yield
      @last_status = response.code.to_i
      parsed = parse(response)
      log(name, body, parsed, response.code, started)
      parsed
    rescue Error => e
      log(name, body, { "error" => e.message }, response&.code, started)
      raise
    rescue *NETWORK_ERRORS => e
      log(name, body, { "error" => e.class.name }, nil, started)
      reason = e.is_a?(OpenSSL::SSL::SSLError) ? :mtls : :down
      raise Unavailable.new("CKYC service could not be reached: #{e.class} (#{timeouts[:read_timeout]}s)", reason:)
    end

    def parse(response)
      code = response.code.to_i
      raise Refused, "CKYC service refused the API login (HTTP #{code})" if [401, 403].include?(code)
      raise Unavailable.new("CKYC service reports the mTLS handshake failed (HTTP #{code})", reason: :mtls) if [495, 496].include?(code)
      raise Unavailable, "CKYC service returned HTTP #{code}" if code >= 500

      parsed = JSON.parse(response.body.to_s)
      return parsed if parsed.is_a?(Hash)
      return refused_body(code) if code.between?(400, 499)

      raise Unavailable, "CKYC service returned an unexpected body"
    rescue JSON::ParserError
      # A 4xx is a "no" whatever its body; only other unreadable answers mean the service is down
      return refused_body(code) if code.between?(400, 499)

      raise Unavailable, "CKYC service returned a non-JSON body (HTTP #{code})"
    end

    def refused_body(code)
      { "success" => false, "message" => "The CKYC service refused the request (HTTP #{code})" }
    end

    def log(name, body, parsed, code, started)
      @calls << { "call" => name.to_s, "at" => started.iso8601, "http" => code&.to_i,
                  "request" => self.class.redact(body.as_json), "response" => self.class.redact(parsed.as_json) }
    end

    def url(name, **path_args)
      path = PATHS.fetch(name)
      path = format(path, customer_ref: ERB::Util.url_encode(path_args[:customer_ref])) if path_args.key?(:customer_ref)
      "#{base_url}#{path}"
    end

    def headers
      { "authorization" => "Basic #{@auth}", "Content-Type" => "application/json" }
    end
  end
end
