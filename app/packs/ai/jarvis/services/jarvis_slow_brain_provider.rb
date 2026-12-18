# frozen_string_literal: true

# The Support Assistant's chat provider with the changes a Jarvis deep run needs (add-jarvis-slow-brain D34, ⑥). A subclass, so the
# engine's guards (code copy, path guard, answer check, read log, access reply, final-answer-at-limit) are the ones the Support
# Assistant already has:
#
#   tools           every read is citable ([c3]), and the template fix tool is left out (a deep run reads, it never writes: X320)
#   system_prompt   + the answer shape (D42): the layout, then Spoken, Key points and Key figures with the call refs
#   max_tool_iterations the firm's lookups per deep answer (quick profile: 10)
#   on_tool_call    checks the Cancel flag between steps, then records the step for the progress card
#   chat_ready      marks the model call as started (it counts against the limit from here) and sets the Claude-only options
#   message_metadata + via: jarvis and the run, so the Support Assistant window shows the answer too (D47)
class JarvisSlowBrainProvider < FmCsChatProvider
  ANSWER_SHAPE = <<~PROMPT
    ## Answer shape for a deep answer
    Every lookup result reaches you as "[cN] tool name → result". Cite those references, never a number you made up.
    After the answer's layout, end with exactly these sections:
    ## Spoken
    At most three short sentences written to be said aloud, with at most two figures, each a key figure below.
    ## Key points
    Three or four bullets. End each with the references that support it, like [c2, c5].
    Write each key figure in the Key figures section as "- **Label:** value [cN]", with the value copied from that result.
  PROMPT

  attr_reader :run, :call_refs

  # @param run [JarvisDeepRun, nil]
  def initialize(support_agent:, target:, analyst:, channel: "web", run: nil)
    super(support_agent: support_agent, target: target, analyst: analyst, channel: channel)
    @run = run
    @call_refs = JarvisCallRefs.new(run) if run
  end

  def system_prompt
    "#{super}\n\n#{ANSWER_SHAPE}"
  end

  # @return [Array<RubyLLM::Tool>] the Support Assistant's tools, each read citable
  def tools
    call_refs ? super.map { |tool| call_refs.wrap(tool) } : super
  end

  # @return [Integer] the firm's lookups per deep answer; the quick profile is held to ten
  def max_tool_iterations
    return JarvisDeepLimits::QUICK_LOOKUPS if run&.profile == "quick"

    JarvisDeepLimits.for(support_agent.entity).lookups_per_run
  end

  # The step is recorded only when it is allowed to run: a cancelled run takes no further step (E: cancel between steps)
  def on_tool_call(tool_call)
    raise JarvisDeepRun::Cancelled if cancelled?

    super
  end

  # @return [Boolean] the user asked for this run to stop (the Cancel button, or "stop" by voice)
  def cancelled?
    return false unless run

    @cancelled ||= run.cancel_requested?
  end

  # Runs just before the model is asked: from here the run cost the firm money
  def chat_ready(chat)
    super
    raise JarvisDeepRun::Cancelled if cancelled?

    run&.update_columns(model_started_at: Time.current)
    apply_model_settings(chat)
  end

  # Claude-only settings (D35): high effort, adaptive thinking where the model has it, never a temperature. A Gemini or OpenAI model
  # keeps its provider defaults.
  def apply_model_settings(chat)
    return unless run && JarvisSlowBrainModel.anthropic?(run.model) && chat.respond_to?(:with_thinking)

    chat.with_thinking(effort: JarvisSlowBrainModel.anthropic_settings.fetch(:effort).to_sym)
  end

  # @return [Boolean] the model ended on a refusal or a content filter: the run moves to the next model once (E332, X311)
  def declined?
    last = @chat&.messages.to_a.last
    last.respond_to?(:finish_reason) && %i[refusal content_filter].include?(last.finish_reason&.to_sym)
  end

  def message_metadata
    super.merge("via" => "jarvis", "jarvis_deep_run_id" => run&.id).compact
  end

  private

  # A deep run only reads (X320)
  def template_fix_tool = []

  def read_recorder
    @read_recorder ||= lambda do |tool:, summary:, outcome:, reason: nil|
      SupportAssistantRead.record_read!(read_context, tool: tool, summary: summary, outcome: outcome, reason: reason, call_ref: call_refs&.current)
    end
  end
end
