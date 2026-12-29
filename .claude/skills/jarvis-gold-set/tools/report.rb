# frozen_string_literal: true

# Writes what a run of ask.rb found into the docs: every answer, its lookups and its mark, one file per run.
#
#   ruby …/report.rb OUTDIR docs/modules/ai/jarvis/evaluation_runs/2026-12-27_claude
#
# Makes <name>_answers.md (to read) and <name>_answers.jsonl (to work with). The findings are written by hand in <name>.md.
require "json"
require "yaml"
require "active_support/all" # index_by: Rails is not loaded here

MAIN = { true => "yes", false => "no" }.freeze
run, target = ARGV
read = ->(kind) { Dir["#{run}/#{kind}/*.json"].map { |f| JSON.parse(File.read(f)) }.index_by { |x| x["id"] } }
answers = read.call("answers")
marks = read.call("marks")
items = Dir["config/jarvis/gold/items/*.yml"].map { |f| YAML.safe_load_file(f) }.index_by { |i| i["id"] }
used = File.readlines("#{run}/lookups.jsonl").map { |line| JSON.parse(line) }.group_by { |l| [l["sitting"], l["turn"]] }

rows = answers.values.sort_by { |a| a["id"].delete("G").to_i }.map do |a|
  item = items.fetch(a["id"])
  mark = marks.fetch(a["id"], {})
  { id: a["id"], area: item["area"] || "general", firm: item["firm"], asked_by: a["login"], follows: item["follows"], question: item["question"], right_answer: item["expect"]["facts"],
    must_not: item["expect"]["must_not"], answer: a["answer"], score: mark["score"], main_right: mark["main_right"], cause: mark["cause"], why: mark["why"], figure_check: a["figure_check"], turn_id: a["turn_id"],
    lookups: used.fetch([a["sitting"], a["turn"]], []).map { |l| { name: l["name"], args: l["args"] } } }
end
File.write("#{target}_answers.jsonl", "#{rows.map(&:to_json).join("\n")}\n")

cell = ->(text) { text.to_s.tr("|", "/").gsub(/\s+/, " ") }
page = ["# Every answer of this run", "", "Lowest scores first in each area. The turn number opens the sitting on the machine the run was made on: `/jarvis_turns/<turn>`.", ""]
rows.group_by { |r| r[:area] }.sort.each do |area, list|
  page << "## #{area} (#{list.size}, average #{(list.sum { |r| r[:score].to_i } / list.size.to_f).round(2)})" << "" << "| Question | Score | Main point right | Cause | Why | Lookups | Turn |" << "|---|---|---|---|---|---|---|"
  list.sort_by { |r| [r[:score].to_i, r[:id].delete("G").to_i] }.each do |r|
    page << "| #{r[:id]} #{cell.call(r[:question])} | #{r[:score]} | #{MAIN[r[:main_right]]} | #{r[:cause]} | #{cell.call(r[:why])} | #{r[:lookups].map { |l| l[:name] }.uniq.join(', ')} | #{r[:turn_id]} |"
  end
  page << ""
end
File.write("#{target}_answers.md", page.join("\n"))
puts "#{rows.size} answers written"
