# frozen_string_literal: true

# find_definition — where a class, module or method is defined, from the copy's symbols.json (H11).
class SupportAssistantFindDefinitionTool < SupportAssistantCodeTool
  MAX_RESULTS = 20

  description "Find where a class, module or method is defined in the CapHive source. Pass a name such as " \
              "'CapitalCommitment', 'closing_balance' or 'CapitalCommitment#closing_balance'. Returns up to 20 " \
              "'path:line (kind)' entries; then read_code to read it."
  parameter :name, type: :string, description: "Class, module or method name"

  def name = "find_definition"

  # The parameter is called name, so the tool's own name is read through the class above.
  def execute(**args)
    wanted = args[:name].to_s.strip
    summary = "name: #{wanted.truncate(100)}"
    return unavailable(summary) unless @guard

    entries = symbols.fetch(wanted, []).select { |entry| @guard.resolve(entry["path"]).first == :ok }
    record(summary, "ok")
    return "no definition found for #{wanted}" if entries.empty?

    entries.first(MAX_RESULTS).map { |entry| "#{entry['path']}:#{entry['line']} (#{entry['kind']})" }.join("\n")
  end

  private

  def symbols
    path = File.join(@guard.root, SupportAssistantSymbolIndex::FILE_NAME)
    File.exist?(path) ? JSON.parse(File.read(path)) : {}
  end
end
