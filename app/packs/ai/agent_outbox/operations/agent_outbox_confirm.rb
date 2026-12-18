# frozen_string_literal: true

# Applies a CONFIRMED approval (add-jarvis-outbox D33, design card ⑦): the one place drafts move to `approved`. The person has
# already proved they meant this approval (ApprovalConfirmation); here the world is looked at once more, because minutes may have
# passed since they reviewed the drafts.
#
# One transaction, lock order approval -> entity setting -> drafts (by id), so two confirmations, a draft and an edit cannot cross:
#   1. the approval must still be `proposed` and unexpired (a second submit finds it used, X215);
#   2. the firm's send allowance for the day (E264, E265) - counted HERE, at the decision, never at send time;
#   3. every draft to send is re-checked: still open, still eligible (paid in full -> withdrawn, E266), the same fingerprint the
#      person saw (a changed figure, note, template or contact -> back to Pending with today's facts, E263, E267-E269) and the
#      approver may still send it (D31) and, under maker-checker, is not approving their own Jarvis draft;
#   4. held / discarded drafts are moved as asked;
#   5. the result is written onto the approval - sent, held, discarded and each skip with its reason (E275).
# Mail is queued AFTER the commit, one job per approved draft (never an email or a perform_later inside the transaction).
#
# @see openspec/changes/add-jarvis-outbox/lld.md (Transactions, Locking), business-rules.md H212 E263-E269 E275
class AgentOutboxConfirm
  Result = Struct.new(:ok, :refusal, :sent_ids, :held_ids, :discarded_ids, :skipped, :sentence, keyword_init: true) do
    def ok? = ok == true

    # What a voice session is told after a confirmation (Phase 6 relays it as text): plain facts, no ids to read out
    def for_model
      { "outcome" => ok? ? "confirmed" : "refused", "sent" => sent_ids.to_a.size, "held" => held_ids.to_a.size, "discarded" => discarded_ids.to_a.size,
        "not_sent" => skipped.to_a.map { |s| { "name" => s[:name], "reason" => s[:reason] } }, "said" => sentence || refusal }
    end
  end

  CHANGED = "it changed after you reviewed it"

  def self.call(**) = new(**).call

  # @param confirmation [ApprovalConfirmation::Result] what proved the approval (how, passkey)
  def initialize(approval:, user:, confirmation:, ip: nil, user_agent: nil)
    @approval = approval
    @user = user
    @confirmation = confirmation
    @ip = ip
    @user_agent = user_agent
    @skipped = []
    @approved_ids = []
  end

  def call
    outcome = nil
    Audited.audit_class.as_user(@user) do
      ApplicationRecord.transaction do
        @approval.lock!
        outcome = guard || run
      end
    end
    # After the commit: a job per approved draft. A job that is enqueued but cannot be saved never leaves a draft approved and unqueued:
    # the hourly upkeep re-enqueues any `approved` row older than ten minutes.
    @approved_ids.each { |id| AgentOutboxSendJob.perform_later(id) } if outcome&.ok?
    outcome
  end

  private

  def guard
    return refused(ApprovalConfirmation::USED) unless @approval.proposed?
    return refused(ApprovalConfirmation::EXPIRED) if @approval.expired?

    nil
  end

  def refused(sentence, status: nil)
    @approval.update!(status:) if status
    Result.new(ok: false, refusal: sentence, sent_ids: [], held_ids: [], discarded_ids: [], skipped: [])
  end

  def run
    EntitySetting.where(entity_id: @approval.entity_id).lock.first
    left = AgentOutboxLimits.sends_left(@user.entity)
    if @approval.send_ids.size > left
      sentence = if left.zero?
                   "Your firm has reached today's limit of #{AgentOutboxLimits.send_limit(@user.entity)} sends."
                 else
                   "Your firm can send #{left} more outbox message#{'s' unless left == 1} today. Select #{left} or fewer."
                 end
      @approval.update!(status: "refused", result: { "refused" => sentence })
      return Result.new(ok: false, refusal: sentence, sent_ids: [], held_ids: [], discarded_ids: [], skipped: [])
    end

    @messages = AgentOutboxMessage.where(entity_id: @approval.entity_id, id: @approval.all_ids).includes(:investor, :fund).order(:id).lock.index_by(&:id)
    held = apply_simple(@approval.hold_ids, "held")
    discarded = apply_simple(@approval.discard_ids, "discarded")
    apply_sends
    finish(held, discarded)
  end

  def apply_simple(ids, to)
    ids.filter_map do |id|
      message = @messages[id]
      next skip(message, "closed", "this draft is closed") if message.nil? || !message.open?

      message.transition!(to, by: @user)
      id
    end
  end

  def apply_sends
    messages = @approval.send_ids.filter_map { |id| @messages[id] }
    missing = @approval.send_ids - messages.map(&:id)
    missing.each { |_id| @skipped << { id: nil, name: "a draft", reason: "closed", detail: "this draft is closed" } }
    open, closed = messages.partition(&:open?)
    closed.each { |m| skip(m, "closed", "this draft is closed") }
    return if open.empty?

    hashes = AgentOutboxFingerprint.batch(open)
    permitter = AgentOutboxMessagePolicy::Permitter.new(@user)
    open.group_by(&:kind).each do |kind_key, group|
      kind = AgentOutboxKinds.fetch(kind_key)
      records = kind.record_class.where(id: group.map(&:record_id)).index_by(&:id)
      kind.preload(records.values)
      verdicts = kind.eligible(records.values)
      group.each { |message| decide(message, kind, records[message.record_id], verdicts[message.record_id], hashes[message.id], permitter) }
    end
  end

  def decide(message, kind, record, verdict, current_hash, permitter)
    approved_hash = @approval.send_items.to_h.fetch(message.id, nil)
    message.association(:record).target = record
    if record.nil? || verdict
      message.transition!("withdrawn", reason: verdict&.first || "gone", detail: (verdict&.last || "The record is gone").sub(/\A./, &:upcase))
      skip(message, verdict&.first || "gone", verdict&.last || "the record is gone")
    elsif !permitter.permitted?(message)
      skip(message, "not_permitted", "you can't send reminders for this #{kind.noun}")
    elsif AgentOutboxProposal.needs_second_approver?(message, @user)
      skip(message, "second_approver", AgentOutboxProposal::SECOND_APPROVER.downcase)
    elsif current_hash != approved_hash
      refresh(message, kind, record, current_hash)
    else
      message.transition!("approved", by: @user, approval_id: @approval.id)
      @approved_ids << message.id
    end
  end

  # E263 — the facts moved since the person looked: nothing is sent for it; it goes back to Pending with today's figures
  def refresh(message, kind, record, current_hash)
    figures = kind.quoted_figures(record)
    message.refresh!(quoted_figures: figures, recipient_user_ids: kind.recipient_ids([record])[record.id] || [], content_hash: current_hash,
                     detail: "Changed after you reviewed it")
    skip(message, "changed", CHANGED, figures:)
  end

  def skip(message, reason, detail, figures: nil)
    @skipped << { id: message&.id, name: message&.investor&.investor_name || "a draft", reason:, detail:, figures: }.compact
    nil
  end

  def finish(held, discarded)
    held = held.compact
    discarded = discarded.compact
    sentence = build_sentence(@approved_ids.size, held.size, discarded.size)
    result = { "sent" => @approved_ids, "held" => held, "discarded" => discarded, "skipped" => @skipped.map { |s| s.slice(:id, :name, :reason, :detail).stringify_keys },
               "said" => sentence }
    @approval.update!(status: "confirmed", confirmation_method: @confirmation.how, webauthn_credential_id: @confirmation.credential&.id,
                      confirmed_at: Time.current, ip: @ip, user_agent: @user_agent&.truncate(255), result:)
    @confirmation.credential&.used!(@confirmation.sign_count.to_i)
    Result.new(ok: true, sent_ids: @approved_ids, held_ids: held, discarded_ids: discarded, skipped: @skipped, sentence:)
  end

  # "5 reminders sent · 1 held." then one clause per kind of skip, with the way forward (E263, E266)
  def build_sentence(sent, held, discarded)
    parts = []
    parts << "#{sent} #{'reminder'.pluralize(sent)} sent" if sent.positive?
    parts << "Nothing was sent" if parts.empty? && (held + discarded).zero?
    parts << "#{held} held" if held.positive?
    parts << "#{discarded} discarded" if discarded.positive?
    head = "#{parts.join(' · ')}."
    changed, other = @skipped.partition { |s| s[:reason] == "changed" }
    tails = []
    unless changed.empty?
      names = changed.map { |s| "#{s[:name]}#{figure_clause(s)}" }.to_sentence
      tails << "#{changed.size} not sent because #{CHANGED}: #{names}. Review #{changed.one? ? 'it' : 'them'} again in the Outbox."
    end
    other.each { |s| tails << "#{s[:name]} not sent: #{s[:detail]}." }
    [head, *tails].join(" ")
  end

  def figure_clause(skip)
    outstanding = skip.dig(:figures, "outstanding")
    return "" unless outstanding

    money = Money.from_amount(BigDecimal(outstanding), skip.dig(:figures, "currency"))
    " (outstanding is now #{ApplicationController.helpers.money_to_currency(money, {})})"
  end
end
