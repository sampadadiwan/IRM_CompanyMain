# frozen_string_literal: true

require "digest"

# One person's decision on a set of drafts, and the proof they confirmed it (add-jarvis-outbox D29, design card ⑤). A proposal is
# written when the person asks to approve (from the Outbox screen or from Jarvis). It changes NOTHING by itself; only a
# confirmation (passkey or code) that matches THIS proposal's digest moves any draft towards an email.
#
#   proposed ──▶ confirmed | refused (3 wrong codes, or the allowance) | expired (5 minutes) | superseded (a newer proposal)
#
# The challenge a passkey signs is derived from the approval's own id, a random nonce and a digest of exactly which drafts (and
# which fingerprint of each) are being decided, so a response made for one approval or one selection cannot confirm another (X218).
# It is recomputed from the stored fields at confirm and never taken from the request.
class AgentOutboxApproval < ApplicationRecord
  STATUSES = %w[proposed confirmed refused expired superseded].freeze
  TTL = 5.minutes
  MAX_CODE_ATTEMPTS = 3
  PREFIX = "caphive.outbox.v1|"

  belongs_to :entity
  belongs_to :user
  belongs_to :webauthn_credential, optional: true
  has_many :messages, class_name: "AgentOutboxMessage", foreign_key: :approval_id, dependent: :nullify, inverse_of: :approval

  validates :status, inclusion: { in: STATUSES }
  validates :source, inclusion: { in: %w[screen jarvis] }

  scope :proposed, -> { where(status: "proposed") }

  def proposed? = status == "proposed"

  def expired?
    challenge_expires_at <= Time.current
  end

  # [[id, hash], ...] of every draft the proposal names, with what is to be done to it
  def items
    { "send" => send_items.to_a, "hold" => hold_items.to_a, "discard" => discard_items.to_a }
  end

  def send_ids = send_items.to_a.map(&:first)

  def hold_ids = hold_items.to_a.map(&:first)

  def discard_ids = discard_items.to_a.map(&:first)

  def all_ids = send_ids + hold_ids + discard_ids

  # SHA-256 of "action:id:hash" lines, sorted - what the person is deciding, in one value
  def self.digest_of(send_items, hold_items, discard_items)
    lines = { "send" => send_items, "hold" => hold_items, "discard" => discard_items }.flat_map do |action, pairs|
      pairs.to_a.map { |id, hash| "#{action}:#{id}:#{hash}" }
    end
    Digest::SHA256.hexdigest(lines.sort.join("\n"))
  end

  # The 32 raw bytes a passkey must sign, recomputed from the stored fields (lld.md > Digest and challenge)
  def challenge_bytes
    Digest::SHA256.digest("#{PREFIX}#{id}|".b + nonce.b + "|#{digest}".b)
  end

  # What a stored challenge should be, to check a row was not tampered with
  def challenge_intact?
    challenge == challenge_bytes.unpack1("H*") && digest == self.class.digest_of(send_items, hold_items, discard_items)
  end
end
