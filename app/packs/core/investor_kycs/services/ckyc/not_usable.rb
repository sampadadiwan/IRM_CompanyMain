# Raised when a CKYC action is attempted for an entity without a Live, Connected CKYC connection
# (openspec/changes/archive/2026-12-24-ckyc-2-0-digio, D10). The message is shown to the user as is.
module Ckyc
  class NotUsable < StandardError
    MESSAGE = "CKYC is not available for this fund right now. Please contact support.".freeze

    def initialize(message = MESSAGE)
      super
    end
  end
end
