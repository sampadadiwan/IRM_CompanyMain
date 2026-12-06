# frozen_string_literal: true

# search_code — finds text in the code copy: up to 50 hits as "path:line: text".
#
# Literal by default (spike 0.2: an unbalanced "(" in a pattern silently found nothing); regex: true
# for a Ruby regular expression, bounded by Regexp timeout (E19) and refused when invalid (E41).
class SupportAssistantSearchCodeTool < SupportAssistantCodeTool
  MAX_HITS = 50
  MAX_LINE = 200
  REGEX_TIMEOUT = 1.0
  TIME_BUDGET = 3.0
  NOTES = {
    more: "\n(more results not shown — narrow the query or use path_prefix)",
    timeout: "\n(search stopped early, it took too long — narrow the query or use path_prefix)"
  }.freeze

  description "Search the CapHive application source code for text. Returns up to 50 matches as " \
              "'path:line: text'. Use it to find where a value or screen label is worked out, then read_code " \
              "to read the lines around a match. Literal text by default; set regex to true for a regular expression."
  parameter :query, type: :string, description: "Text to find, e.g. 'closing_balance' or 'Allocation run'"
  parameter :path_prefix, type: :string, description: "Optional folder to search within, e.g. app/packs/funds", required: false
  parameter :regex, type: :boolean, description: "Treat query as a regular expression (default false)", required: false

  def name = "search_code"

  def execute(query:, path_prefix: nil, regex: false)
    summary = "query: #{query.to_s.truncate(100)}#{", path_prefix: #{path_prefix.to_s.truncate(100)}" if path_prefix.present?}"
    return unavailable(summary) unless @guard

    # E17 — only under the folder asked for; the same path rules as a read
    status, dir = @guard.resolve_dir(path_prefix)
    return blocked(summary) if status == :blocked
    return missing(summary) if status == :missing

    # E41 — an invalid pattern is said, not mistaken for "no matches"
    matcher, invalid = build_matcher(query, regex)
    if invalid
      record(summary, "error", "invalid_pattern")
      return "invalid pattern: #{invalid.truncate(150)}"
    end

    hits, stopped = search(dir, matcher)
    if stopped == :timeout && hits.empty?
      # E19 — a pattern that backtracks forever stops here; the turn goes on
      record(summary, "error", "search_timeout")
      return "search took too long — use a simpler pattern"
    end

    record(summary, "ok")
    return "no matches" if hits.empty?

    # E16 — 50 hits, then a note; a search that ran out of time keeps what it found
    hits.join("\n") + NOTES.fetch(stopped, "")
  end

  private

  # Literal by default; a regex gets a 1 s match timeout (X22)
  # @return [Array(Regexp, nil), Array(nil, String)] the matcher, or the pattern's error
  def build_matcher(query, regex)
    [regex ? Regexp.new(query.to_s, timeout: REGEX_TIMEOUT) : Regexp.new(Regexp.escape(query.to_s)), nil]
  rescue RegexpError => e
    [nil, e.message]
  end

  # @return [Array(Array<String>, Symbol, nil)] the hits, and why the search stopped early:
  #   :more (over MAX_HITS), :timeout (TIME_BUDGET spent, or one line hit the regex timeout), or nil
  def search(dir, matcher)
    hits = []
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + TIME_BUDGET
    files(dir).each do |path|
      File.foreach(path).with_index(1) do |line, number|
        # The budget is checked on every line: one big file cannot run past it
        return [hits, :timeout] if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        next unless line.valid_encoding? && line.match?(matcher)
        return [hits, :more] if hits.size == MAX_HITS

        # E18 — a long line is cut to 200 characters
        hits << "#{@guard.relative(path)}:#{number}: #{line.strip.truncate(MAX_LINE)}"
      end
    end
    [hits, nil]
  rescue Regexp::TimeoutError
    [hits, :timeout]
  end

  def files(dir)
    Dir.glob(File.join(dir, "**/*")).select { |path| @guard.readable_file?(path) }
  end
end
