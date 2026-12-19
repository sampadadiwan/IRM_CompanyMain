# frozen_string_literal: true

# Proves the signed-in person meant THIS approval (add-jarvis-outbox design card ⑥, D29): the browser's passkey assertion over the
# approval's own challenge, verified with the webauthn gem (PasskeyAssertion).
#
# Passkey only (owner, 2026-12-18). There used to be a two-factor code fallback; it was removed so the app has one confirmation rule:
# the planned "sudo window" for gated approves and deletes accepts passkeys only, and a code (WhatsApp / SMS / authenticator) can be
# phished or SIM-swapped, while a passkey is bound to this site and to a device the person holds. A person without a passkey is told
# to add one (My profile › Passkeys).
#
# This class only DECIDES whether the person is who they say and the approval is the one they saw; it does not send or change a
# draft. On success the caller (AgentOutboxConfirm) takes the approval from `proposed` to `confirmed` inside its own transaction,
# so a second submit finds it already used (X215). A refusal always says in words that nothing was sent.
#
# @see openspec/changes/add-jarvis-outbox/lld.md (Method Contracts), business-rules.md H212 E246 X215 X218 X219
class ApprovalConfirmation
  Result = Struct.new(:confirmed, :refusal, :how, :credential, :sign_count, keyword_init: true) do
    def confirmed? = confirmed == true
  end

  USED = "This approval has already been used."
  EXPIRED = "This approval expired. Review the drafts again."
  NOT_FOUND_METHOD = "You need a passkey to approve outbox messages."

  def self.call(**) = new(**).call

  # @param approval [AgentOutboxApproval]
  # @param assertion [String, nil] the browser's assertion JSON
  def initialize(approval:, user:, assertion: nil)
    @approval = approval
    @user = user
    @assertion = assertion
  end

  def call
    return refuse(USED) unless @approval.proposed?
    return refuse(EXPIRED) if @approval.expired?
    return refuse("This approval doesn't belong to you.") unless @approval.user_id == @user.id
    return refuse(AgentOutboxMessagePolicy::AS_ANOTHER_USER) unless AiSelfGpUser.allowed?(@user)
    # The challenge is recomputed from what the approval stored; a row altered after it was written confirms nothing
    return refuse(PasskeyAssertion::MISMATCH) unless @approval.challenge_intact?

    # No assertion: a two-factor code or an empty post is never enough (passkey only, owner 2026-12-18)
    return refuse(NOT_FOUND_METHOD) if @assertion.blank?

    confirm_with_passkey
  end

  # The ways this user can confirm now, for the popup: a passkey or nothing (then the popup says how to add one)
  def self.methods_for(user)
    { passkey: user.webauthn_credentials.exists? }
  end

  private

  def confirm_with_passkey
    verified = PasskeyAssertion.verify(user: @user, challenge_bytes: @approval.challenge_bytes, response: @assertion)
    return refuse(verified.message) unless verified.ok?

    Result.new(confirmed: true, how: "passkey", credential: verified.credential, sign_count: verified.sign_count)
  end

  def refuse(sentence)
    Result.new(confirmed: false, refusal: sentence)
  end
end
