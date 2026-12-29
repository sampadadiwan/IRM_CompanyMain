# The fund's own server, which its CKYC and direct KRA requests leave through: CERSAI and CVL answer only the IP
# the fund whitelisted, so no two funds share a server. `server_ip` is the server's private address; a fund's CKYC
# and KRA connections hold the same one.
#
# openspec/changes/archive/2026-12-24-ckyc-server-per-client
module WithServerIp
  extend ActiveSupport::Concern

  # tinyproxy's port on every CKYC host (config/ckyc/tinyproxy_setup.sh)
  PROXY_PORT = 8888
  CONNECTION_CLASSES = %w[CkycConnection KraConnection].freeze
  LABELS = { "CkycConnection" => "CKYC", "KraConnection" => "KRA" }.freeze

  MESSAGES = {
    blank: "Enter the client's server IP",
    # The examples read "10.0.x.x", not a full address: a real private example must stay private (the check below rejects
    # anything else), and a full private address would be flagged by the support code copy's server-address scan
    not_an_ip: "Enter an IP address, like 10.0.x.x",
    public_ip: "That looks like a public IP. Enter the server's private IP, like 10.0.x.x",
    taken: "This server belongs to another client"
  }.freeze

  # Loopback is how a laptop reaches a server through an SSH tunnel, so it counts outside production
  def self.problem_with(value)
    return :not_an_ip unless value.match?(/\A\d{1,3}(\.\d{1,3}){3}\z/)

    ip = IPAddr.new(value)
    return if ip.private? || (ip.loopback? && !Rails.env.production?)

    :public_ip
  rescue IPAddr::InvalidAddressError
    :not_an_ip
  end

  # { "192.0.2.150" => ["Acme Capital"] }: every server on a connection, with the funds that use it
  def self.clients_by_server
    CONNECTION_CLASSES.each_with_object({}) do |name, servers|
      name.constantize.where.not(server_ip: [nil, ""]).includes(:entity).find_each do |connection|
        clients = servers[connection.server_ip] ||= []
        clients << connection.entity.name unless clients.include?(connection.entity.name)
      end
    end
  end

  included do
    normalizes :server_ip, with: ->(value) { value.to_s.strip.presence }

    validate :server_ip_given, if: :server_ip_required?
    # E3: only when the address is set or changed, so rows that already share a server keep saving
    validate :server_ip_usable, if: -> { server_ip.present? && will_save_change_to_server_ip? }

    after_save :move_other_connection_to_server, if: -> { saved_change_to_server_ip? && server_ip.present? }
  end

  def server_ip_required?
    true
  end

  # The same fund's KRA connection for a CKYC one, and the other way round
  def other_connection
    other = (CONNECTION_CLASSES - [self.class.name]).sole.constantize
    other.find_by(entity_id:)
  end

  private

  def server_ip_given
    errors.add(:base, MESSAGES[:blank]) if server_ip.blank? # X1, X2
  end

  def server_ip_usable
    problem = WithServerIp.problem_with(server_ip)
    return errors.add(:base, MESSAGES[problem]) if problem # X3
    return errors.add(:base, MESSAGES[:taken]) if server_of_another_fund? # X4

    check_matches_other_connection if new_record? # X5
  end

  def server_of_another_fund?
    CONNECTION_CLASSES.any? { |name| name.constantize.where(server_ip:).where.not(entity_id:).exists? }
  end

  def check_matches_other_connection
    other = other_connection
    return if other&.server_ip.blank? || other.server_ip == server_ip

    errors.add(:base, "This client's #{LABELS.fetch(other.class.name)} connection uses #{other.server_ip}")
  end

  # E2: moving a fund to another server moves both its connections, in this save's transaction. Saving the other
  # one runs its own callbacks (test status, audit, security event); it then finds nothing left to move.
  def move_other_connection_to_server
    other = other_connection
    return if other.nil? || other.server_ip == server_ip

    other.server_ip = server_ip
    other.save!(validate: false)
  end
end
