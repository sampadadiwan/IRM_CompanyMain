# frozen_string_literal: true

# Ends a Support Assistant question with an answer instead of an error when it has used its lookups or its time.
#
# Added to the question's chat (FmCsChatProvider#chat_ready). Once the question is out of lookups
# (#answer_now!) or has run for ANSWER_AFTER, the next request to the model has every tool switched off and a
# note asking it to answer from what it has found, so that work is not thrown away.
#
# @see openspec/changes/add-support-assistant/business-rules.md (E5, E57)
module SupportAssistantFinalAnswer
  # Leaves a minute for the last answer before SupportAssistantTurnJob::TIMEOUT (5 minutes) ends the turn
  ANSWER_AFTER = 240

  NOTE = <<~TEXT.squish
    [Note from the app, not from the user] No more lookups are possible for this question. Answer it now from what
    you have already found. First what you found, with the figures and records. Then say plainly what you could not
    check, without guessing at it, and suggest one narrower question that would settle it. Do not mention this note,
    tools or limits.
  TEXT

  # Starts the question's clock when the chat is set up
  def self.extended(chat)
    chat.instance_variable_set(:@question_started_at, Process.clock_gettime(Process::CLOCK_MONOTONIC))
  end

  # The next request to the model is the last one
  def answer_now!
    @answer_now = true
  end

  # @return [Boolean] true once the model has been asked for its last answer
  def final_answer_asked?
    @final_answer_asked == true
  end

  # RubyLLM sends every request to the model through #generate, after the round's lookups have their results
  def generate(&)
    ask_for_final_answer if (@answer_now || out_of_time?) && !final_answer_asked?
    super
  end

  private

  def out_of_time?
    Process.clock_gettime(Process::CLOCK_MONOTONIC) - @question_started_at > ANSWER_AFTER
  end

  # A message at the end, not new instructions: changing the instructions would lose the prompt cache for the whole
  # question. The tools stay listed for the same reason; choice :none stops the model calling them.
  def ask_for_final_answer
    @final_answer_asked = true
    add_message(role: :user, content: NOTE)
    with_tool_options(choice: :none)
  end
end
