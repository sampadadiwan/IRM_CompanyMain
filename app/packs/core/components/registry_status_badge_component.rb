# A CKYC or KRA status as a coloured badge, for the statuses we know (kyc-registry-status-filters). A status we do
# not know yet is shown as the plain text it came as: never hidden, never given a colour that claims something.
#   green  — the registry has the person (CKYC Success, KRA Validated ...)
#   blue   — KRA holds a record that is not validated yet (Registered ...)
#   amber  — in progress or needs a follow-up (OTP Sent, Multiple Found, Under Process, On Hold)
#   red    — failed, or the registry refused it (Failed, Rejected, Unavailable, Not Configured ...)
#   grey   — CKYC has no record (Not Found)
class RegistryStatusBadgeComponent < ViewComponent::Base
  # json_fields key => [registry, ...] — the two custom fields that carry a status
  STATUS_KEYS = { "ckyc_status" => :ckyc, "kra_status" => :kra }.freeze

  COLORS = {
    ckyc: { "Success" => "success", "Not Found" => "secondary", "OTP Sent" => "warning", "Multiple Found" => "warning",
            "Failed" => "danger", "Send OTP Failed" => "danger", "OTP Failed" => "danger", "Face Check Failed" => "danger",
            "Unavailable" => "danger" },
    kra: { "Validated" => "success", "Registered" => "info", "Under Process" => "warning", "On Hold" => "warning",
           "Rejected" => "danger", "Failed" => "danger", "Not Configured" => "danger", "Unavailable" => "danger" }
  }.freeze

  # @param registry [Symbol] :ckyc or :kra
  # @param status [String] the status as stored, e.g. "Validated (held by NDML)"
  def initialize(registry:, status:)
    super()
    @status = status.to_s
    # "Validated (held by NDML)" is the status "Validated" held by someone: colour by the words before the bracket
    @color = COLORS.fetch(registry, {})[@status.sub(/\s*\(.*\)\s*\z/, "").strip]
  end

  def call
    return @status if @color.nil?

    tag.span(@status, class: "badge bg-#{@color}")
  end
end
