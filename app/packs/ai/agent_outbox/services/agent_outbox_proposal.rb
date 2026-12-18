# frozen_string_literal: true

# Turns "approve these" into a PROPOSAL the person must confirm (add-jarvis-outbox D29, design card ⑤). Nothing is sent, held or
# discarded here. It:
#   1. checks the selection (1-50 drafts, each open and visible to the user, none in two lists),
#   2. re-checks eligibility of every draft in one batched pass - one that no longer applies (paid in full, KYC submitted) is
#      WITHDRAWN now, by the system, and left out (H212's "Nair withdrawn"),
#   3. checks the user may send each one (E243: "You can't send reminders for Iyer Ventures.") and, where the firm has
#      maker-checker on, that a Jarvis draft is not the requester's own (owner decision: "Waiting for a second approver"),
#   4. supersedes the user's older open proposal (one live proposal per user: a stale tab cannot confirm an old selection),
#   5. writes the approval with its digest, nonce and challenge, valid for five minutes.
#
# @see openspec/changes/add-jarvis-outbox/lld.md (Algorithms > Digest and challenge), business-rules.md H212 E237-E243
class AgentOutboxProposal
  MAX_ITEMS = AgentOutboxDraft::MAX_BATCH
  SECOND_APPROVER = "Waiting for a second approver"

  Result = Struct.new(:approval, :withdrawn, :refusal, keyword_init: true) do
    def ok? = approval.present?
  end

  def self.call(**) = new(**).call

  # @param user [User]
  # @param source [String] "screen" or "jarvis"
  def initialize(user:, send_ids:, hold_ids: [], discard_ids: [], source: "screen", jarvis_session: nil, turn_seq: nil)
    @user = user
    @send_ids = Array(send_ids).map(&:to_i).uniq
    @hold_ids = Array(hold_ids).map(&:to_i).uniq
    @discard_ids = Array(discard_ids).map(&:to_i).uniq
    @source = source
    @jarvis_session = jarvis_session
    @turn_seq = turn_seq
  end

  def call
    ids = @send_ids + @hold_ids + @discard_ids
    return refuse("Select at least one draft.") if ids.empty?
    return refuse("Select #{MAX_ITEMS} or fewer.") if ids.size > MAX_ITEMS
    return refuse("A draft can't be in two lists.") if ids.uniq.size != ids.size

    gate = AgentOutboxMessagePolicy.new(@user, AgentOutboxMessage)
    return refuse(AgentOutboxMessagePolicy::NOT_AVAILABLE) unless gate.index?
    return refuse(AgentOutboxMessagePolicy::AS_ANOTHER_USER) unless AiSelfGpUser.allowed?(@user)

    messages = Pundit.policy_scope!(@user, AgentOutboxMessage).where(id: ids).includes(:investor, :fund).to_a
    return refuse("Some of these drafts are no longer available. Reload the Outbox.") if messages.size != ids.size

    closed = messages.find { |m| !m.open? }
    return refuse("#{closed.investor.investor_name}: this draft is closed. Reload the Outbox.") if closed

    withdrawn = withdraw_ineligible(messages.select { |m| @send_ids.include?(m.id) })
    sendable = messages.select { |m| @send_ids.include?(m.id) && withdrawn.none? { |w| w.id == m.id } }
    return refuse(withdrawn_sentence(withdrawn), withdrawn:) if sendable.empty? && @hold_ids.empty? && @discard_ids.empty?

    sentence = permission_refusal(sendable) || second_approver_refusal(sendable)
    return refuse(sentence, withdrawn:) if sentence

    create_approval(sendable, messages, withdrawn)
  end

  def self.maker_checker?(entity)
    entity.entity_setting&.approval_maker_checker == true
  end

  # Maker-checker applies to drafts an AI agent made on the user's request: the person who asked may not also be the one who approves
  def self.needs_second_approver?(message, user)
    maker_checker?(user.entity) && message.source == "jarvis" && message.requested_by_id == user.id
  end

  # One batched eligibility pass per kind; a draft that no longer applies is withdrawn by the system (not the user's decision). Public so the
  # Jarvis tools re-check a batch the same way before they describe or propose it (phase 6).
  # @param messages [Array<AgentOutboxMessage>] open drafts
  # @return [Array<AgentOutboxMessage>] the ones withdrawn
  def self.withdraw_ineligible(messages)
    out = []
    messages.group_by(&:kind).each do |kind_key, group|
      kind = AgentOutboxKinds.fetch(kind_key)
      records = kind.record_class.where(id: group.map(&:record_id)).to_a
      kind.preload(records)
      verdicts = kind.eligible(records)
      group.each do |message|
        verdict = verdicts[message.record_id]
        next unless verdict

        message.with_lock { message.transition!("withdrawn", reason: verdict.first, detail: verdict.last.sub(/\A./, &:upcase)) if message.open? }
        out << message
      end
    end
    out
  end

  private

  def refuse(sentence, withdrawn: [])
    Result.new(refusal: sentence, withdrawn:)
  end

  def withdraw_ineligible(send_messages) = self.class.withdraw_ineligible(send_messages)

  def withdrawn_sentence(withdrawn)
    "#{withdrawn.map { |m| m.investor.investor_name }.to_sentence} #{withdrawn.one? ? 'is' : 'are'} no longer eligible, so nothing is left to send."
  end

  # E243 — the first draft the user may not send names itself
  def permission_refusal(sendable)
    permitter = AgentOutboxMessagePolicy::Permitter.new(@user)
    records = sendable.group_by(&:kind).transform_values { |group| AgentOutboxKinds.fetch(group.first.kind).record_class.where(id: group.map(&:record_id)).index_by(&:id) }
    sendable.each { |m| m.association(:record).target = records[m.kind][m.record_id] }
    denied = sendable.reject { |m| permitter.permitted?(m) }
    return nil if denied.empty?

    "You can't send reminders for #{denied.map { |m| m.investor.investor_name }.to_sentence}."
  end

  # Owner decision: where maker-checker is on, a draft Jarvis made for this user must be approved by someone else
  def second_approver_refusal(sendable)
    return nil unless self.class.maker_checker?(@user.entity)

    mine = sendable.select { |m| self.class.needs_second_approver?(m, @user) }
    return nil if mine.empty?

    "#{SECOND_APPROVER}: #{mine.map { |m| m.investor.investor_name }.to_sentence}. A different person with send permission has to approve " \
      "#{mine.one? ? 'it' : 'them'} (your firm requires a second person to approve)."
  end

  def create_approval(sendable, messages, withdrawn)
    hashes = AgentOutboxFingerprint.batch(messages.reject { |m| withdrawn.include?(m) })
    pair = ->(ids) { messages.select { |m| ids.include?(m.id) && withdrawn.exclude?(m) }.map { |m| [m.id, hashes.fetch(m.id)] }.sort }
    send_items = sendable.map { |m| [m.id, hashes.fetch(m.id)] }.sort
    hold_items = pair.call(@hold_ids)
    discard_items = pair.call(@discard_ids)
    approval = nil

    ApplicationRecord.transaction do
      AgentOutboxApproval.where(user_id: @user.id, status: "proposed").lock.update_all(status: "superseded", updated_at: Time.current)
      nonce = SecureRandom.bytes(32)
      approval = AgentOutboxApproval.create!(
        entity_id: @user.entity_id, user: @user, status: "proposed", source: @source, jarvis_session_id: @jarvis_session&.id, turn_seq: @turn_seq,
        send_items:, hold_items:, discard_items:, digest: AgentOutboxApproval.digest_of(send_items, hold_items, discard_items), nonce:,
        challenge: "0" * 64, challenge_expires_at: Time.current + AgentOutboxApproval::TTL
      )
      # The challenge needs the row's own id, so it is written once the id exists
      approval.update_columns(challenge: approval.challenge_bytes.unpack1("H*"))
    end
    Result.new(approval:, withdrawn:)
  end
end
