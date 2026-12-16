module Ckyc
  module Cersai
    # Writes each CERSAI request and answer to the Rails log while the direct integration beds in: what we asked,
    # the XML that went out, the XML that came back and the answer decrypted. These lines hold investor data (PAN,
    # mobile, the downloaded record). CKYC_LOG_EXCHANGES=false switches them off.
    #
    # One line per part, so `grep "ckyc_direct.*request_number=00000042"` gives the whole call.
    class ExchangeLog
      # Photos, documents and encrypted payloads: their length says enough
      LONG_BASE64 = %r{[A-Za-z0-9+/=]{512,}}
      # Base64 is often wrapped over lines (a CR comes out of an XML document as &#13;): joined first, or no run is long
      LINE_WRAP = %r{(?<=[A-Za-z0-9+/=]{40})(?:\s|&\#13;)+(?=[A-Za-z0-9+/=])}

      def initialize(connection_id:, step:, number:)
        @prefix = "connection_id=#{connection_id} step=#{step} request_number=#{number}"
      end

      def write(part, text)
        return if ENV["CKYC_LOG_EXCHANGES"] == "false"

        line = text.to_s.dup.force_encoding(Encoding::UTF_8).scrub.gsub(LINE_WRAP, "").squish
        line = line.gsub(LONG_BASE64) { |blob| "[#{blob.length} chars]" }
        Rails.logger.info("ckyc_direct.#{part} #{@prefix} #{line}")
      end
    end
  end
end
