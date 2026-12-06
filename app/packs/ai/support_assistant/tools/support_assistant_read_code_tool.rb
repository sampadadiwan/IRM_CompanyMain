# frozen_string_literal: true

# read_code — numbered lines of one file in the code copy, at most 300 per call (E15).
class SupportAssistantReadCodeTool < SupportAssistantCodeTool
  MAX_LINES = 300

  description "Read lines of one CapHive source file, numbered. At most 300 lines per call: pass from and to " \
              "to read a part. Paths are relative to the app root, as search_code and find_definition return them."
  parameter :path, type: :string, description: "e.g. app/packs/funds/capital_commitments/models/capital_commitment.rb"
  parameter :from, type: :integer, description: "First line (default 1)", required: false
  parameter :to, type: :integer, description: "Last line (default from + 299)", required: false

  def name = "read_code"

  def execute(path:, from: nil, to: nil)
    summary = "path: #{path.to_s.truncate(200)}"
    return unavailable(summary) unless @guard

    # X18–X24 — the path rules, in order
    status, real = @guard.resolve(path)
    return blocked(summary) if status == :blocked
    return missing(summary) if status == :missing

    first = [from.to_i, 1].max
    last = to.present? ? to.to_i : first + MAX_LINES - 1
    truncated = last - first + 1 > MAX_LINES
    last = first + MAX_LINES - 1 if truncated
    record(summary, "ok")
    lines = File.foreach(real).with_index(1).filter_map { |line, number| "#{number}: #{line.chomp}" if number.between?(first, last) }
    text = lines.join("\n")
    # E15 — more than 300 asked: 300 given, and said
    truncated ? "#{text}\n(truncated at #{MAX_LINES} lines — read the next part with from: #{last + 1})" : text
  end
end
