# frozen_string_literal: true

require "digest"

# One person's decision about a capital distribution, and the proof they confirmed it. Jarvis writes a proposal when the person asks for
# something; it changes NOTHING by itself. Only a passkey answer over THIS proposal's own challenge applies it (DistributionActionConfirm).
#
#   proposed ──▶ confirmed | refused (the world changed, or it may not be done) | superseded (a newer proposal)
#   A proposal older than five minutes is still `proposed` but can no longer be confirmed (expired?).
#
# The challenge is derived from the row's id, a random nonce and a digest of the whole decision: which action, on which record, with which
# arguments, over which figures. An answer signed for one proposal can never confirm another. Same scheme as AgentOutboxApproval, with
# its own prefix so an Outbox signature is never a distribution's.
#
# @see docs/modules/ai/jarvis/jarvis_distribution_management_design.md
class DistributionActionProposal < ApplicationRecord
  STATUSES = %w[proposed confirmed refused superseded].freeze
  CREATE = "create_distribution"
  TTL = 5.minutes
  PREFIX = "caphive.distribution.v1|"

  # ApprovalConfirmation is shared with the Outbox, whose words are about drafts. The check itself is left alone; its sentences are said here
  WORDS = {
    ApprovalConfirmation::EXPIRED => "This proposal expired. Ask Jarvis again.",
    ApprovalConfirmation::NOT_FOUND_METHOD => "You need a passkey to confirm this.",
    PasskeyAssertion::MISMATCH => "That passkey answer was for something else. Try again.",
    ApprovalConfirmation::USED => "This proposal has already been used or replaced."
  }.freeze

  belongs_to :entity
  belongs_to :user
  belongs_to :fund
  belongs_to :capital_distribution, optional: true
  belongs_to :webauthn_credential, optional: true

  attr_readonly :entity_id, :user_id, :fund_id, :capital_distribution_id, :action_key

  validates :status, inclusion: { in: STATUSES }
  validates :action_key, inclusion: { in: ->(_) { DistributionActionPlan::KEYS + [CREATE] } }

  def self.words(sentence) = WORDS.fetch(sentence, sentence)

  def proposed? = status == "proposed"

  def expired? = challenge_expires_at <= Time.current

  def creates? = action_key == CREATE

  def options = params.to_h

  # SHA-256 of the decision. Written with sorted keys: MySQL's JSON type gives an object's keys back in its own order, so a digest of
  # plain to_json would not match after the row is read back
  def self.digest_of(action_key:, fund_id:, capital_distribution_id:, params:, fingerprint:)
    Digest::SHA256.hexdigest(canonical([action_key, fund_id, capital_distribution_id, params.to_h, fingerprint]))
  end

  def self.canonical(value)
    case value
    when Hash then "{#{value.map { |key, inner| "#{key.to_s.to_json}:#{canonical(inner)}" }.sort.join(',')}}"
    when Array then "[#{value.map { |inner| canonical(inner) }.join(',')}]"
    else value.to_s.to_json
    end
  end

  # The 32 raw bytes a passkey must sign, always recomputed from the stored fields
  def challenge_bytes
    Digest::SHA256.digest("#{PREFIX}#{id}|".b + nonce.b + "|#{digest}".b)
  end

  # Adds to what is recorded about the outcome. The confirming request and the job it started both write here, in either order, so each
  # reads the row again under a lock: written from memory, the later one would wipe the other's part.
  def record_result!(facts)
    with_lock { update!(result: result.to_h.merge(facts)) }
  end

  # False when the row was altered after it was written
  def challenge_intact?
    challenge == challenge_bytes.unpack1("H*") &&
      digest == self.class.digest_of(action_key:, fund_id:, capital_distribution_id:, params: options, fingerprint:)
  end
end
