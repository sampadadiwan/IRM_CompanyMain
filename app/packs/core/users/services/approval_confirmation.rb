# frozen_string_literal: true

# Proves the signed-in person meant THIS approval (add-jarvis-outbox design card ⑥, D29, D30). Two ways, same outcome:
#
#   passkey  the browser's assertion over the approval's own challenge, verified with the webauthn gem (PasskeyAssertion);
#   code     the person's two-factor code (authenticator app, or the WhatsApp / SMS code "Use a code instead" sent), checked by the
#            same TwoFactorVerifier the sign-in screen uses, three tries, each miss counted toward the account's hourly lock.
#
# This class only DECIDES whether the person is who they say and the approval is the one they saw; it does not send or change a
# draft. On success the caller (AgentOutboxConfirm) takes the approval from `proposed` to `confirmed` inside its own transaction,
# so a second submit finds it already used (X215). A refusal always says in words that nothing was sent.
#
# @see openspec/changes/add-jarvis-outbox/lld.md (Method Contracts), business-rules.md H212 E244-E247 X215 X218 X219 X221
class ApprovalConfirmation
  Result = Struct.new(:confirmed, :refusal, :attempts_left, :how, :credential, :sign_count, keyword_init: true) do
    def confirmed? = confirmed == true
  end

  USED = "This approval has already been used."
  EXPIRED = "This approval expired. Review the drafts again."
  NOT_FOUND_METHOD = "Add a passkey or switch on two-factor in My profile to approve outbox messages."
  TOO_MANY = "Too many wrong codes. Nothing was sent. Start the approval again."

  def self.call(**) = new(**).call

  # @param approval [AgentOutboxApproval]
  # @param assertion [String, nil] the browser's assertion JSON
  # @param code [String, nil]
  def initialize(approval:, user:, assertion: nil, code: nil)
    @approval = approval
    @user = user
    @assertion = assertion
    @code = code
  end

  def call
    return refuse(USED) unless @approval.proposed?
    return refuse(EXPIRED) if @approval.expired?
    return refuse("This approval doesn't belong to you.") unless @approval.user_id == @user.id
    return refuse(AgentOutboxMessagePolicy::AS_ANOTHER_USER) unless AiSelfGpUser.allowed?(@user)
    # The challenge is recomputed from what the approval stored; a row altered after it was written confirms nothing
    return refuse(PasskeyAssertion::MISMATCH) unless @approval.challenge_intact?

    @assertion.present? ? confirm_with_passkey : confirm_with_code
  end

  # The ways this user can confirm now, for the popup: passkey and / or code
  def self.methods_for(user)
    { passkey: user.webauthn_credentials.exists?, code: user.two_factor_mode.present? }
  end

  private

  def confirm_with_passkey
    verified = PasskeyAssertion.verify(user: @user, challenge_bytes: @approval.challenge_bytes, response: @assertion)
    return refuse(verified.message) unless verified.ok?

    Result.new(confirmed: true, how: "passkey", credential: verified.credential, sign_count: verified.sign_count)
  end

  def confirm_with_code
    return refuse(NOT_FOUND_METHOD) if @user.two_factor_mode.blank?
    return refuse(TOO_MANY) if @approval.code_attempts >= AgentOutboxApproval::MAX_CODE_ATTEMPTS

    return Result.new(confirmed: true, how: "two_factor") if TwoFactorVerifier.verify(@user, @code)

    miss
  end

  # X221 — a wrong code counts on the approval (3 tries), toward the account's hourly lock, and in the security trail
  def miss
    attempts = @approval.code_attempts + 1
    TwoFactorVerifier.record_failure(@user, challenge_id: nil)
    SecurityEvents.record("two_factor.code_failed", user: @user, door: "outbox_approval", outcome: :failure,
                                                    details: { attempt: attempts, challenge_ended: attempts >= AgentOutboxApproval::MAX_CODE_ATTEMPTS })
    if attempts >= AgentOutboxApproval::MAX_CODE_ATTEMPTS
      @approval.update!(code_attempts: attempts, status: "refused")
      return Result.new(confirmed: false, refusal: TOO_MANY, attempts_left: 0)
    end

    @approval.update!(code_attempts: attempts)
    left = AgentOutboxApproval::MAX_CODE_ATTEMPTS - attempts
    Result.new(confirmed: false, refusal: "Invalid code. #{left} attempt(s) remaining.", attempts_left: left)
  end

  def refuse(sentence)
    Result.new(confirmed: false, refusal: sentence)
  end
end
