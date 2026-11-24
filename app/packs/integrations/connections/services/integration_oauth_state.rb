# The one-time `state` value that ties a return from the other system's sign-in page to the person
# who started it (design D4). It is signed, expires in 10 minutes, names the user, entity, connector
# and (for a reconnect) the connection, and is single-use: its nonce lives in the session and is
# deleted on the first return. Worked examples E2 (expired), E3 (replayed), E4 (someone else's).
module IntegrationOauthState
  class Invalid < StandardError; end

  PURPOSE = :integration_oauth
  EXPIRES_IN = 10.minutes
  SESSION_KEY = :integration_oauth_nonce

  module_function

  # simulated: the sign-in goes through the vendor's simulated consent page and mock API
  # (integration-simulated-systems D4)
  # owner_id: the record the connection will belong to when it isn't the firm (a portfolio company, xero-connector D1)
  # extra: the connector's checked sign-in input (Dynamics: the org URL, crm-connectors-hubspot-dynamics S3) — signed
  # here, so the callback never takes it from the query string
  def issue(session:, user:, provider_key:, connection: nil, simulated: false, owner_id: nil, extra: {})
    nonce = SecureRandom.urlsafe_base64(24)
    session[SESSION_KEY] = nonce
    data = { "n" => nonce, "u" => user.id, "e" => user.entity_id, "p" => provider_key, "c" => connection&.id, "s" => simulated, "o" => owner_id }
    data["x"] = extra if extra.present?
    verifier.generate(data, expires_in: EXPIRES_IN, purpose: PURPOSE)
  end

  # xero-connector D3 — a founder's sign-in through a connect link: no user; the link is re-checked at return
  def issue_for_link(session:, link:)
    nonce = SecureRandom.urlsafe_base64(24)
    session[SESSION_KEY] = nonce
    verifier.generate({ "n" => nonce, "l" => link.id, "e" => link.entity_id, "p" => link.provider, "s" => link.simulated,
                        "o" => link.investor_id }, expires_in: EXPIRES_IN, purpose: PURPOSE)
  end

  # @return the link's state (or raises Invalid) — single use through the session nonce
  def consume_for_link(session:, token:)
    expected_nonce = session.delete(SESSION_KEY)
    data = verifier.verified(token.to_s, purpose: PURPOSE)
    raise Invalid, "unverifiable or expired" unless data.is_a?(Hash) && data["l"].present?
    raise Invalid, "replayed" unless expected_nonce.present? && ActiveSupport::SecurityUtils.secure_compare(expected_nonce, data["n"].to_s)

    to_result(data)
  end

  def peek_for_link(session:, token:)
    data = verifier.verified(token.to_s, purpose: PURPOSE)
    raise Invalid, "unverifiable or expired" unless data.is_a?(Hash) && data["l"].present?
    raise Invalid, "replayed" unless session[SESSION_KEY].present? && ActiveSupport::SecurityUtils.secure_compare(session[SESSION_KEY], data["n"].to_s)

    to_result(data)
  end

  # The same checks as consume, without using the state up: the simulated consent page shows it
  # before the callback consumes it
  def peek(session:, token:, user:)
    data = verifier.verified(token.to_s, purpose: PURPOSE)
    raise Invalid, "unverifiable or expired" unless data.is_a?(Hash)

    expected_nonce = session[SESSION_KEY]
    raise Invalid, "replayed" unless expected_nonce.present? && ActiveSupport::SecurityUtils.secure_compare(expected_nonce, data["n"].to_s)
    raise Invalid, "not this user" unless data["u"] == user.id && data["e"] == user.entity_id

    to_result(data)
  end

  # @return [Hash] { provider_key:, entity_id:, connection_id:, simulated: }
  # @raise [Invalid] bad signature, expired, replayed, or started by someone else
  def consume(session:, token:, user:)
    expected_nonce = session.delete(SESSION_KEY)
    data = verifier.verified(token.to_s, purpose: PURPOSE)
    raise Invalid, "unverifiable or expired" unless data.is_a?(Hash)
    raise Invalid, "replayed" unless expected_nonce.present? && ActiveSupport::SecurityUtils.secure_compare(expected_nonce, data["n"].to_s)
    raise Invalid, "not this user" unless data["u"] == user.id && data["e"] == user.entity_id

    to_result(data)
  end

  def to_result(data)
    { provider_key: data["p"], entity_id: data["e"], connection_id: data["c"], simulated: data["s"] == true,
      owner_id: data["o"], link_id: data["l"], extra: data["x"].is_a?(Hash) ? data["x"] : {} }
  end

  def verifier
    Rails.application.message_verifier(PURPOSE)
  end
end
