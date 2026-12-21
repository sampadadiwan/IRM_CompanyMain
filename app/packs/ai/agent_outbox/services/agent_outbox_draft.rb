# frozen_string_literal: true

# The one way an AI agent creates an investor message (add-jarvis-outbox D38, design card ②): turns (kind, records, note, requester)
# into Outbox drafts and refuses what does not qualify. NOTHING is sent here - not even a bell. A draft is only a row.
#
#   call ─▶ firm switch ─▶ kind known ─▶ note filter ─▶ allowance ─▶ records (already the user's policy scope), ≤ 50
#        ─▶ eligibility (batched) ─▶ permission per record ─▶ already drafted? ─▶ allowance for the whole request
#        ─▶ insert (each audited, unique open slot) ─▶ Result{ batch_ref, drafted, skipped }
#
# A request is all-or-nothing against the allowance: "drafted 3 of 7" is a confusing answer and invites a retry loop.
#
# @example Meera drafts Call 4's reminders
#   AgentOutboxDraft.call(kind: "capital_call_reminder", records: call.capital_remittances_policy_scoped, user: meera, source: "jarvis")
#   # => 7 drafted in batch "OB-7K2Q"
#
# @see openspec/changes/add-jarvis-outbox/design.md (card ②), lld.md (Method Contracts), business-rules.md H201-H206, E201-E222, X201-X206
class AgentOutboxDraft
  MAX_BATCH = 50
  SOURCES = %w[jarvis user].freeze

  MESSAGES = {
    off: "The outbox is not available for your firm.",
    unknown_kind: "That kind of message can't be drafted.",
    too_many: "That's more than #{MAX_BATCH} reminders. Draft them in smaller groups."
  }.freeze

  Result = Struct.new(:ok, :batch_ref, :drafted, :skipped, :refusal, keyword_init: true) do
    def ok? = ok

    def self.refused(message) = new(ok: false, batch_ref: nil, drafted: [], skipped: [], refusal: message)
  end

  # @param kind [String] a key of AgentOutboxKinds
  # @param records [ActiveRecord::Relation] ALREADY the user's policy scope for the kind's record class (never trusted wider)
  # @param user [User] the requester (a GP user acting as themselves)
  # @param note [String, nil] E217-E220, X201-X204
  # @param source [String] "jarvis" or "user"
  # @return [Result]
  def self.call(**) = new(**).call

  def initialize(kind:, records:, user:, source:, note: nil, jarvis_session: nil, turn_seq: nil)
    @kind_key = kind
    @records = records
    @user = user
    @note = note
    @source = source
    @jarvis_session = jarvis_session
    @turn_seq = turn_seq
  end

  def call
    # X206 — the firm's switch
    return Result.refused(MESSAGES[:off]) unless @user.entity&.permissions&.enable_agent_outbox?

    # X205 — an unknown kind is refused in words, never a 500
    begin
      @kind = AgentOutboxKinds.fetch(@kind_key)
    rescue ArgumentError
      Rails.logger.warn("[agent_outbox] unknown kind #{@kind_key.inspect} entity_id=#{@user.entity_id}")
      return Result.refused(MESSAGES[:unknown_kind])
    end

    # X201–X204 — the note is checked before any row is read
    filtered = AgentOutboxNoteFilter.check(@note)
    return Result.refused(filtered.message) unless filtered.ok?

    @note = filtered.text
    # E214 — a cheap early refusal; the exact check runs again under the lock
    return Result.refused(limit_message(0)) if AgentOutboxLimits.drafts_left(@user.entity).zero?

    records = @kind.candidates(@records).limit(MAX_BATCH + 1).to_a
    # E213 — one over the batch size is refused whole, with the way out
    return Result.refused(MESSAGES[:too_many]) if records.size > MAX_BATCH

    @kind.preload(records)
    build(records)
  end

  private

  def build(records)
    skipped = []
    verdicts = @kind.eligible(records)
    permitted = permission_memo
    open_ids = AgentOutboxMessage.where(entity_id: @user.entity_id, kind: @kind.key, record_type: @kind.record_type, record_id: records.map(&:id), open_slot: 1).pluck(:record_id).to_set

    to_draft = []
    records.each do |record|
      verdict = verdicts[record.id]
      # H202 — a paid remittance is not a reminder candidate; it is not reported as a skip
      next if verdict&.first == AgentOutboxKinds::PAID

      if verdict
        skipped << skip(record, verdict.first, verdict.last)
      elsif !permitted.call(record)
        skipped << skip(record, "not_permitted", "not permitted")
      elsif open_ids.include?(record.id)
        skipped << skip(record, "already_drafted", "already has a reminder waiting in the outbox")
      else
        to_draft << record
      end
    end

    return Result.new(ok: true, batch_ref: nil, drafted: [], skipped:, refusal: nil) if to_draft.empty?

    insert(to_draft, skipped)
  end

  # One policy answer per group of records that share it (the fund, for a remittance), so 50 records ask once
  def permission_memo
    memo = {}
    ->(record) { memo.fetch(@kind.permission_group(record)) { memo[@kind.permission_group(record)] = @kind.permitted?(@user, record) } }
  end

  def insert(to_draft, skipped)
    inputs = @kind.fingerprint_inputs(to_draft)
    recipients = @kind.recipient_ids(to_draft)
    drafted = []
    refusal = nil

    Audited.audit_class.as_user(@user) do
      ApplicationRecord.transaction do
        # The firm's settings row is the lock: two drafts cannot both pass the allowance (lld Transactions)
        EntitySetting.where(entity_id: @user.entity_id).lock.first
        left = AgentOutboxLimits.drafts_left(@user.entity)
        if to_draft.size > left
          refusal = limit_message(left)
          raise ActiveRecord::Rollback
        end

        batch_ref = next_batch_ref
        to_draft.each do |record|
          message = AgentOutboxMessage.new(attributes_for(record, batch_ref, recipients[record.id] || []))
          message.content_hash = AgentOutboxFingerprint.digest(message, inputs[record.id] || {})
          begin
            AgentOutboxMessage.transaction(requires_new: true) { message.save! }
            drafted << message
          rescue ActiveRecord::RecordNotUnique
            # A race with another draft of the same record: the unique open slot decided; report it, never raise
            skipped << skip(record, "already_drafted", "already has a reminder waiting in the outbox")
          end
        end
      end
    end

    return Result.refused(refusal) if refusal

    Result.new(ok: true, batch_ref: drafted.first&.batch_ref, drafted:, skipped:, refusal: nil)
  end

  def attributes_for(record, batch_ref, recipient_ids)
    # Associations are given as loaded objects, not ids: the required-association validation would otherwise read each one again, per draft
    { entity: @user.entity, kind: @kind.key, record: record, investor: @kind.investor_of(record), fund_id: @kind.fund_id(record),
      batch_ref:, status: "pending", open_slot: 1, note: @note, note_author: (@note ? "agent" : nil),
      quoted_figures: @kind.quoted_figures(record), recipient_user_ids: recipient_ids, source: @source,
      requested_by: @user, jarvis_session_id: @jarvis_session&.id, turn_seq: @turn_seq,
      expires_at: Time.current + AgentOutboxMessage::EXPIRES_AFTER }
  end

  def skip(record, reason, detail)
    { record_id: record.id, name: @kind.name_of(record), reason:, detail: }
  end

  # "OB-" + 4 base32 characters, unique per firm per day (retry on a collision)
  def next_batch_ref
    10.times do
      ref = "OB-#{SecureRandom.alphanumeric(8).upcase.delete('01OIL')[0, 4]}"
      next if ref.length < 7

      return ref unless AgentOutboxMessage.exists?(entity_id: @user.entity_id, batch_ref: ref, created_at: AgentOutboxLimits.day_start..)
    end
    "OB-#{SecureRandom.hex(2).upcase}"
  end

  # E214 / E215 — the firm's own number in the words
  def limit_message(left)
    limit = AgentOutboxLimits.draft_limit(@user.entity)
    left.zero? ? "Your firm has reached today's limit of #{limit} drafts." : "Your firm can draft #{left} more today."
  end
end
