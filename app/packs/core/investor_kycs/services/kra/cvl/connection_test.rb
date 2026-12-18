module Kra
  module Cvl
    # Tests a fund's KRA connection with one login. No PAN is involved. Records the outcome on the connection and
    # returns [ok, message].
    class ConnectionTest
      MESSAGES = {
        "WEBERR-001" => "CVL refused the login. Check the username, POS code and password.",
        "WEBERR-023" => "CVL couldn't read the request. Check the encryption key.",
        "WEBERR-026" => "CVL refused the API key.",
        "WEBERR-029" => "CVL doesn't accept CapHive's IP for this user. Add it to the user's whitelisted IPs on CVL's site."
      }.freeze
      DOWN = "CVL is not responding. Please try again later.".freeze
      UNREADABLE = "CVL's answer could not be read. Check the encryption key.".freeze

      def self.call(connection) = new(connection).call

      def initialize(connection)
        @connection = connection
      end

      def call
        ok, message = run
        @connection.record_test!(ok:, message:)
        [ok, message]
      end

      private

      def run
        Session.new(@connection).renew!
        [true, nil]
      rescue KycVerify::KraSetupRefused => e
        [false, MESSAGES[e.code] || ["CVL refused the login", e.code, e.registry_text].compact_blank.join(": ").truncate(255)]
      rescue KycVerify::RegistryUnavailable => e
        [false, e.reason == :undecryptable ? UNREADABLE : DOWN]
      end
    end
  end
end
