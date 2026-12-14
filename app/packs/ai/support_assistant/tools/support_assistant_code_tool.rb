# frozen_string_literal: true

# Base of the Support Assistant's four read-only code tools. Each reads only the copy the turn is
# pinned to (SupportAssistantPathGuard), never the live app, and records every call in the read log
# without contents.
#
# @see openspec/changes/add-support-assistant/design.md (card ⑤ Code tools)
class SupportAssistantCodeTool < RubyLLM::Tool
  NOT_AVAILABLE = "The code is not available right now. Answer from the data and the user guides."
  NOT_FOUND = "not found"
  NOT_ALLOWED = "path not allowed"

  # @param guard [SupportAssistantPathGuard, nil] nil when there is no copy on this box (E12)
  # @param recorder [#call, nil] the read log (tool:, summary:, outcome:, reason:)
  def initialize(guard:, recorder: nil)
    super()
    @guard = guard
    @recorder = recorder
  end

  # The four tools, ready for a turn.
  #
  # @param guard [SupportAssistantPathGuard, nil]
  # @param recorder [#call, nil]
  # @return [Array<SupportAssistantCodeTool>]
  def self.all(guard:, recorder: nil)
    [SupportAssistantSearchCodeTool, SupportAssistantReadCodeTool, SupportAssistantFindDefinitionTool,
     SupportAssistantListCodeDirTool].map { |klass| klass.new(guard:, recorder:) }
  end

  private

  # E12 — no copy: say so, and log it
  def unavailable(summary)
    record(summary, "error", "no_code_copy")
    NOT_AVAILABLE
  end

  # X18–X20 — a path trick: refused and flagged
  def blocked(summary)
    record(summary, "denied", "blocked_path")
    NOT_ALLOWED
  end

  # X22–X24 — excluded and absent read the same
  def missing(summary)
    record(summary, "denied", "excluded_or_missing")
    NOT_FOUND
  end

  def record(summary, outcome, reason = nil)
    @recorder&.call(tool: name, summary: summary.to_s.truncate(255), outcome: outcome, reason: reason)
  end
end
