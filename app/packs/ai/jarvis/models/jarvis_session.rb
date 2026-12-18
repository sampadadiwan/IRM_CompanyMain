# frozen_string_literal: true

# One sitting with Jarvis (voice). The server's handle for it: who, which firm, when it ends and how many lookups it
# has made. Lookups and turn reports are accepted only for an open session of the requesting user (H2, X7, X8).
# Holds no audio and no figures.
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (card ② Gate and session)
class JarvisSession < ApplicationRecord
  STATUSES = %w[open ended].freeze
  # H2 — a sitting lasts at most 15 minutes (E3)
  DURATION = 15.minutes

  belongs_to :entity
  belongs_to :user
  has_many :jarvis_turns, dependent: :delete_all
  has_many :jarvis_lookups, dependent: :delete_all

  # Tenant and owner never move once the row exists (X7)
  attr_readonly :entity_id, :user_id

  validates :status, inclusion: { in: STATUSES }
  validates :expires_at, :live_model, presence: true
  validates :live_model, length: { maximum: 80 }
  validates :lookups_count, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  # D9 — the snapshots of the firm's allowance (JarvisLimits::CEILINGS), at least 1 so a session can look something up
  validates :lookup_limit, :minute_limit, numericality: { only_integer: true, greater_than_or_equal_to: 1 }
  validates :minute_limit, numericality: { less_than_or_equal_to: 120 }

  scope :open_status, -> { where(status: "open") }

  # @return [Boolean] E3, X8 — not ended and not past its 15 minutes. Expiry is derived: nothing is written when it passes.
  def open?
    status == "open" && expires_at > Time.current
  end

  # @return [Boolean] E3 — open in the database but past its time
  def expired?
    status == "open" && expires_at <= Time.current
  end

  # @return [Boolean] true when the session is open and should now be refused as expired (the 410 case)
  def expire_if_due!
    expired?
  end

  # E2, X8 — ends the sitting: nothing more is accepted for it
  def end!
    return if status == "ended"

    update!(status: "ended", ended_at: Time.current)
  end
end
