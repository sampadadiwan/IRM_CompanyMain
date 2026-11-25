# The organisation step of a sign-in that lists several (xero-connector card ②, D4). The grant waits,
# encrypted, in Redis for 10 minutes under a random id — the founder has no session to hold it, and
# Rails.cache is a null store in test. Choosing takes it out atomically (GETDEL), so it is used once.
# Worked examples H2, H3, X1.
module IntegrationOrganisationChoice
  TTL = 10.minutes
  KEY = "integrations:organisation_choice:%s".freeze

  class Expired < StandardError; end

  class Taken < StandardError
    attr_reader :owner_name

    def initialize(owner_name)
      @owner_name = owner_name
      super("already connected to #{owner_name}")
    end
  end

  module_function

  # payload: provider, entity_id, owner_id, user_id (admin) or link_id (founder), grant (credentials,
  # expires_at, settings incl. tenants)
  def hold!(payload)
    id = SecureRandom.urlsafe_base64(24)
    Sidekiq.redis { |r| r.call("SET", format(KEY, id), encryptor.encrypt_and_sign(payload.to_json), "EX", TTL.to_i) }
    id
  end

  def fetch(id)
    raw = Sidekiq.redis { |r| r.call("GET", format(KEY, id.to_s.first(64))) }
    raw && JSON.parse(encryptor.decrypt_and_verify(raw))
  rescue ActiveSupport::MessageEncryptor::InvalidMessage, JSON::ParserError
    nil
  end

  def take!(id)
    raw = Sidekiq.redis { |r| r.call("GETDEL", format(KEY, id.to_s.first(64))) }
    raise Expired, "expired" unless raw

    JSON.parse(encryptor.decrypt_and_verify(raw))
  rescue ActiveSupport::MessageEncryptor::InvalidMessage, JSON::ParserError
    raise Expired, "unreadable"
  end

  # The connection for the chosen organisation; X1 — refused when the firm already has it for another company
  # The firm's row is locked first so two sign-ins finishing together (two founders, or a founder and an
  # admin) can't both pass the check — a partial unique index isn't available on MySQL (design review defect 5)
  def connect!(provider:, grant:, tenant:, owner:, user:)
    IntegrationConnection.transaction do
      Entity.where(id: owner.entity_id).lock.pluck(:id)
      taken = IntegrationConnection.where(entity_id: owner.entity_id, provider: provider.key, external_account_id: tenant["tenant_id"])
                                   .not_disconnected.first
      raise Taken, taken.owner.try(:investor_name) || taken.name if taken

      IntegrationConnection.create_from_grant!(entity: owner.entity, owner:, provider:, grant: provider.grant_for(grant, tenant, owner), user:)
    end
  end

  def grant_from(payload)
    g = payload.fetch("grant")
    IntegrationProvider::Grant.new(credentials: g["credentials"], expires_at: g["expires_at"] && Time.zone.parse(g["expires_at"]),
                                   external_account_id: nil, external_account_name: nil, name: g["name"], settings: g["settings"])
  end

  def serialise_grant(grant)
    { "credentials" => grant.credentials, "expires_at" => grant.expires_at&.iso8601, "name" => grant.name, "settings" => grant.settings }
  end

  def encryptor
    key = ActiveSupport::KeyGenerator.new(Rails.application.secret_key_base).generate_key("integrations organisation choice", 32)
    ActiveSupport::MessageEncryptor.new(key)
  end
end
