# Returns the payload hash (with string keys via with_indifferent_access) or nil on tampering.
class WorkflowMagicLinkVerify < WorkflowMagicLinkAction
  step :verify

  def verify(ctx, token:, **)
    # SG3 — the derived key first, then a link minted before the change (SG3-H1)
    raw = verifier.verified(token, purpose: PURPOSE) || legacy_verifier.verify(token, purpose: PURPOSE)
    ctx[:payload] = raw.with_indifferent_access
    true
  rescue ActiveSupport::MessageVerifier::InvalidSignature,
         ActiveSupport::MessageVerifier::ExpiredSignature,
         ActiveSupport::MessageVerifier::InvalidMessage
    ctx[:payload] = nil
    true
  end
end
