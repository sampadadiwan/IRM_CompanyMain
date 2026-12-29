# frozen_string_literal: true

# Answers one Support Assistant question (the Customer Support chat) in the background.
#
# SupportAgentChatsController saved the question and a placeholder answer (metadata turn_status
# "queued"); this job claims the placeholder, re-checks the switches, pins the code version for the
# whole turn, runs GenericChatAgent (which fills the placeholder) and broadcasts the window on the
# conversation's stream. Same shape as SupportConsoleTurnJob.
#
# @see openspec/changes/add-support-assistant/design.md (card ③ Investigation)
class SupportAssistantTurnJob < ApplicationJob
  queue_as :default
  # A retried turn would ask the LLM again: double-billed on the firm's key and answered twice.
  sidekiq_options retry: 0
  discard_on ActiveRecord::RecordNotFound

  # E6 — a whole turn's limit (proposal Validation Rules)
  TIMEOUT = 300.seconds

  NO_LONGER_AVAILABLE = "This assistant is no longer available."
  TIMED_OUT = "The request timed out. Please try again or refine your query."
  CRASHED = "Something went wrong while answering. Please try again."

  # @param assistant_message_id [Integer] the placeholder answer
  def perform(assistant_message_id)
    @message = AgentChatMessage.find(assistant_message_id)
    @session = @message.agent_chat_session
    @question = question_message

    # E2 — duplicate delivery: only a queued turn may start
    return unless claim_turn

    # X10 — a switch may have gone off since the question was asked: no LLM call
    return finish_failed(NO_LONGER_AVAILABLE) unless allowed?

    run_turn
    broadcast_window
  rescue Timeout::Error
    # E6 — "Not answered", and the question goes back in the box
    Rails.logger.error("[SupportAssistantTurnJob] turn #{assistant_message_id} timed out after #{TIMEOUT.inspect}")
    finish_failed(TIMED_OUT, composer_value: @question&.content)
  rescue StandardError => e
    # X55 — any other crash (the chat could not be set up, a save or a broadcast failed): the turn is closed
    # now, not 10–20 minutes later by the housekeeping sweep, then the error is raised again so it is
    # reported (and a missing placeholder is still discarded by discard_on)
    close_crashed_turn(e)
    raise
  end

  # The whole window, as SupportAgentChatsController renders it after a question: the answer, the
  # follow-ups and the box (enabled again; holding the question after a failure). Also used by the
  # housekeeping job when it closes an interrupted turn.
  #
  # @param session [AgentChatSession]
  # @param composer_value [String, nil] text to put back in the question box
  def self.broadcast_window(session, composer_value: nil)
    agent = session.support_agent
    chattable = session.chattable
    # The chip the question was asked with, as it was (on or off)
    asked = session.agent_chat_messages.where(role: "user").order(:id).last&.metadata.to_h["page_ref"]
    Turbo::StreamsChannel.broadcast_replace_to(
      [session, :support_assistant],
      target: ApplicationController.helpers.agent_chat_frame_id(agent),
      partial: "support_agents/chat_window",
      locals: { support_agent: agent, chattable: chattable, session: session.reload,
                sessions: AgentChatSession.where(chattable: chattable, support_agent: agent, analyst_id: session.analyst_id,
                                                 support_user_id: session.support_user_id),
                composer_value:, page_ref: SupportAssistantPageRef.from_h(asked), include_page: asked.to_h.fetch("included", true) }
    )
  end

  private

  # Runs the engine on the saved question; GenericChatAgent turns the placeholder into the answer.
  def run_turn
    Timeout.timeout(self.class::TIMEOUT) do
      GenericChatAgent.call(
        support_agent_id: @session.support_agent_id,
        target: @session.chattable,
        user_message: @question.content,
        analyst_id: @session.analyst_id,
        channel: "web",
        assistant_message: @message,
        question_message: @question,
        # E3 — the code version is read once here; the whole turn reads that copy
        code_rev: SupportAssistantCodeCopy.current_rev,
        request_id: @message.metadata.to_h["request_id"],
        # H35 — the page the question was asked from, when its chip was left on (E46: off, nothing sent)
        page_ref: question_page_ref(included_only: true),
        # H51, X77 — the question's model, checked again now (a firm's key may have gone since); else the agent's
        model: SupportAssistantModelChoice.new(@session.support_agent).allowed(@question.metadata.to_h["model"]),
        on_progress: ->(labels) { broadcast_progress(labels) }
      )
    end
    @message.reload
    # H17 — the turn's reads point at the answer they were made for
    SupportAssistantRead.attach_to_message!(@message.metadata.to_h["request_id"], @message.id)
    # E7 — an LLM failure leaves the question in the box to try again
    @composer_value = @question.content if @message.metadata.to_h["turn_status"] == "failed"
  end

  # The user's question this placeholder answers: the last question saved before it.
  #
  # @return [AgentChatMessage, nil]
  def question_message
    @session.agent_chat_messages.where(role: "user").where(id: ...@message.id).order(:id).last
  end

  # @param included_only [Boolean] nil when the user left the chip off
  # @return [SupportAssistantPageRef, nil] the page saved on the question (checked as the user when asked)
  def question_page_ref(included_only:)
    saved = @question.metadata.to_h["page_ref"]
    return nil if saved.nil? || (included_only && !saved["included"])

    SupportAssistantPageRef.from_h(saved)
  end

  # Moves the placeholder from queued to running under its lock.
  #
  # @return [Boolean] whether this job owns the turn
  def claim_turn
    @message.with_lock do
      next false unless @message.metadata.to_h["turn_status"] == "queued" && @question

      # started_at: the housekeeping job ages a running turn from here, not from when it was queued
      @message.update!(metadata: @message.metadata.to_h.merge("turn_status" => "running", "started_at" => Time.current.iso8601))
      true
    end
  end

  # X10 — the same rule the window and the question obeyed, asked again now.
  def allowed?
    user = @session.analyst
    # "Login as" lives in the web session, not on the user: the conversation remembers it
    user.support_user_id = @session.support_user_id if user
    user.present? && SupportAgentPolicy.new(user, @session.support_agent).support_assistant?
  end

  # Ends the turn as "Not answered" with the reason.
  def finish_failed(reason, composer_value: nil)
    @message.reload.update!(content: reason, metadata: @message.metadata.to_h.merge("turn_status" => "failed"))
    @composer_value = composer_value
    broadcast_window
  end

  # X55 — after a crash: "Not answered" with the question back in the box, but only for a turn this job
  # claimed and left running. A queued turn (the crash came before the claim) is the sweep's; a finished
  # answer (the crash came after it was saved) is kept as it is.
  #
  # @param error [StandardError]
  def close_crashed_turn(error)
    Rails.logger.error("[SupportAssistantTurnJob] turn #{@message&.id} crashed: #{error.class}: #{error.message}")
    # The placeholder was never found (RecordNotFound): nothing to close
    return unless @message
    return unless @message.reload.metadata.to_h["turn_status"] == "running"

    finish_failed(CRASHED, composer_value: @question&.content)
  rescue StandardError => e
    # Closing must not hide the original error; the sweep closes the turn later
    Rails.logger.error("[SupportAssistantTurnJob] could not close crashed turn #{@message&.id}: #{e.class}: #{e.message}")
  end

  # The progress labels so far, on the pending answer only (the window stays as it is).
  def broadcast_progress(labels)
    @message.update_columns(metadata: @message.metadata.to_h.merge("progress" => labels))
    Turbo::StreamsChannel.broadcast_replace_to(
      [@session, :support_assistant],
      target: ActionView::RecordIdentifier.dom_id(@message),
      partial: "ai_chat/answer",
      locals: { item: AiChatItem.from_agent_chat_message(@message), mode: :rich, support_assistant: true }
    )
  end

  def broadcast_window
    self.class.broadcast_window(@session, composer_value: @composer_value)
  end
end
