# frozen_string_literal: true

# Represents a chat session between an analyst and a SupportAgent,
# scoped to a polymorphic chattable target (e.g. a Fund or the agent itself).
# Each session belongs to one analyst and holds many AgentChatMessages.
#
# @see AgentChatMessage
# @see GenericChatAgent

class AgentChatSession < ApplicationRecord
  belongs_to :support_agent
  belongs_to :analyst, class_name: 'User'
  belongs_to :chattable, polymorphic: true, optional: true

  has_many :agent_chat_messages, dependent: :destroy
  has_many :customer_support_escalations, dependent: :destroy

  STATUSES = %w[active escalated resolved].freeze
  CHANNELS = %w[web whatsapp].freeze
  # awaiting_fund_selection is no longer entered (the WhatsApp fund picker was removed); it stays valid so
  # sessions older releases left in it still save, and WhatsappChatDispatcher starts them over (W14).
  WA_STATES = %w[awaiting_agent_selection awaiting_fund_selection active].freeze

  validates :status, presence: true, inclusion: { in: STATUSES }
  validates :channel, presence: true, inclusion: { in: CHANNELS }
  validates :wa_state, inclusion: { in: WA_STATES }, allow_nil: true

  scope :active, -> { where(status: "active") }
  scope :escalated, -> { where(status: "escalated") }
  scope :for_whatsapp, -> { where(channel: "whatsapp") }
  # H49 — the conversations their user has not deleted. Deleting only marks one (soft_delete!): it leaves the
  # user's window, its link and its PDF, and stays for CapHive support with its messages and read log.
  scope :kept, -> { where(deleted_at: nil) }

  # H49 — marks the conversation deleted. Its messages stay: today's question count reads them (X70).
  def soft_delete!
    update!(deleted_at: Time.current)
  end

  def deleted?
    deleted_at.present?
  end

  # @return [Boolean]
  def escalated?
    status == "escalated"
  end

  # @return [Boolean]
  def resolved?
    status == "resolved"
  end

  # @return [Boolean]
  def active?
    status == "active"
  end

  validates :chattable_type, length: { maximum: 50 }, allow_blank: true
end
