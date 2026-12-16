module Kra
  module Cvl
    # One sealed POST to CVL. CVL answers only whitelisted IPs, so in production the call leaves through the CONNECT
    # proxy on the CKYC host (CKYC_EGRESS_PROXY); TLS still runs from here to CVL. Never retried.
    module Transport
      # The only two addresses a call can go to
      HOSTS = { "live" => "https://api.kracvl.com/int/api/", "uat" => "https://krapancheck.cvlindia.com/V3/api/" }.freeze
      # The value in CVL's own sample requests
      USER_AGENT = "CustomUsrAgnt".freeze
      NETWORK_ERRORS = (KycVerify::NETWORK_ERRORS + [Net::ProtocolError, Net::HTTPBadResponse, Net::WriteTimeout,
                                                     Errno::ENETUNREACH, Errno::EPIPE, Errno::ETIMEDOUT, IOError]).freeze

      module_function

      # CVL's decrypted answer, error codes included. Raises KycVerify::RegistryUnavailable only when there is no
      # readable answer (X4, X8). Without a token the call is the login, which carries the API key instead.
      def post(connection, path, payload, token: nil)
        log = ExchangeLog.new(connection, step: path, token:)
        log.write("request", payload)
        response = send_sealed(connection, path, payload, token)
        answer = read(response.body, connection.aes_key, log)
        log.write("response", answer)
        unavailable!(:http_status, "HTTP #{response.code}") unless response.is_a?(Net::HTTPSuccess) || answer["error_code"].to_s.match?(/WEBERR/i)

        answer
      end

      def send_sealed(connection, path, payload, token)
        url = URI.join(HOSTS.fetch(connection.environment), path)
        headers = { "Content-Type" => "application/json", "User-Agent" => USER_AGENT }
        headers.merge!(token ? { "Token" => token } : { "api_key" => connection.api_key })
        body = body_for(Cipher.seal(payload, connection.aes_key))
        http_for(url).start { |http| http.post(url.path, body, headers) }
      rescue Net::OpenTimeout, Net::ReadTimeout => e
        unavailable!(:timeout, e.class.name)
      rescue *NETWORK_ERRORS => e
        unavailable!(:unreachable, e.class.name)
      end

      # How the sealed string sits in the request body
      def body_for(sealed)
        sealed.to_json
      end

      # An answer is the sealed string, bare or as a JSON string. A refusal CVL couldn't encrypt is plain JSON.
      def read(body, key, log)
        parsed = parse(body)
        return parsed if parsed.is_a?(Hash)

        Cipher.unseal(parsed.is_a?(String) ? parsed : body, key)
      rescue KycVerify::RegistryUnavailable
        log.write("unreadable", body.to_s.truncate(2_000))
        raise
      end

      def parse(body)
        JSON.parse(body.to_s)
      rescue JSON::ParserError
        nil
      end

      # TLS 1.2 or higher: CVL's UAT host takes only 1.3, its live host takes both
      def http_for(url)
        proxy = ENV["CKYC_EGRESS_PROXY"].presence&.then { |value| URI.parse(value) }
        # An explicit nil proxy address: never fall back to the machine's http_proxy variables
        http = Net::HTTP.new(url.host, url.port, proxy&.host, proxy&.port)
        http.use_ssl = true
        http.min_version = OpenSSL::SSL::TLS1_2_VERSION
        http.verify_mode = OpenSSL::SSL::VERIFY_PEER
        http.open_timeout = KycVerify::TIMEOUTS[:open_timeout]
        http.read_timeout = KycVerify::TIMEOUTS[:read_timeout]
        http.write_timeout = KycVerify::TIMEOUTS[:read_timeout]
        http.max_retries = 0
        http
      end

      def unavailable!(reason, detail)
        raise KycVerify::RegistryUnavailable.new("CVL not reached: #{reason} (#{detail})", reason:)
      end
    end
  end
end
