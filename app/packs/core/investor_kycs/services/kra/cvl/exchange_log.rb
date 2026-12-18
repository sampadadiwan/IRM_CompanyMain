module Kra
  module Cvl
    # Writes each CVL request and answer, decrypted, to the Rails log while the direct integration beds in. These
    # lines hold investor data (PAN, date of birth, the record); the fund's password, keys and token are masked.
    # KRA_LOG_EXCHANGES=false switches them off.
    class ExchangeLog
      SECRET_KEYS = /password|token|api_?key|aes/i
      MASK = "[FILTERED]".freeze

      def initialize(connection, step:, token: nil)
        @prefix = "connection_id=#{connection.id} step=#{step}"
        @secrets = [connection.password, connection.api_key, connection.aes_key, token].compact_blank
      end

      def write(part, payload)
        return if ENV["KRA_LOG_EXCHANGES"] == "false"

        text = payload.is_a?(Hash) ? masked(payload).to_json : payload.to_s.dup.force_encoding(Encoding::UTF_8).scrub.squish
        @secrets.each { |secret| text = text.gsub(secret, MASK) }
        Rails.logger.info("kra_direct.#{part} #{@prefix} #{text.truncate(20_000)}")
      end

      private

      def masked(payload)
        payload.to_h { |key, value| [key, key.to_s.match?(SECRET_KEYS) && value.present? ? MASK : value] }
      end
    end
  end
end
