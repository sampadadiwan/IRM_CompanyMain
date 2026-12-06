# frozen_string_literal: true

# Represents a single message in an AgentChatSession.
#
# Roles (openspec/changes/whatsapp-assistant-trust, design D6):
#   user, assistant — a question and its answer; the only rows the model sees as history (model_history)
#   whatsapp_in     — a WhatsApp message that did not reach the assistant: a menu tap, a goodbye, a question
#                     still held for a menu choice (relabelled "user" once asked)
#   whatsapp_out    — anything else the WhatsApp bot sent: a menu, the welcome, a refusal, an apology
# The last two complete a WhatsApp transcript without passing a menu to the model as an answer (E8).
#
# @see AgentChatSession

class AgentChatMessage < ApplicationRecord
  belongs_to :agent_chat_session
  has_one :feedback, class_name: "AgentChatMessageFeedback", dependent: :destroy

  CHANNELS = %w[web whatsapp].freeze
  ROLES = %w[user assistant whatsapp_in whatsapp_out].freeze
  # E8 — what the model is given as earlier turns
  MODEL_HISTORY_ROLES = %w[user assistant].freeze

  validates :channel, presence: true, inclusion: { in: CHANNELS }

  scope :assistant_messages, -> { where(role: "assistant") }
  scope :model_history, -> { where(role: MODEL_HISTORY_ROLES) }
  # Assistant replies where guide search ran and found nothing, or nothing that matched
  # two-thirds of the search terms (GuideSearch::STRONG_MATCH_RATIO). Replies that never searched
  # the guides (guide_search_terms is nil) are not misses.
  scope :guide_misses, lambda {
    where(role: "assistant").where.not(guide_search_terms: nil)
                            .where("agent_chat_messages.guide_search_hit = ? OR agent_chat_messages.guide_search_strong_hit = ?", false, false)
  }

  # @return [AgentChatMessage, nil] the user message this assistant reply answered
  def preceding_user_message
    agent_chat_session.agent_chat_messages.where(role: "user").where(created_at: ..created_at).order(created_at: :desc, id: :desc).first
  end

  # @return [Boolean]
  def assistant?
    role == "assistant"
  end

  attribute :metadata, default: {}

  validates :role, length: { maximum: 20 }, inclusion: { in: ROLES }, allow_blank: true
end
