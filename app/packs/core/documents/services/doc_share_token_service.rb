class DocShareTokenService
  # SECURITY (finding M2): a document share link is an unauthenticated bearer token —
  # DocSharesController#view serves the document to anyone holding the URL. Give it a bounded
  # lifetime so a leaked/forwarded link cannot be replayed indefinitely. verify_token already
  # rescues ExpiredSignature → nil, so an expired link shows the "This link has expired or is invalid" page.
  DEFAULT_TTL = 30.days

  # SG3 — the name the signing key is derived for (Rails.application.message_verifier). Doc share
  # links and reading tokens share it; their purpose strings still keep them apart.
  VERIFIER_NAME = :doc_share

  def initialize(purpose: 'doc_share_token')
    # SG3 — a key derived for doc shares alone, so a workflow link (or any other token) can never
    # verify as a doc share, and the reverse (SG3-X1)
    @verifier = Rails.application.message_verifier(VERIFIER_NAME)
    # SG3 — the old raw-secret verifier, only to read links minted before the change (SG3-H1).
    # TODO(2027-01-06): remove — 30 days (DEFAULT_TTL) after the SG3 release every old link has expired.
    @legacy_verifier = ActiveSupport::MessageVerifier.new(Rails.application.credentials["SECRET_KEY_BASE"], digest: 'SHA256')
    @purpose = purpose
  end

  def generate_token(doc_share_id, expires_in: DEFAULT_TTL)
    @verifier.generate(doc_share_id, purpose: @purpose, expires_in: expires_in)
  end

  def verify_token(token)
    # The derived key first; a link minted before SG3 falls back to the old key
    @verifier.verified(token, purpose: @purpose) || @legacy_verifier.verified(token, purpose: @purpose)
  rescue ActiveSupport::MessageVerifier::InvalidSignature, ActiveSupport::MessageVerifier::ExpiredSignature
    nil # Return nil for invalid or expired tokens
  end
end
