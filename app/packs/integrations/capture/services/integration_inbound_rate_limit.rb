# At most 60 capture requests a minute per workspace, counted after the signature is verified
# (slack-capture card ①, X14). Redis, because Rails.cache is a null store in test.
module IntegrationInboundRateLimit
  LIMIT = 60

  module_function

  def allow?(provider_key, account_key)
    key = "integrations:inbound:#{provider_key}:#{account_key}:#{Time.current.to_i / 60}"
    count = Sidekiq.redis do |redis|
      value = redis.call("INCR", key)
      redis.call("EXPIRE", key, 120) if value == 1
      value
    end
    count <= LIMIT
  end
end
