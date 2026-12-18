# frozen_string_literal: true

# The Agent Outbox allowances (add-jarvis-outbox D37): how many drafts a firm may make and how many sends a firm may approve in
# a day. Blank on the firm's entity setting = DEFAULT; 1..1000 otherwise (EntitySetting validates it); only CapHive super
# admins can change it (Admin::EntitiesController). A "day" starts at midnight in the app's time zone (E216).
module AgentOutboxLimits
  DEFAULT = 200
  RANGE = (1..1000)

  module_function

  def draft_limit(entity)
    entity.entity_setting&.outbox_drafts_per_day || DEFAULT
  end

  def send_limit(entity)
    entity.entity_setting&.outbox_sends_per_day || DEFAULT
  end

  # @return [Integer] E214–E216 — drafts the firm may still make today (never below 0)
  def drafts_left(entity)
    [draft_limit(entity) - AgentOutboxMessage.where(entity_id: entity.id).where(created_at: day_start..).count, 0].max
  end

  # @return [Integer] E264, E265 — sends the firm may still approve today. Counted when approved (at confirm), not when sent
  def sends_left(entity)
    [send_limit(entity) - AgentOutboxMessage.where(entity_id: entity.id).where(approved_at: day_start..).count, 0].max
  end

  def day_start
    Time.zone.now.beginning_of_day
  end
end
