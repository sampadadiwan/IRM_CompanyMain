# Shows a new signing secret once (openspec/changes/integration-webhook-out D3). After create or
# rotate the secret is held for 10 minutes in Redis — encrypted, keyed to the admin and the
# connection — and the secret page takes it with GETDEL, so a reload or another person sees nothing.
# It is never logged, never in Activity, never in the session cookie.
module WebhookSecretReveal
  TTL = 10.minutes
  PURPOSE = :integration_webhook_secret

  module_function

  # kind: "webhook_secret", or "push_token" (integration-instant-sync D2)
  def hold!(connection, user, secret, kind: "webhook_secret")
    Sidekiq.redis { |redis| redis.call("SET", key(connection, user, kind), encryptor.encrypt_and_sign(secret, purpose: PURPOSE), "EX", TTL.to_i) }
  end

  # The secret the first time, then nil
  def take!(connection, user, kind: "webhook_secret")
    sealed = Sidekiq.redis { |redis| redis.call("GETDEL", key(connection, user, kind)) }
    sealed && encryptor.decrypt_and_verify(sealed, purpose: PURPOSE)
  rescue ActiveSupport::MessageEncryptor::InvalidMessage
    nil
  end

  def key(connection, user, kind = "webhook_secret")
    "integrations:#{kind}:#{connection.id}:#{user.id}"
  end

  def encryptor
    key = Rails.application.key_generator.generate_key("integrations webhook secret reveal", ActiveSupport::MessageEncryptor.key_len)
    ActiveSupport::MessageEncryptor.new(key)
  end
end
