module Kra
  module Cvl
    # A fund's token at CVL. It lasts a day and lives on the connection row, so both app servers share one login.
    class Session
      MARGIN = 5.minutes

      def initialize(connection)
        @connection = connection
      end

      # H5
      def token
        saved = @connection.token
        return saved if saved.present? && @connection.token_expires_at&.after?(MARGIN.from_now)

        renew!
      end

      # Logs in. Raises KycVerify::KraSetupRefused when CVL refuses, KycVerify::RegistryUnavailable when it doesn't answer.
      def renew!
        answer = Transport.post(@connection, "GetToken", { "username" => @connection.username, "poscode" => @connection.pos_code, "password" => @connection.password })
        token = answer["token"].to_s.strip
        raise refusal(answer) unless answer["success"].to_s.strip == "1" && token.present?

        save(token, expiry(answer["validity"]))
        token
      end

      private

      def refusal(answer)
        KycVerify::KraSetupRefused.new(answer["error_code"].to_s[/WEBERR-\d+/i]&.upcase, answer["error_message"].to_s.strip)
      end

      # CVL writes the expiry as yyyyMMddHHmmss, India time
      def expiry(validity)
        ActiveSupport::TimeZone["Asia/Kolkata"].strptime(validity.to_s.strip, "%Y%m%d%H%M%S")
      rescue ArgumentError
        nil
      end

      # Not saved over a connection that was edited while we were logging in: that token belongs to the old login
      def save(token, expires_at)
        saved = KraConnection.where(id: @connection.id, updated_at: @connection.updated_at).update_all(token:, token_expires_at: expires_at)
        return unless saved == 1

        @connection.token = token
        @connection.token_expires_at = expires_at
        @connection.send(:clear_attribute_changes, %i[token token_expires_at])
      end
    end
  end
end
