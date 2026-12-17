module Ckyc
  module Cersai
    # Can we reach CERSAI through the proxy on a fund's server? Opens the same TLS connection a lookup opens and
    # closes it again: no CKYC request is sent, so it needs no fund's key and uses no request number.
    module ProxyCheck
      module_function

      # nil when CERSAI can be reached through the server, else what went wrong
      def failure(server_ip)
        Transport.http_for(Registry.for("live").url(:search), server_ip).start { nil }
        nil
      rescue StandardError => e
        "#{e.class}: #{e.message}"
      end
    end
  end
end
