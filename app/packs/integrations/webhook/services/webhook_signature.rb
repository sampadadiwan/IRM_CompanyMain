# The X-CapHive-Signature header (openspec/changes/integration-webhook-out D4, D9):
#   t=<unix time>,v1=<hex HMAC-SHA256(secret, "<t>.<raw body>")>
# During the 24 hours after a rotation a second v1= signed with the previous secret follows, so a
# receiver still holding the old secret keeps accepting messages. Worked examples H2, E5, E6.
module WebhookSignature
  TOLERANCE = 300 # seconds; what CapHive's receiver guide tells receivers to accept
  PREFIX = "whsec_".freeze

  module_function

  # A new signing secret: whsec_ + 32 random bytes, base64url (D3)
  def generate_secret
    "#{PREFIX}#{SecureRandom.urlsafe_base64(32, false)}"
  end

  def header(secrets, body, at: Time.current)
    t = at.to_i
    (["t=#{t}"] + Array(secrets).compact_blank.map { |secret| "v1=#{digest(secret, t, body)}" }).join(",")
  end

  def digest(secret, timestamp, body)
    OpenSSL::HMAC.hexdigest("SHA256", secret.to_s, "#{timestamp}.#{body}")
  end

  # What a receiver does (the simulated receiver, and the guide's example): true when any v1= matches
  # one of the secrets and t is within the tolerance
  def valid?(header, body, secrets, now: Time.current, tolerance: TOLERANCE)
    parts = header.to_s.split(",").map { |part| part.split("=", 2) }
    timestamp = parts.find { |key, _| key == "t" }&.last
    return false unless timestamp.to_s.match?(/\A\d+\z/) && (now.to_i - timestamp.to_i).abs <= tolerance

    signatures = parts.filter_map { |key, value| value if key == "v1" }
    Array(secrets).compact_blank.any? do |secret|
      expected = digest(secret, timestamp, body)
      signatures.any? { |sig| ActiveSupport::SecurityUtils.secure_compare(expected, sig.to_s) }
    end
  end
end
