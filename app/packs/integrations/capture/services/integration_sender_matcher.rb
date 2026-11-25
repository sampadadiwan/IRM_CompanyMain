# Who the sender is in CapHive: the active user of the connection's firm with the sender's email
# (slack-capture card ③, D3). The match is remembered as a record link (local User, external User,
# fingerprint = SHA-256 of the email — never the email itself) and re-checked after 24 hours.
# The user is always re-confirmed active and in the firm. Worked examples H5, E1, X8–X10.
module IntegrationSenderMatcher
  RECHECK_AFTER = 24.hours

  module_function

  # @return [user, nil] or [nil, [:no_user, email]]
  def call(connection, external_user_id)
    link = IntegrationRecordLink.find_for_external(connection, "User", external_user_id)
    if link&.last_synced_at && link.last_synced_at > RECHECK_AFTER.ago # H5
      user = User.find_by(id: link.local_id)
      return [user, nil] if usable?(user, connection)
    end

    email = connection.connector.lookup_user_email(connection, external_user_id).to_s.strip.downcase
    user = email.present? ? connection.entity.employees.where("LOWER(email) = ?", email).first : nil
    unless usable?(user, connection)
      link&.destroy! # E1 — the old match is removed
      return [nil, [:no_user, email.presence || "unknown"]]
    end

    remember(connection, link, user, external_user_id, email)
    [user, nil]
  end

  def usable?(user, connection)
    user.present? && user.active? && user.entity_id == connection.entity_id
  end

  def remember(connection, link, user, external_user_id, email)
    fingerprint = Digest::SHA256.hexdigest(email)
    if link && link.local_id == user.id
      link.touch_sync!(fingerprint)
    else
      link&.destroy!
      IntegrationRecordLink.link!(connection, user, external_type: "User", external_id: external_user_id, origin: "external",
                                                    fingerprint:)
    end
  rescue IntegrationRecordLink::Conflict
    nil # a parallel first request linked it; the match stands
  end
end
