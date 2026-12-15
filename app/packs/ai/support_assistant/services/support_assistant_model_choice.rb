# frozen_string_literal: true

# H51 — which model answers a Support Assistant question: the user picks one of the models their firm is set up
# for (a provider whose API key is on the firm's settings: EntitySetting#available_llm_models), else the agent's
# own model. X77 — a model the firm is not set up for is never used, whatever the request said: it is checked
# when the question is saved and again when its answer runs (a key may have been removed in between).
#
# @see openspec/changes/add-support-assistant/business-rules.md (H51, X77)
class SupportAssistantModelChoice
  # The picker's first choice when the firm is set up for it: the model the exams found best (fast, and as
  # accurate as the bigger Gemini models on allocation questions)
  DEFAULT_MODEL = "gemini-3.8-flash"

  # @param agent [SupportAgent] the firm's Support Assistant
  def initialize(agent)
    @agent = agent
  end

  # The picker's options: [["Google Gemini", [["Gemini 3.8 Flash", "gemini-3.8-flash"], …]], …]
  #
  # @return [Array<Array>]
  def options
    @options ||= @agent.entity&.entity_setting&.available_llm_models || []
  end

  # @param requested [String, nil] a model id from the window
  # @return [String, nil] that id when the firm is set up for it
  def allowed(requested)
    requested = requested.to_s
    requested if requested.present? && labels.key?(requested)
  end

  # The picker's selection: the model this conversation's last question used, else Gemini 3.8 Flash when the firm
  # is set up for it, else the agent's own
  #
  # @param session [AgentChatSession, nil]
  # @return [String, nil]
  def current(session)
    last = session&.agent_chat_messages&.where(role: "user")&.order(id: :desc)&.limit(1)&.pick(:metadata).to_h["model"]
    allowed(last) || allowed(DEFAULT_MODEL) || @agent.chat_model
  end

  # @param model [String] a model id
  # @return [String] its name in the picker ("Gemini 3.8 Flash"), else the id itself
  def label(model)
    labels[model.to_s] || model.to_s
  end

  private

  # { "gemini-3.8-flash" => "Gemini 3.8 Flash", … } over the firm's providers
  def labels
    @labels ||= options.flat_map { |_provider, models| models.map { |name, id| [id, name] } }.to_h
  end
end
