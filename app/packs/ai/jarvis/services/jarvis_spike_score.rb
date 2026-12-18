# frozen_string_literal: true

require "csv"

# `rake jarvis:score SESSION_IDS=1,2,3` (task 5.2, H8, E16): grades the recorded turns of the spike run against the fixed
# 30-question set (config/jarvis_spike_questions.yml). Reads stored JarvisTurn and JarvisLookup rows only: no model is called, so the
# score cannot change between runs.
#
# Matching a turn to a question: the words the turn HEARD against the question's words (Dice coefficient >= MATCH_THRESHOLD), best
# pairs first, each turn and question used once. A question with no matching turn is "not asked" and counts as a miss (E16).
# A lookup is right when it used the expected tool, succeeded, and its recorded arguments contain every expected filter word.
# An amount question is also right only if its headline figure is among the lookup's figures (+-1%).
# "Spoken figure = lookup figure" is a miss on a mismatch, and also when the question has a headline figure and the turn spoke none.
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (Phase 5 build decisions)
class JarvisSpikeScore
  QUESTIONS_FILE = Rails.root.join("app/packs/ai/jarvis/config/jarvis_spike_questions.yml")
  MATCH_THRESHOLD = 0.5
  FIGURE_TOLERANCE = 0.01

  Row = Struct.new(:question, :turn, :lookups, :asked, :lookup_ok, :figure_ok, :spoken_ok, keyword_init: true)
  Total = Struct.new(:label, :hits, :of, :target, keyword_init: true) do
    def met? = target.nil? || hits >= target
  end
  Result = Struct.new(:rows, :totals, :median_first_word_ms, :slowest_first_word_ms, :csv_path, :report, keyword_init: true)

  # @param session_ids [Array<Integer>]
  # @return [Result]
  def self.call(session_ids:, csv_dir: Rails.root.join("tmp"))
    new(session_ids, csv_dir).call
  end

  def initialize(session_ids, csv_dir)
    @session_ids = Array(session_ids).map(&:to_i).uniq
    @csv_dir = csv_dir
    @spec = YAML.load_file(QUESTIONS_FILE)
  end

  def call
    raise ArgumentError, "no session ids given" if @session_ids.empty?

    turns = JarvisTurn.where(jarvis_session_id: @session_ids)
                      .select(:id, :jarvis_session_id, :turn_seq, :heard_text, :spoken_text, :first_word_ms, :total_ms, :figure_check).to_a
    lookups = lookups_by_turn
    matched = match(turns)
    rows = @spec["questions"].map { |question| row(question, matched[question["id"]], lookups) }
    firsts = rows.filter_map { |row| row.turn&.first_word_ms }.sort
    result = Result.new(rows: rows, totals: totals(rows), median_first_word_ms: median(firsts), slowest_first_word_ms: firsts.last)
    result.csv_path = write_csv(result)
    result.report = report(result)
    result
  end

  private

  # One query for every lookup of the sessions, keyed by [session, turn] (no query per turn)
  def lookups_by_turn
    JarvisLookup.where(jarvis_session_id: @session_ids)
                .select(:jarvis_session_id, :turn_seq, :tool_name, :args_summary, :outcome, :figures).group_by { |l| [l.jarvis_session_id, l.turn_seq] }
  end

  def words(text)
    text.to_s.downcase.scan(/[\p{L}\p{M}\p{N}]+/).uniq
  end

  def dice(left, right)
    return 0.0 if left.empty? || right.empty?

    2.0 * (left & right).size / (left.size + right.size)
  end

  # @return [Hash{Integer => JarvisTurn}] question id => the turn that answered it
  def match(turns)
    heard = turns.index_with { |turn| words(turn.heard_text) }
    pairs = @spec["questions"].flat_map do |question|
      asked = words(question["text"])
      turns.map { |turn| [dice(asked, heard[turn]), question["id"], turn] }
    end
    taken_questions = {}
    taken_turns = {}
    pairs.select { |score, *| score >= MATCH_THRESHOLD }.sort_by { |score, id, turn| [-score, id, turn.id] }.each do |_score, id, turn|
      next if taken_questions[id] || taken_turns[turn.id]

      taken_questions[id] = turn
      taken_turns[turn.id] = true
    end
    taken_questions
  end

  def row(question, turn, lookups)
    return Row.new(question: question, asked: false, lookups: [], lookup_ok: false, figure_ok: false, spoken_ok: false) unless turn

    own = lookups[[turn.jarvis_session_id, turn.turn_seq]] || []
    right = own.any? { |lookup| right_lookup?(question, lookup) }
    Row.new(question: question, turn: turn, lookups: own, asked: true, lookup_ok: right,
            figure_ok: right && figure_found?(question, own), spoken_ok: spoken_ok?(question, turn))
  end

  # E16/H8: a spoken figure that differs from the lookup is a miss; so is saying no figure at all when the question has a headline
  # figure to say. Only a question without one (a list answer) may pass with "none".
  def spoken_ok?(question, turn)
    return false if turn.figure_check == "mismatch"

    question["figure"].nil? || turn.figure_check == "ok"
  end

  def right_lookup?(question, lookup)
    lookup.outcome == "ok" && lookup.tool_name == question["tool"] &&
      question["filters"].all? { |word| lookup.args_summary.to_s.downcase.include?(word.to_s.downcase) }
  end

  def figure_found?(question, lookups)
    wanted = question["figure"]
    return true if wanted.nil?

    lookups.any? { |lookup| Array(lookup.figures).any? { |figure| (figure.to_f - wanted).abs <= wanted * FIGURE_TOLERANCE } }
  end

  def totals(rows)
    target = @spec["targets"]
    names = rows.select { |row| row.question["group"] == "names" }
    amounts = rows.select { |row| row.question["group"] == "amounts" }
    hindi = rows.select { |row| row.question["language"] == "hi" }
    [Total.new(label: "Right lookup and filters", hits: rows.count(&:lookup_ok), of: rows.size, target: target["lookup_and_filters"]),
     Total.new(label: "Investor names recognised", hits: names.count(&:lookup_ok), of: names.size, target: target["names_recognised"]),
     Total.new(label: "Crore / lakh amounts right", hits: amounts.count(&:figure_ok), of: amounts.size, target: target["amounts_right"]),
     Total.new(label: "Spoken figure = lookup figure", hits: rows.count { |row| row.asked && row.spoken_ok }, of: rows.size,
               target: target["spoken_figure_matches"]),
     Total.new(label: "Hindi questions answered", hits: hindi.count(&:lookup_ok), of: hindi.size, target: nil)]
  end

  def median(sorted)
    return nil if sorted.empty?

    mid = sorted.size / 2
    sorted.size.odd? ? sorted[mid] : ((sorted[mid - 1] + sorted[mid]) / 2.0).round
  end

  def seconds(ms) = ms ? format("%.1f s", ms / 1000.0) : "-"

  def report(result)
    lines = ["Jarvis spike score — #{result.rows.size} questions, #{@session_ids.size} sessions", ""]
    result.rows.each do |row|
      q = row.question
      status = if !row.asked then "not asked"
               elsif row.lookup_ok && row.figure_ok then "ok"
               else "MISS"
               end
      actual = row.lookups.map { |l| "#{l.tool_name} (#{l.args_summary})" }.join(" | ").presence || "-"
      lines << format("Q%<id>02d %<status>-9s expected %<tool>s [%<filters>s] figure %<figure>s | actual %<actual>s | first word %<first>s",
                      id: q["id"], status: status, tool: q["tool"], filters: q["filters"].join(", "), figure: q["figure"] || "-", actual: actual,
                      first: seconds(row.turn&.first_word_ms))
    end
    lines << ""
    result.totals.each do |total|
      target = if total.target.nil? then ""
               elsif total.label.start_with?("Spoken") then "(target #{total.target}; every miss reviewed)"
               else "(target ≥ #{total.target})"
               end
      lines << format("  %<label>-34s %<hits>2d / %<of>-2d  %<target>s%<flag>s", label: "#{total.label} ....", hits: total.hits, of: total.of,
                                                                                 target: target, flag: total.met? ? "" : "  BELOW TARGET")
    end
    median_target = @spec["targets"]["median_first_word_ms"]
    lines << format("  %<label>-34s %<median>s / %<slow>s  (target ≤ %<target>s median)%<flag>s", label: "First word, median / slowest ....",
                                                                                                  median: seconds(result.median_first_word_ms), slow: seconds(result.slowest_first_word_ms),
                                                                                                  target: seconds(median_target),
                                                                                                  flag: result.median_first_word_ms && result.median_first_word_ms > median_target ? "  BELOW TARGET" : "")
    lines << "  CSV: #{result.csv_path}"
    lines.join("\n")
  end

  def write_csv(result)
    FileUtils.mkdir_p(@csv_dir)
    path = File.join(@csv_dir, "jarvis_score_#{Time.current.strftime('%Y%m%d%H%M%S')}.csv")
    CSV.open(path, "w") do |csv|
      csv << %w[id group language question status expected_tool expected_filters expected_figure actual_lookups lookup_ok figure_ok
                spoken_figure_ok first_word_ms total_ms]
      result.rows.each do |row|
        q = row.question
        csv << [q["id"], q["group"], q["language"], q["text"], row.asked ? "asked" : "not asked", q["tool"], q["filters"].join(" "), q["figure"],
                row.lookups.map { |l| "#{l.tool_name}: #{l.args_summary}" }.join(" | "), row.lookup_ok, row.figure_ok,
                row.asked ? row.spoken_ok : nil, row.turn&.first_word_ms, row.turn&.total_ms]
      end
    end
    path
  end
end
