# frozen_string_literal: true

# Writes one question file per firm for ask.rb (EXTRA=…), from three_firms.yml and the answers worked out by three_firms_truth.rb. Nothing is asked here.
#
#   ruby …/three_firms_questions.rb FOLDER     reads FOLDER/truth_2125.json (2126, 2127), writes FOLDER/questions_2125.yml …
#
# It prints counts only: the sealed firm's answers are never shown.
require "yaml"
require "json"

folder = ARGV.fetch(0)
set = YAML.safe_load_file("config/jarvis/gold/three_firms.yml")
gold = Dir["config/jarvis/gold/items/*.yml"].map { |path| YAML.safe_load_file(path) }.to_h { |i| [i["id"], i] }

{ "simple" => 2125, "complex" => 2126, "messy" => 2127 }.each do |story, firm_id|
  truth = JSON.parse(File.read(File.join(folder, "truth_#{firm_id}.json")))
  rows = set["questions"].map do |id, reworded|
    item = gold.fetch(id)
    worked = truth.fetch(id)
    abort "#{firm_id} #{id}: the right answer could not be worked out" if worked["answer"].to_s.strip.empty? || worked["answer"].to_s.start_with?("ERROR")
    # Its own id (T-G146), or the golden set's follow-up questions to G146 would be asked with it. No `kind`: a trap in one firm is a plain question in another
    { "id" => "T-#{id}", "area" => item["area"], "persona" => item["persona"], "firm" => set["firms"][story], "question" => (reworded || item["question"]).strip,
      "type" => "A", "facts" => ["How it is worked out: #{worked['how']}", "Right answer: #{worked['answer']}"], "must_not" => [] }
  end
  File.write(File.join(folder, "questions_#{firm_id}.yml"), rows.to_yaml)
  puts "#{firm_id}: #{rows.size} questions"
end
