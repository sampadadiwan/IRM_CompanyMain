# frozen_string_literal: true

# Sets the marks of two versions side by side. A question asked in several runs counts by its AVERAGE, never its best.
#
#   ruby …/compare.rb BEFORE[,BEFORE2…] AFTER[,AFTER2…] [IDS_FILE]     each a run of ask.rb; IDS_FILE: only these questions, "G1,G2"
#
# Beside the average: what must not get worse. A change smaller than twice its standard error is not told from chance.
require "json"

before, after, only = ARGV
read = lambda do |dirs, kind|
  found = dirs.split(",").flat_map { |dir| Dir["#{dir}/#{kind}/*.json"].map { |file| JSON.parse(File.read(file)) } }
  found.group_by { |one| one["id"] }
end
mean = ->(list) { list.sum / list.size.to_f }
old, new = [before, after].map { |dirs| read.call(dirs, "marks").transform_values { |marks| mean.call(marks.map { |mark| mark["score"].to_f }) } }
ids = old.keys & new.keys
ids &= File.read(only).strip.split(",") if only
abort "fewer than two questions are marked in both" if ids.size < 2

changes = ids.map { |id| new[id] - old[id] }
middle = mean.call(changes)
error = Math.sqrt(changes.sum { |change| (change - middle)**2 } / (changes.size - 1)) / Math.sqrt(changes.size)
puts format("%d questions: average %.2f -> %.2f, a change of %+.2f give or take %.2f: %s", ids.size, mean.call(old.values_at(*ids)), mean.call(new.values_at(*ids)), middle, 2 * error,
            middle.abs > 2 * error ? "more than chance" : "no more than chance")

[["before", before], ["after", after]].each do |name, dirs|
  answers = read.call(dirs, "answers").slice(*ids).values.flatten
  marks = read.call(dirs, "marks").slice(*ids).values.flatten
  checked = marks.select { |mark| mark.key?("main_right") }
  puts format("%-6s main point right %.1f%% of %d", name, 100.0 * checked.count { |mark| mark["main_right"] } / checked.size, checked.size) if checked.any?
  judged = marks.reject { |mark| mark["backed"].nil? }
  puts format("%-6s backed by the lookups %.1f%% of %d", name, 100.0 * judged.count { |mark| mark["backed"] } / judged.size, judged.size) if judged.any?
  # One path per sitting: two runs may give a sitting the same name
  lookups = dirs.split(",").sum { |dir| File.foreach("#{dir}/lookups.jsonl").count { |line| (one = JSON.parse(line)) && answers.any? { |a| a["sitting"] == one["sitting"] && a["turn"] == one["turn"] } } }
  sizes = answers.map { |one| one["answer"].size }.sort
  puts format("%-6s wrong (1) %4.1f%%   figure not in the lookups %4.1f%%   middle length %4d   lookups a question %.1f   asked to go on %d", name,
              100.0 * marks.count { |mark| mark["score"] == 1 } / marks.size, 100.0 * answers.count { |one| one["figure_check"] == "mismatch" } / answers.size,
              sizes[sizes.size / 2], lookups / answers.size.to_f, answers.count { |one| one["asked_again"] })
end
ids.select { |id| new[id] <= old[id] - 1 }.sort_by { |id| new[id] - old[id] }.each { |id| puts format("DOWN %s %.1f > %.1f", id, old[id], new[id]) }
