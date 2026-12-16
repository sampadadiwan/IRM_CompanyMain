module Ckyc
  module Cersai
    # Can we reach CERSAI through the proxy on the CKYC host? Opens the same TLS connection a lookup opens and
    # closes it again: no CKYC request is sent, so it needs no fund's key and uses no request number.
    module ProxyCheck
      module_function

      def configured?
        ENV["CKYC_EGRESS_PROXY"].present?
      end

      # nil when CERSAI can be reached, else what went wrong
      def failure
        Transport.http_for(Registry.for("live").url(:search)).start { nil }
        nil
      rescue StandardError => e
        "#{e.class}: #{e.message}"
      end
    end
  end
end
