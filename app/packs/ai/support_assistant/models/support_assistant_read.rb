# frozen_string_literal: true

# One lookup the Support Assistant made: which tool, a short summary of what it asked for, and the
# outcome — never file lines or data rows (E26). Append-only; kept 90 days.
#
# Alerts CapHive super users (bell only) when a read is flagged: a path trick (X18), a secret removed
# from an answer (X30), a user's tenth denied read in a day (E27, once), or a code copy refused at
# build (X25).
#
# @see openspec/changes/add-support-assistant/design.md (card ⑧ Read log and alerts)
class SupportAssistantRead < ApplicationRecord
  OUTCOMES = %w[ok denied error].freeze
  # E27 — denials in a day that raise one alert
  MANY_DENIALS = 10
  RETENTION = 90.days

  belongs_to :user
  belongs_to :entity
  belongs_to :agent_chat_session, optional: true
  belongs_to :agent_chat_message, optional: true

  validates :tool, :code_rev, presence: true
  validates :outcome, inclusion: { in: OUTCOMES }

  scope :flagged, -> { where(flagged: true) }

  after_create_commit :notify_flagged, if: :flagged?

  # Rows are written once and never changed (attach_to_message! uses update_all).
  def readonly?
    persisted?
  end

  # Records one tool call. Never raises: a read log failure must not stop the lookup (E29).
  #
  # @param context [Hash] :user, :entity, :session, :request_id, :code_rev
  # @param tool [String]
  # @param summary [String, nil]
  # @param outcome [String] ok / denied / error
  # @param reason [String, nil]
  # @param call_ref [String, nil] add-jarvis-slow-brain: "c3", the citation of this read within a deep run
  # @return [SupportAssistantRead, nil]
  def self.record_read!(context, tool:, summary:, outcome:, reason: nil, call_ref: nil)
    user = context[:user]
    # X18–X20 — path tricks are flagged and alerted; excluded/missing files are not (the model probes)
    flagged = reason.to_s == "blocked_path"
    read = create!(user: user, entity: context[:entity], agent_chat_session: context[:session],
                   request_id: context[:request_id], tool: tool.to_s.truncate(60),
                   argument_summary: summary.to_s.truncate(255).presence,
                   outcome: OUTCOMES.include?(outcome.to_s) ? outcome.to_s : "error",
                   reason: reason.to_s.truncate(60).presence, flagged: flagged,
                   code_rev: context[:code_rev].presence || "none", call_ref: call_ref)
    alert_many_denials(user, context) if read.outcome == "denied"
    read
  rescue StandardError => e
    # E29 — the tool still answers; the failure is logged
    Rails.logger.error("[SupportAssistantRead] could not record #{tool}: #{e.class}: #{e.message}")
    nil
  end

  # X30, X31 — a secret was removed from an answer: one flagged row, which alerts.
  def self.record_secret_in_answer!(context)
    record_flag!(context, tool: "answer_check", reason: "secret_in_answer")
  end

  # X25 — a code copy refused at build: one flagged row per super user's view, on the CapHive entity.
  #
  # @param rev [String]
  # @param detail [String] which files (never the values)
  def self.record_build_alert!(rev, detail)
    super_user = User.with_role(:super).first
    return Rails.logger.error("[SupportAssistantRead] build alert for #{rev} with no super user: #{detail}") unless super_user

    create!(user: super_user, entity_id: super_user.entity_id, tool: "build_code_copy", argument_summary: detail.truncate(255),
            outcome: "denied", reason: "build_scan_failed", flagged: true, code_rev: rev.to_s.truncate(64))
  rescue StandardError => e
    Rails.logger.error("[SupportAssistantRead] could not record the build alert for #{rev}: #{e.class}: #{e.message}")
    nil
  end

  # H17 — the turn's reads point at the answer they were made for.
  #
  # @return [Integer] rows linked
  def self.attach_to_message!(request_id, message_id)
    return 0 if request_id.blank?

    where(request_id: request_id, agent_chat_message_id: nil).update_all(agent_chat_message_id: message_id)
  end

  # E27 — the user's MANY_DENIALS-th denied read today raises one alert; the 11th does not.
  def self.alert_many_denials(user, context)
    # Real read denials only — the alert rows themselves are saved as denied too
    denials = where(user_id: user.id, outcome: "denied", reason: %w[blocked_path excluded_or_missing],
                    created_at: Time.zone.today.all_day).count
    record_flag!(context, tool: "many_denials", reason: "many_denials") if denials == MANY_DENIALS
  end

  def self.record_flag!(context, tool:, reason:)
    create!(user: context[:user], entity: context[:entity], agent_chat_session: context[:session],
            request_id: context[:request_id], tool: tool, outcome: "denied", reason: reason, flagged: true,
            code_rev: context[:code_rev].presence || "none")
  rescue StandardError => e
    Rails.logger.error("[SupportAssistantRead] could not record #{reason}: #{e.class}: #{e.message}")
    nil
  end

  private

  def notify_flagged
    SupportAssistantReadFlaggedNotifier.with(record: self, entity_id: entity_id).deliver(User.with_role(:super).to_a)
  end
end
