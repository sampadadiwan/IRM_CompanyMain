class WorkflowMagicLinkAction < Trailblazer::Operation
  PURPOSE = 'workflow_magic_link'

  # SG3 — the name the signing key is derived for (Rails.application.message_verifier)
  VERIFIER_NAME = :workflow_magic_link

  private

  # SG3 — a key derived for workflow links alone. It used to be the raw SECRET_KEY_BASE shared with
  # DocShareTokenService, kept apart only by the purpose string; now a doc-share token can never
  # verify as a workflow link, and the reverse (SG3-X1).
  def verifier
    Rails.application.message_verifier(VERIFIER_NAME)
  end

  # SG3 — the old raw-secret verifier, only to read links minted before the change (SG3-H1).
  # Workflow links carry NO expiry (WorkflowMagicLinkGenerate), so unlike the KYC / KPI / doc-share
  # links this fallback does not age out on its own: removing it ends every workflow link sent
  # before the SG3 release. Decide that with the product owner before deleting it.
  def legacy_verifier
    ActiveSupport::MessageVerifier.new(Rails.application.credentials["SECRET_KEY_BASE"], digest: 'SHA256')
  end
end
