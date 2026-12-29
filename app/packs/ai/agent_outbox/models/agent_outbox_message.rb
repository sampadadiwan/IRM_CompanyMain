# frozen_string_literal: true

# One investor message drafted by an AI agent, from the draft to what happened to it (add-jarvis-outbox, design card ③). Nothing
# here sends: the Outbox screens let a person look, edit the note, hold or discard; only AgentOutboxConfirm (after a passkey
# or code) and AgentOutboxSendJob move a draft towards an email.
#
#   pending ⇄ held ──▶ approved ──▶ sending ──▶ sent | failed
#      └────────┴──▶ discarded | withdrawn | expired        (closed: never reopened - draft again)
#
# open_slot is 1 while a draft is waiting or in flight (pending, held, approved, sending) and NULL once closed. The unique
# index over it means one draft per record and kind can be live at a time (E202): a second insert collides and is reported
# "already drafted". NULLs never collide, so a closed draft frees the slot (E203).
#
# "Expired" is also derived at read time (expires_at passed) so a stale draft is never selectable between upkeep runs (E228).
#
# @see openspec/changes/add-jarvis-outbox/design.md (Lifecycles, D36), lld.md (Method Contracts)
class AgentOutboxMessage < ApplicationRecord
  # lock_version changes on every note edit and is not a business fact
  include Trackable.new(audit_except: %i[lock_version updated_at])

  class BadTransition < StandardError; end

  STATUSES = %w[pending held approved sending sent failed discarded withdrawn expired].freeze
  OPEN = %w[pending held].freeze
  # approved and sending still hold the open slot: a record with a send in flight must not be drafted a second time
  SLOT_HOLDING = %w[pending held approved sending].freeze
  CLOSED = %w[sent failed discarded withdrawn expired].freeze
  EXPIRES_AFTER = 72.hours
  NOTE_AUTHORS = %w[agent user].freeze

  TRANSITIONS = {
    "pending" => %w[held discarded withdrawn expired approved],
    "held" => %w[pending discarded withdrawn expired approved],
    "approved" => %w[sending withdrawn pending failed],
    "sending" => %w[sent failed]
  }.freeze

  belongs_to :entity
  belongs_to :investor
  belongs_to :fund, optional: true
  belongs_to :requested_by, class_name: "User"
  belongs_to :record, polymorphic: true
  belongs_to :approval, class_name: "AgentOutboxApproval", optional: true

  # Tenant, record and kind never change after the draft is written (a request cannot re-point it)
  attr_readonly :entity_id, :kind, :record_type, :record_id, :investor_id, :batch_ref, :requested_by_id, :source

  validates :status, inclusion: { in: STATUSES }
  validates :kind, inclusion: { in: ->(_) { AgentOutboxKinds.keys } }
  validates :note, length: { maximum: AgentOutboxNoteFilter::MAX_LENGTH }, allow_nil: true
  validate :note_passes_filter, if: -> { will_save_change_to_note? && note.present? }

  scope :open, -> { where(status: OPEN) }
  scope :closed, -> { where(status: CLOSED) }
  scope :for_batch, ->(ref) { where(batch_ref: ref) }
  # What the list shows as live: open and not past its expiry
  scope :live, -> { open.where(expires_at: Time.current..) }

  # @return [Boolean] E228 — stored as expired, or open and past expires_at (before the hourly job has run)
  def expired?
    status == "expired" || (OPEN.include?(status) && expires_at <= Time.current)
  end

  # The status the screens show: "expired" the moment the time passes, whatever the job has persisted
  def display_status
    expired? ? "expired" : status
  end

  def open?
    OPEN.include?(status) && !expired?
  end

  # Still pending or held in the database, and past expires_at: the upkeep job's own test, made under the row lock
  def open_status_and_due?
    OPEN.include?(status) && expires_at <= Time.current
  end

  def kind_definition
    AgentOutboxKinds.fetch(kind)
  end

  # Moves the draft forward and keeps open_slot, actor and timestamps in step. The caller holds the row lock where a race matters.
  #
  # @param to [String]
  # @param by [User, nil] who decided (nil: the system - upkeep, re-check)
  # @param reason [String, nil] a short code (paid, changed, uncertain, ...)
  # @param detail [String, nil] the sentence the person reads
  # @raise [BadTransition] when `to` is not reachable from the current status
  # @param extra [Hash] more columns written in the SAME update (one audit row, one query), e.g. approval_id at approval
  def transition!(to, by: nil, reason: nil, detail: nil, **extra)
    to = to.to_s
    raise BadTransition, "This draft is closed." if TRANSITIONS.fetch(status, []).exclude?(to)

    attrs = { status: to, open_slot: (SLOT_HOLDING.include?(to) ? 1 : nil), status_reason: reason, status_detail: detail&.truncate(255) }
    attrs[:approved_at] = Time.current if to == "approved"
    attrs[:sent_at] = Time.current if to == "sent"
    update!(attrs.merge(extra))
    self
  end

  # E263 — a draft whose facts changed since it was reviewed gets today's facts and goes (back) to pending so it is reviewed again
  def refresh!(quoted_figures:, recipient_user_ids:, content_hash:, reason: "changed", detail: nil)
    update!(status: "pending", open_slot: 1, quoted_figures:, recipient_user_ids:, content_hash:, status_reason: reason, status_detail: detail&.truncate(255))
  end

  private

  def note_passes_filter
    result = AgentOutboxNoteFilter.check(note)
    errors.add(:note, result.message) unless result.ok?
  end
end
