# frozen_string_literal: true

# Runs a checklist's lookups in order, before the model writes (add-jarvis-slow-brain D39, ⑤). Each step is a citable read made
# through the same McpToolBridge tools, as the same user, so a step the user may not call is not offered to them: it is skipped and
# listed as "skipped: not available to you" (never the reason, E351). A step whose record value is missing, or whose lookup comes back
# as an error, is skipped the same way and the rest still run.
module JarvisPlaybookRunner
  SKIPPED = "skipped: not available to you"
  HEADER = "## Checklist: %<label>s\nThese checks were run for you, in this order. Cite the one that shows your verdict."

  Result = Struct.new(:playbook, :record, :reads, :skipped, :text, keyword_init: true) do
    def ran? = record.present?
    def verdicts = playbook.verdicts
  end

  module_function

  # @param run [JarvisDeepRun]
  # @param name [String, nil] the checklist the router picked
  # @param tools [Hash{String => McpToolBridge::Tool}]
  # @param call_refs [JarvisCallRefs]
  # @param on_step [#call, nil] gets each step's label (progress card, cancel check)
  # @return [Result] `ran?` is false when there is no checklist or its record is not clear (E349, E350)
  # @raise [KeyError] for a name the file does not have (the boot check keeps the router and the file in step)
  def run(run, name, tools:, call_refs:, on_step: nil)
    return Result.new(reads: [], skipped: []) if name.blank?

    playbook = JarvisPlaybook.fetch(name)
    record = JarvisPlaybookRecord.resolve(run, playbook)
    return Result.new(playbook: playbook, reads: [], skipped: []) unless record

    entries = []
    skipped = []
    playbook.steps.each do |step|
      tool = tools[step.tool]
      args = tool && playbook.arguments_for(step, record)
      (skipped << step.label) && next unless args

      on_step&.call(step.label)
      entry = call_refs.read(tool, label: step.label, **args)
      entry.failed? ? skipped << step.label : entries << entry
    end
    Result.new(playbook: playbook, record: record, reads: entries, skipped: skipped, text: text_for(playbook, entries, skipped))
  end

  def text_for(playbook, entries, skipped)
    header = format(HEADER, label: playbook.label)
    header += "\n#{skipped.map { |label| "- #{label}: #{SKIPPED}" }.join("\n")}" if skipped.any?
    JarvisContextPack.fence(header, entries)
  end
end
