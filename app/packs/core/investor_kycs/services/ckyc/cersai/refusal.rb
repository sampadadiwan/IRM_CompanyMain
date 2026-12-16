module Ckyc
  module Cersai
    # Tells CERSAI's refusals of the fund's own set-up apart from its answers about an investor. A set-up
    # refusal is for CapHive ops to fix: the fund user is never told their PAN or mobile is wrong.
    module Refusal
      KINDS = {
        ip: /configure your IP address|does not match with the institution.s registered IP/i,
        signature: /digital signature cannot be verified|public key not available/i,
        fi_code: /institution does not exists?|valid FI code/i,
        clock: /time difference should be less than 5 minutes/i
      }.freeze

      # :ip, :signature, :fi_code, :clock, or nil when the text isn't about the fund's set-up
      def self.kind(text)
        KINDS.find { |_, pattern| text.to_s.match?(pattern) }&.first
      end
    end
  end
end
