# Instant sync (openspec/changes/integration-instant-sync): the other system's own automation (a Salesforce Flow, a
# HubSpot workflow, Power Automate) POSTs to the connection's push address with its token, and CapHive fetches at once
# instead of waiting for the hourly pass.
# - D1 The push is only a nudge: its body is never read or trusted; CapHive runs its normal, authenticated fetch.
# - D2 The token is shown once; only its SHA-256 is kept (in the encrypted credentials). New token replaces it.
# - D3 At most one fetch a minute per connection: a push while a fetch ran in the last minute schedules one more a
#   minute later (once), so a burst of 100 wins is one or two fetches.
module IntegrationPush
  PREFIX = "chpush_".freeze
  QUIET = 60.seconds

  module_function

  def on?(connection) = connection.credentials_hash["push_token_digest"].present?

  # @return [String] the new token (shown once)
  def enable!(connection, user)
    token = "#{PREFIX}#{SecureRandom.urlsafe_base64(32)}"
    connection.with_lock do
      connection.update!(credentials: connection.credentials_hash.merge("push_token_digest" => digest(token)).to_json,
                         settings: connection.settings_hash.merge("push_enabled_at" => Time.current.iso8601, "push_enabled_by" => user.full_name))
    end
    token
  end

  def disable!(connection)
    connection.with_lock do
      connection.update!(credentials: connection.credentials_hash.except("push_token_digest").to_json,
                         settings: connection.settings_hash.except("push_enabled_at", "push_enabled_by", "push_pending_until"))
    end
  end

  def valid?(connection, token)
    expected = connection.credentials_hash["push_token_digest"].to_s
    expected.present? && token.to_s.start_with?(PREFIX) && ActiveSupport::SecurityUtils.secure_compare(expected, digest(token))
  end

  # D3 — now, or once a minute from now when a fetch ran in the last minute. Returns :now, :later or :already
  def nudge!(connection, now: Time.current)
    connection.with_lock do
      settings = connection.settings_hash
      pending = settings["push_pending_until"].present? && Time.zone.parse(settings["push_pending_until"].to_s) > now
      return :already if pending

      # A fetch queued by the last push (not started yet), one that ran in the last minute, or one running now
      last_push = settings["push_last_at"].present? ? Time.zone.parse(settings["push_last_at"].to_s) : nil
      recent = (last_push && last_push > now - QUIET) || connection.sync_started_at.present? ||
               connection.integration_sync_runs.exists?(kind: "pass", created_at: (now - QUIET)..)
      settings = settings.merge("push_last_at" => now.iso8601, "push_count" => settings["push_count"].to_i + 1)
      if recent
        connection.update_columns(settings: settings.merge("push_pending_until" => (now + QUIET).iso8601), updated_at: now)
        IntegrationPassJob.set(wait: QUIET).perform_later(connection.id, "inbound")
        :later
      else
        connection.update_columns(settings:, updated_at: now)
        IntegrationPassJob.perform_later(connection.id, "inbound")
        :now
      end
    end
  end

  def url(connection)
    base = URI.parse(ENV.fetch("BASE_URL", "http://localhost:3000"))
    Rails.application.routes.url_helpers.integration_push_url(connection.id, host: base.host, protocol: base.scheme, port: base.port)
  end

  def digest(token) = Digest::SHA256.hexdigest(token.to_s)
end
