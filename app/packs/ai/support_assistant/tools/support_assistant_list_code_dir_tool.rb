# frozen_string_literal: true

# list_code_dir — the entries of one folder in the code copy (H12), folders ending in "/".
class SupportAssistantListCodeDirTool < SupportAssistantCodeTool
  MAX_ENTRIES = 200

  description "List the files and folders in one folder of the CapHive source (folders end in '/'). " \
              "Empty path lists the top level, e.g. app/packs/funds."
  parameter :path, type: :string, description: "Folder relative to the app root; empty for the top level", required: false

  def name = "list_code_dir"

  def execute(path: nil)
    summary = "path: #{path.to_s.truncate(200)}"
    return unavailable(summary) unless @guard

    status, dir = @guard.resolve_dir(path)
    return blocked(summary) if status == :blocked
    return missing(summary) if status == :missing

    entries = Dir.children(dir).sort.filter_map { |child| entry(dir, child) }
    record(summary, "ok")
    return "(empty folder)" if entries.empty?

    entries.first(MAX_ENTRIES).join("\n") + (entries.size > MAX_ENTRIES ? "\n(more entries not shown)" : "")
  end

  private

  def entry(dir, child)
    full = File.join(dir, child)
    return nil if File.symlink?(full)
    return "#{child}/" if File.directory?(full)

    child if @guard.readable_file?(full)
  end
end
