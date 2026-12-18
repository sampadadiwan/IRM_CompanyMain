module Ckyc
  module Cersai
    # Posts a sealed request to CERSAI. CERSAI answers only the IP a fund registered, so in production the call
    # leaves through the CONNECT proxy on the fund's own server (CkycConnection#server_ip); TLS still runs from
    # here to CERSAI, so the proxy sees only the host name (design D5). Never retried: a repeated download could send another OTP.
    module Transport
      NETWORK_ERRORS = (KycVerify::NETWORK_ERRORS + [Net::ProtocolError, Net::HTTPBadResponse, Net::WriteTimeout,
                                                     Errno::ENETUNREACH, Errno::EPIPE, Errno::ETIMEDOUT, IOError]).freeze

      module_function

      # The 2xx body; anything else is KycVerify::RegistryUnavailable (X26, X32-X34)
      def post(url, body, server_ip:)
        response = http_for(url, server_ip).start { |http| http.post(url.path, body, "Content-Type" => "application/xml") }
        yield response.code, response.body if block_given?
        unavailable!(:http_status, "HTTP #{response.code}") unless response.is_a?(Net::HTTPSuccess)

        response.body.to_s
      rescue Net::OpenTimeout, Net::ReadTimeout => e
        unavailable!(:timeout, e.class.name)
      rescue *NETWORK_ERRORS => e
        unavailable!(:unreachable, e.class.name)
      end

      # E38: through the fund's server, and no request at all without one (never another fund's server, never
      # straight out). E39: TLS 1.3 only, certificate verified.
      def http_for(url, server_ip)
        unavailable!(:no_server, "the connection has no server IP") if server_ip.blank?

        http = Net::HTTP.new(url.host, url.port, server_ip, WithServerIp::PROXY_PORT)
        http.use_ssl = true
        http.min_version = OpenSSL::SSL::TLS1_3_VERSION
        http.verify_mode = OpenSSL::SSL::VERIFY_PEER
        http.open_timeout = KycVerify::TIMEOUTS[:open_timeout]
        http.read_timeout = KycVerify::TIMEOUTS[:read_timeout]
        http.write_timeout = KycVerify::TIMEOUTS[:read_timeout]
        http.max_retries = 0
        http
      end

      def unavailable!(reason, detail)
        raise KycVerify::RegistryUnavailable.new("CERSAI not reached: #{reason} (#{detail})", reason:)
      end
    end
  end
end
