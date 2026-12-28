# frozen_string_literal: true

# Gathers the newest mark of every gold question into one tracked file, then rebuilds the dashboard from it. Run from the repo root:
#
#   ruby …/scores.rb        after a run of ask.rb, or whenever the marks changed. Reads tmp/jarvis_gold/*, which is not in git
#
# Newest means by when the ANSWER was written, never by the run's name or by when it was marked (a mark can be added to later).
# A question asked in several runs keeps only its newest marked answer: no averages, so the page shows what Jarvis said last.
require "json"
require "yaml"
require "time"
require "rbconfig"

RUNS = "tmp/jarvis_gold"
FILE = "docs/modules/ai/jarvis/evaluation_runs/latest_scores.json"
# A run this small was a handful of questions asked again, mostly just after a fix made for them: their scores flatter
SPOT_CHECK = 40

read = ->(path) { JSON.parse(File.read(path)) }
plain = ->(text) { text.to_s.downcase.delete("^a-z0-9 ").squeeze(" ").strip }

gold = Dir["config/jarvis/gold/items/*.yml"].map { |path| YAML.safe_load_file(path) }
by_text = gold.to_h { |item| [plain.call(item["question"]), item["id"]] }
known = gold.to_h { |item| [item["id"], item["id"]] }
# Drafts asked before they were approved carry their own ids: they are found again by the words of the question
drafts = Dir["#{RUNS}/fable/{a,b,c}.yml"].flat_map { |path| YAML.safe_load_file(path) }.to_h { |item| [item["id"], by_text[plain.call(item["question"])]] }

found = Dir["#{RUNS}/*/marks/*.json"].filter_map do |path|
  run = path.split("/")[-3]
  mark = read.call(path)
  answer = path.sub("/marks/", "/answers/")
  id = known[mark["id"]] || drafts[mark["id"]]
  next unless id && File.exist?(answer) && mark["score"]

  { "id" => id, "at" => File.mtime(answer), "run" => run, "mark" => mark }
end
# Nothing to read (another computer, a cleaned tmp): the tracked file is kept as it is
abort "no marks under #{RUNS}: #{FILE} is left as it was" if found.empty?

sizes = found.group_by { |one| one["run"] }.transform_values(&:size)
kept = File.exist?(FILE) ? read.call(FILE).fetch("questions").to_h { |one| [one["id"], one] } : {}
latest = found.group_by { |one| one["id"] }.map do |id, asked|
  one = asked.max_by { |row| row["at"] }
  mark = one["mark"]
  { "id" => id, "score" => mark["score"], "main_right" => mark["main_right"], "backed" => (mark.key?("backed") ? { true => "yes", false => "no", nil => "cannot tell" }[mark["backed"]] : nil), "backed_why" => (mark["backed_why"] unless mark["backed"]), "cause" => mark["cause"], "why" => mark["why"], "run" => one["run"], "asked_at" => one["at"].iso8601,
    "times_asked" => asked.size, "spot_check" => sizes[one["run"]] < SPOT_CHECK }.compact
end
# A question whose run is no longer in tmp keeps the score it had, and a newer score on file is never put back to an older one
rows = kept.merge(latest.to_h { |one| [one["id"], one] }) { |_id, old, new| Time.iso8601(old["asked_at"]) > Time.iso8601(new["asked_at"]) ? old : new }
rows = rows.slice(*known.keys).values.sort_by { |one| one["id"].delete("G").to_i }

File.write(FILE, "{\"questions\":[\n#{rows.map(&:to_json).join(",\n")}\n]}\n")
puts "scores: #{rows.size} of #{gold.size} questions, newest answer #{rows.map { |one| one['asked_at'] }.max}"
puts "not in the gold set, left out: #{Dir["#{RUNS}/*/marks/*.json"].size - found.size} marks"
$stdout.flush
exec(RbConfig.ruby, File.join(__dir__, "questions.rb"), "dashboard")
