# Tests a fund's CKYC connection by running one PAN search through its hosted service (design ①).
# Any registry answer - found or not found - proves the path app → service → CERSAI works, so both
# pass (assumption A15). Records the outcome on the connection and returns [ok, message].
#
# openspec/changes/ckyc-2-0-digio/specs/kyc/ckyc-connection/spec.md - Connection test
module Ckyc
  class ConnectionTest
    # PAN searched by the test; CERSAI's testbed sheet may name a better one (CKYC_TEST_PAN)
    DEFAULT_TEST_PAN = "ABCDE1234F".freeze
    MESSAGES = {
      mtls: "Waiting for CERSAI to approve the mTLS certificate",
      down: "CapHive's CKYC service for this fund is not responding",
      refused: "The API login for this fund's CKYC service was refused"
    }.freeze

    # How a search says the PAN isn't in CKYC (the test PAN usually isn't)
    NOT_FOUND = /not\s*found|no\s+(record|data|result|match)/i

    def self.call(connection) = new(connection).call

    def initialize(connection)
      @connection = connection
    end

    def call
      ok, message = run
      @connection.record_test!(ok:, message:)
      [ok, message]
    end

    # The registry said it has no record for the PAN (also used by Lookup)
    def self.not_found_answer?(body)
      [body["error_message"], body["message"]].any? { |text| text.to_s.match?(NOT_FOUND) }
    end

    private

    def run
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
