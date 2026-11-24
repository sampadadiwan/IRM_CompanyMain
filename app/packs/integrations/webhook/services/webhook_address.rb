# The rules a webhook address must pass, when saved and again before every delivery
# (openspec/changes/integration-webhook-out D7, D8). CapHive posts only to public internet addresses,
# so a firm's endpoint can never be used to reach CapHive's own network (SSRF).
# Worked examples X1–X3 (on save), E1 (resolves private at delivery).
module WebhookAddress
  MAX_LENGTH = 500

  class Invalid < StandardError; end

  # Ranges CapHive never posts to: private, loopback, link-local (169.254.169.254 included), CGNAT,
  # multicast, unspecified, reserved, benchmarking, NAT64 and the IPv6 equivalents.
  REFUSED_RANGES = %w[
    0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.0.0.0/24
    192.168.0.0/16 198.18.0.0/15 224.0.0.0/4 240.0.0.0/4 255.255.255.255/32
    ::/128 ::1/128 fc00::/7 fe80::/10 ff00::/8 64:ff9b::/96
  ].map { |cidr| IPAddr.new(cidr) }.freeze

  NOT_HTTPS = "The address must start with https://".freeze
  USERINFO = "Take the user name and password out of the address".freeze
  TOO_LONG = "The address can be at most #{MAX_LENGTH} characters".freeze
  UNREADABLE = "That isn't a web address CapHive can post to".freeze
  PRIVATE = "That address is on a private network; CapHive only posts to public internet addresses".freeze
  RESOLVES_PRIVATE = "The address resolves to a private network".freeze
  UNRESOLVED = "CapHive couldn't find that address (DNS)".freeze

  # Cucumber sets this to a lambda host → [ip strings] (features/support/integrations/webhook_stubs.rb);
  # nil everywhere else, where the system resolver is used.
  mattr_accessor :test_resolver

  module_function

  # On save (X1–X3): the address's shape, then (unless simulated) where it resolves to.
  # Returns the parsed URI or raises Invalid with the plain message.
  def check!(url, resolve: true)
    uri = parse!(url)
    resolve!(uri.host, private_message: PRIVATE) if resolve
    uri
  end

  def parse!(url)
    text = url.to_s.strip
    raise Invalid, TOO_LONG if text.length > MAX_LENGTH

    uri = URI.parse(text)
    raise Invalid, NOT_HTTPS unless uri.is_a?(URI::HTTPS)
    raise Invalid, USERINFO if uri.userinfo.present?
    raise Invalid, UNREADABLE if uri.host.blank?
    raise Invalid, PRIVATE if ip_literal?(uri.host) && refused?(uri.host)

    uri
  rescue URI::InvalidURIError
    raise Invalid, UNREADABLE
  end

  # D7 — every address the host resolves to must be public; returns the first one to connect to
  # (pinned, so the name can't be re-resolved to a private address between the check and the post)
  # private_message: on save the plain "is on a private network" (X2); at delivery, E1's wording
  def resolve!(host, private_message: RESOLVES_PRIVATE)
    host = host.to_s.delete_prefix("[").delete_suffix("]")
    addresses = ip_literal?(host) ? [host] : lookup(host)
    raise Invalid, UNRESOLVED if addresses.empty?
    raise Invalid, (ip_literal?(host) ? PRIVATE : private_message) if addresses.any? { |ip| refused?(ip) }

    addresses.first
  end

  def refused?(ip)
    addr = IPAddr.new(ip.to_s.delete_prefix("[").delete_suffix("]"))
    addr = addr.native if addr.ipv6? && (addr.ipv4_mapped? || addr.ipv4_compat?) # ::ffff:10.0.0.1 is 10.0.0.1
    REFUSED_RANGES.any? { |range| range.family == addr.family && range.include?(addr) }
  rescue IPAddr::InvalidAddressError
    true
  end

  def ip_literal?(host)
    IPAddr.new(host.to_s.delete_prefix("[").delete_suffix("]"))
    true
  rescue IPAddr::InvalidAddressError
    false
  end

  def lookup(host)
    return Array(test_resolver.call(host)).map(&:to_s) if Rails.env.test? && test_resolver

    Addrinfo.getaddrinfo(host, 443, nil, :STREAM).map(&:ip_address).uniq
  rescue SocketError
    []
  end
end
