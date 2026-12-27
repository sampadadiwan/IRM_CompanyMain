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

  QUICK_EXCLUDED_TOOLS = %w[search_code read_code find_definition list_code_dir].freeze

  attr_reader :run, :call_refs

  # The user's earlier Support Assistant answers are read as history: any email address in them is hidden, as in every lookup of a deep run
  # (GenericChatAgent#load_conversation_history)
  def self.history_text(text) = JarvisPrivateText.without_addresses(text)

  # @param run [JarvisDeepRun, nil]
  def initialize(support_agent:, target:, analyst:, channel: "web", run: nil)
    super(support_agent: support_agent, target: target, analyst: analyst, channel: channel)
    @run = run
    @call_refs = JarvisCallRefs.new(run) if run
  end

  def system_prompt
    [super, ANSWER_SHAPE, verdict_prompt].compact.join("\n\n")
  end

  # The page record, its history and the fast lookups of this turn, then the checklist, are read before the model is asked and sit in
  # its context as cited, fenced data (D38, D39). A failure here never stops the run: it goes on without them.
  def build_context
    [super, pre_reads[:text]].compact_blank.join("\n\n")
  end

  # @return [JarvisPlaybookRunner::Result, nil] the checklist that ran, for the verdict check
  def playbook_result = pre_reads[:playbook]

  # @return [Array<RubyLLM::Tool>] the Support Assistant's tools, each read citable
  def tools
    tools = call_refs ? super.map { |tool| call_refs.wrap(tool) } : super
    # D48, E374 — the quick profile (typed A / B with no voice) reads data and guides only: no code tools
    run&.profile == "quick" ? tools.reject { |tool| QUICK_EXCLUDED_TOOLS.include?(tool.name) } : tools
  end

  # @return [Integer] the firm's lookups per deep answer; the quick profile is held to ten
  def max_tool_iterations
    return JarvisDeepLimits::QUICK_LOOKUPS if run&.profile == "quick"

    # The pack and the checklist already used lookups of this answer's allowance (E353)
    [JarvisDeepLimits.for(support_agent.entity).lookups_per_run - pre_reads[:count], 0].max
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

  # A deep answer is read by its sections and spoken: no formula is put under it, only the words
  def formula_notices = nil

  def pre_reads
    @pre_reads ||= gather_pre_reads
  end

  def gather_pre_reads
    empty = { text: nil, playbook: nil, count: 0 }
    return empty unless run

    tools = McpToolBridge.tools_for(user: analyst, entity: support_agent.entity, recorder: read_recorder).index_by(&:name)
    on_step = lambda do |label|
      raise JarvisDeepRun::Cancelled if cancelled?

      progress << label unless progress.last == label
      @on_progress&.call(progress.dup)
    end
    pack = JarvisContextPack.build(run, tools: tools, call_refs: call_refs, recorder: read_recorder, on_step: on_step)
    checklist = JarvisPlaybookRunner.run(run, run.playbook, tools: tools, call_refs: call_refs, on_step: on_step)
    { text: [pack.text, checklist.text].compact.join("\n\n").presence, playbook: (checklist if checklist.ran?),
      count: pack.reads.size + checklist.reads.size }
  rescue JarvisDeepRun::Cancelled
    raise
  rescue StandardError => e
    Rails.logger.error("[JarvisSlowBrainProvider] pre-reads failed run=#{run&.id}: #{e.class}")
    empty
  end

  def verdict_prompt
    result = playbook_result
    return nil unless result

    "## Checklist verdict\nEnd your answer with one line: **Verdict:** <one of: #{result.verdicts.join(' | ')}> [cN], citing the checklist " \
      "lookup that shows it. If none fits, write Can't tell."
  end

  # A deep run only reads (X320)
  def template_fix_tool = []

  # A deep answer is read inside Jarvis, which draws its own charts from the lookups
  def kpi_chart_tool(_lookup_tools) = []

  def read_recorder
    @read_recorder ||= lambda do |tool:, summary:, outcome:, reason: nil|
      SupportAssistantRead.record_read!(read_context, tool: tool, summary: summary, outcome: outcome, reason: reason, call_ref: call_refs&.current)
    end
  end
end
