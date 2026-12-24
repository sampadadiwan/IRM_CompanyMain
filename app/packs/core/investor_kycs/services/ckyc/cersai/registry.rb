module Ckyc
  module Cersai
    # Where CKYC 1.0 calls go and whose signature we trust, per connection environment. Fixed in code on
    # purpose: nothing on a connection or in a request can change either (design D6).
    #
    # openspec/changes/archive/2026-12-24-ckyc-direct-cersai-1-3
    class Registry
      HOSTS = { "uat" => "testbed.ckycindia.in", "live" => "www.ckycindia.in" }.freeze
      BASE_PATH = "/Search/ckycverificationservice".freeze
      PATHS = {
        search: "#{BASE_PATH}/verify",
        request_otp: "#{BASE_PATH}/download",
        download_business: "#{BASE_PATH}/download",
        validate_otp: "#{BASE_PATH}/ValidateOTP",
        resend_otp: "#{BASE_PATH}/ValidateOTP"
      }.freeze
      CERTIFICATE_DIR = Rails.root.join("config/ckyc")

      class << self
        # Set by the test suite to the fake CERSAI's certificate; nil everywhere else
        attr_accessor :certificate_override

        def for(environment)
          new(environment.to_s)
        end

        def certificate_file(environment)
          CERTIFICATE_DIR.join("cersai_#{environment}.cer")
        end

        def load_certificate(path)
          OpenSSL::X509::Certificate.new(File.binread(path))
        end

        # Today in India, for the once-a-day setup alert
        def today
          Time.current.in_time_zone("Asia/Kolkata").to_date
        end
      end

      def initialize(environment)
        @environment = environment
        @host = HOSTS.fetch(environment)
      end

      def url(operation)
        URI::HTTPS.build(host: @host, path: PATHS.fetch(operation))
      end

      def certificate
        self.class.certificate_override || (@certificate ||= self.class.load_certificate(self.class.certificate_file(@environment)))
      end
    end
  end
end
