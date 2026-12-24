# Tests a fund's CKYC connection by running one PAN search. CKYC 1.0 sends it straight to CERSAI, signed with the
# fund's key; CKYC 2.0 (Ckyc.v2?) sends it through the fund's hosted service. A record or "No records found" proves
# that the signature, FI code and IP are accepted, so both pass. Records the outcome on the connection and returns
# [ok, message].
#
# openspec/changes/archive/2026-12-24-ckyc-direct-cersai-1-3/specs/kyc/ckyc-connection/spec.md - Connection test
module Ckyc
  class ConnectionTest
    # PAN searched by the test; CERSAI's testbed sheet may name a better one (CKYC_TEST_PAN)
    DEFAULT_TEST_PAN = "ABCDE1234F".freeze
    MESSAGES = {
      mtls: "Waiting for CERSAI to approve the mTLS certificate",
      down: "CapHive's CKYC service for this fund is not responding",
      refused: "The API login for this fund's CKYC service was refused"
    }.freeze

    # CKYC 1.0: what a failed test tells the admin, by the kind of refusal (X8-X13)
    SETUP_MESSAGES = {
      ip: "CERSAI doesn't accept CapHive's IP for this fund yet. The fund's CKYC admins must register it on the CKYC portal and approve it.",
      signature: "CERSAI couldn't verify the fund's signature. Check that the certificate approved on the CKYC portal is the one on this connection.",
      fi_code: "CERSAI doesn't recognise the fund's FI code",
      clock: "CERSAI refused the request time. CapHive's server clock needs checking."
    }.freeze
    CERSAI_DOWN = "CERSAI is not responding. Please try again later.".freeze
    UNVERIFIED = "The answer could not be verified as coming from CERSAI".freeze
    UNVERIFIED_REASONS = %i[unverified unsigned undecryptable].freeze
    NO_KEY = "A CKYC connection needs the fund's signing key and certificate".freeze

    # How a search says the PAN isn't in CKYC (the test PAN usually isn't)
    NOT_FOUND = /not\s*found|no\s+(record|data|result|match)/i

    def self.call(connection) = new(connection).call

    def initialize(connection)
      @connection = connection
    end

    def call
      ok, message = Ckyc.v2? ? run_hosted : run_direct
      @connection.record_test!(ok:, message:)
      [ok, message]
    end

    # The registry said it has no record for the PAN (also used by Lookup)
    def self.not_found_answer?(body)
      [body["error_message"], body["message"]].any? { |text| text.to_s.match?(NOT_FOUND) }
    end

    private

    def run_direct
      return [false, NO_KEY] if @connection.signing_private_key.blank?

      Ckyc::Cersai::Gateway.new(@connection).search(pan: test_pan)
      [true, nil]
    rescue KycVerify::CkycSetupRefused => e
      [false, setup_message(e)]
    rescue KycVerify::RegistryUnavailable => e
      [false, unavailable_message(e)]
    end

    def setup_message(error)
      message = SETUP_MESSAGES.fetch(error.kind)
      message = "#{message} [#{error.registry_text}]" unless error.kind == :clock
      message.truncate(255)
    end

    # X28: an answer that isn't provably CERSAI's. Any other text CERSAI answers with is shown as it is.
    def unavailable_message(error)
      return UNVERIFIED if UNVERIFIED_REASONS.include?(error.reason)
      return "CERSAI answered: #{error.reply['message']}".truncate(255) if error.reason == :error_answer

      CERSAI_DOWN
    end

    def run_hosted
      body = @connection.client(allow_unusable: true)
                        .search(customer_ref: "CH-#{@connection.entity_id}-TEST", customer_type: "individual", pan: test_pan)
      return [true, nil] if registry_answer?(body)

      reason = body["error_message"].presence || body["message"].presence || "Unexpected answer from the CKYC service"
      [false, mtls_text?(reason) ? MESSAGES[:mtls] : reason.to_s.truncate(250)]
    rescue Ckyc::Client::Unavailable => e
      [false, MESSAGES.fetch(e.reason, MESSAGES[:down])]
    rescue Ckyc::Client::Refused
      [false, MESSAGES[:refused]]
    end

    def test_pan = ENV.fetch("CKYC_TEST_PAN", DEFAULT_TEST_PAN)

    # A search answer, found or not: the registry said it has no record for the PAN, or the search succeeded
    # with a list of results (possibly empty). success: false is a refusal even when Digio adds
    # "search_results": null - that is how it reports CERSAI refusing its login (X41)
    def registry_answer?(body)
      return true if self.class.not_found_answer?(body)
      return false if body["success"] == false

      body["search_results"].is_a?(Array) || body["success"] == true
    end

    def mtls_text?(text)
      text.to_s.match?(/mtls|ssl|tls|certificate|handshake/i)
    end
  end
end
