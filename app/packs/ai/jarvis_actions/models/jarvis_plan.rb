# frozen_string_literal: true

require "digest"

# The steps Jarvis suggested for one request, and the one approval that covers them all. A draft changes NOTHING; only the person who asked
# can approve it (JarvisPlanApprove), by a click or, when a step is risky, a passkey. JarvisPlanRunner then does exactly these steps.
#
#   draft ──▶ running ──▶ done
#     │          └──────▶ stopped (a step failed, or the person pressed Stop) ──▶ closed (dismissed, or finished by another plan)
#     └──▶ superseded (a newer plan) | dismissed
#   A draft past expires_at is still `draft` but can no longer be approved (lapsed?).
#
# @see docs/modules/ai/jarvis/jarvis_actions_design.md
class JarvisPlan < ApplicationRecord
  STATUSES = %w[draft running done stopped closed superseded dismissed].freeze
  MAX_STEPS = 10
  # How long the passkey popup's challenge can be signed (D9)
  CHALLENGE_TTL = 5.minutes
  PREFIX = "caphive.plan.v1|"
  # A run with no sign of life for this long has lost its job: the person may finish the rest
  STALLED_AFTER = 10.minutes

  belongs_to :entity
  belongs_to :user
  belongs_to :webauthn_credential, optional: true
  belongs_to :continues_plan, class_name: "JarvisPlan", optional: true
  has_many :steps, -> { order(:position) }, class_name: "JarvisPlanStep", dependent: :destroy, inverse_of: :jarvis_plan

  attr_readonly :entity_id, :user_id, :jarvis_session_id, :continues_plan_id

  validates :status, inclusion: { in: STATUSES }
  validates :title, presence: true, length: { maximum: 120 }

  # Stopped partway, or its job was lost, and neither finished nor dismissed: kept in front of the person (design §9)
  scope :unfinished, -> { where(status: "stopped").or(where(status: "running", updated_at: ...STALLED_AFTER.ago)) }

  STATUSES.each { |name| define_method(:"#{name}?") { status == name } }

  # Too late to approve: a draft lives until the end of the day it was made
  def lapsed? = draft? && expires_at <= Time.current

  def stalled? = running? && updated_at < STALLED_AFTER.ago

  def resumable? = stopped? || stalled?

  # ApprovalConfirmation speaks of drafts and the outbox
  WORDS = {
    ApprovalConfirmation::USED => "This plan has already been approved or closed.",
    ApprovalConfirmation::EXPIRED => "That took too long. Close this and press Approve again.",
    ApprovalConfirmation::NOT_FOUND_METHOD => "You need a passkey to approve this plan."
  }.freeze

  def self.words(sentence) = WORDS.fetch(sentence, sentence)

  def done_count = steps.count(&:done?)

  def undone_steps = steps.reject(&:done?)

  # One risky step makes the whole plan a passkey plan. Worked out from the catalogue every time, never stored or taken from the browser (X8)
  def passkey_needed? = steps.any?(&:risky?)

  # SHA-256 over every step in order. An approval is for this value and nothing else (D2)
  def self.digest_of(steps)
    lines = steps.sort_by(&:position).map { |step| [step.position, step.action_key, canonical(step.inputs), step.fingerprint].join("|") }
    Digest::SHA256.hexdigest(lines.join("\n"))
  end

  # Sorted keys: MySQL gives a JSON object's keys back in its own order, so plain to_json would not match after a reload
  def self.canonical(value)
    case value
    when Hash then "{#{value.map { |key, inner| "#{key.to_s.to_json}:#{canonical(inner)}" }.sort.join(',')}}"
    when Array then "[#{value.map { |inner| canonical(inner) }.join(',')}]"
    else value.to_s.to_json
    end
  end

  # False when a step was altered behind the plan's back (X5)
  def digest_intact? = digest == self.class.digest_of(steps)

  # ---- What ApprovalConfirmation asks of anything a passkey approves ----------------------------------------------------------------------

  def proposed? = draft?

  def expired? = lapsed? || challenge_expires_at.nil? || challenge_expires_at <= Time.current

  # The 32 raw bytes a passkey must sign, recomputed from the stored fields
  def challenge_bytes = Digest::SHA256.digest("#{PREFIX}#{id}|".b + nonce.to_s.b + "|#{digest}".b)

  def challenge_intact? = nonce.present? && challenge == challenge_bytes.unpack1("H*") && digest_intact?

  # A fresh challenge each time the popup opens, so an earlier answer is no use
  def start_challenge!
    self.nonce = SecureRandom.bytes(32)
    update!(challenge: challenge_bytes.unpack1("H*"), challenge_expires_at: CHALLENGE_TTL.from_now)
  end
end
