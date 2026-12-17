# frozen_string_literal: true

# Handles escalation from the Customer Support Agent to the human CS team.
# Creates an escalation record, locks the session, and notifies CS via email.
#
# @see EscalateToHumanTool
# @see CustomerSupportEscalation
class CustomerSupportEscalationService
  # @param session [AgentChatSession]
  # @param user [User]
  # @param entity [Entity]
  # @param reason [String]
  # @param summary [String]
  def self.escalate!(session:, user:, entity:, reason:, summary:)
    # S-5 (L2) — the model wrote the summary and it is mailed to CapHive support: secret values go (this firm's own
    # keys and key shapes), nothing else, so support still sees the code paths and identifiers it needs
    summary = remove_secrets(summary, session:, user:, entity:)

    escalation = CustomerSupportEscalation.create!(
      agent_chat_session: session,
      user: user,
      entity: entity,
      reason: reason,
      summary: summary
    )

    session.update!(status: "escalated")

    CustomerSupportEscalationMailer.with(escalation_id: escalation.id).escalation_created.deliver_later

    escalation
  end

  # S-5 — the summary without secret values; super users are alerted as for an answer when one was removed.
  #
  # @return [String, nil]
  def self.remove_secrets(summary, session:, user:, entity:)
    return summary if summary.blank?

    # The firm's encrypted settings (EntitySetting.encrypted_attributes: LLM keys, WhatsApp token, Digio secret)
    setting = entity&.entity_setting
    values = setting ? EntitySetting.encrypted_attributes.filter_map { |attribute| decrypted_setting(setting, attribute) } : []
    context = { user:, entity:, session:, request_id: nil, code_rev: SupportAssistantCodeCopy.current_rev }
    SupportAssistantAnswerFilter.new(secrets: values, on_secret: -> { SupportAssistantRead.record_secret_in_answer!(context) })
                                .remove_secrets_only(summary)
  end
  private_class_method :remove_secrets

  # Review finding 8 — one attribute that cannot be decrypted (a rotated key) is logged and skipped; it must not stop
  # the escalation, and the other attributes' values are still removed from the summary.
  #
  # @return [String, nil]
  def self.decrypted_setting(setting, attribute)
    setting.public_send(attribute)
  rescue StandardError => e
    Rails.logger.error("[CustomerSupportEscalationService] #{attribute} not readable, skipped: #{e.class}")
    nil
  end
  private_class_method :decrypted_setting
end
