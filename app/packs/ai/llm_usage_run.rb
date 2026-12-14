# Hands each call's usage (tokens, cost) to a block, so LlmService can save it with the client and the API key.
# RubyLLM 2.2 reports what a chat does to its "run" object; this replaced the 2.1 `chat.usage_recorder=` hook.
class LlmUsageRun < RubyLLM::Chat::Run
  def initialize(&recorder)
    super()
    @recorder = recorder
  end

  # Called by RubyLLM once for every billable request, retries included
  def record_usage(entry)
    @recorder.call(entry)
  end
end
