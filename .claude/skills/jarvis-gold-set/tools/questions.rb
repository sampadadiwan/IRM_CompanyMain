# frozen_string_literal: true

# The gold question files, without Rails. Run from the repo root:
#
#   ruby …/questions.rb list [area]                 what the set holds (one line per question of an area)
#   ruby …/questions.rb add FILE.json [--write]     checks drafted questions; with --write saves them as DRAFTS from the next free id
#   ruby …/questions.rb ready G611 G612-G620        after the owner approved them: draft -> ready
#   ruby …/questions.rb retire G74 "why"            ready -> draft with the reason; nothing is ever deleted
#   ruby …/questions.rb area KEY "Name"             opens a new area on the dashboard
#   ruby …/questions.rb dashboard                   rebuilds the dashboard page from the files (scores.rb brings in new scores first)
require "yaml"
require "json"

module GoldQuestions
  DIR = "config/jarvis/gold/items"
  PAGE = "docs/modules/ai/jarvis/jarvis_gold_set.html"
  SCORES = "docs/modules/ai/jarvis/evaluation_runs/latest_scores.json" # written by scores.rb
  FIRMS = ["Demo Capital 1", "Banyan Ridge Capital"].freeze
  KINDS = %w[figure list why how_to judgement trap].freeze
  TYPES = %w[A B C].freeze
  PRIVATE = /[\w.+-]+@[\w-]+\.\w+|\b[A-Z]{5}\d{4}[A-Z]\b|\b[A-Z]{4}0[A-Z0-9]{6}\b|\b\d{10,}\b/
  HEAD = "# Gold item %s (docs/modules/ai/jarvis/jarvis_evaluation_framework.md). Demo data only: never paste a real ticket here.\n"

  module_function

  def all = Dir["#{DIR}/*.yml"].map { |path| YAML.safe_load_file(path) }.sort_by { |item| number(item["id"]) }
  def number(id) = id.delete("G").to_i
  def path(id) = "#{DIR}/#{id}.yml"
  def key(question) = question.downcase.delete("^a-z0-9 ").squeeze(" ").strip
  def personas = YAML.safe_load_file("config/jarvis/gold/personas.yml").fetch("personas").keys

  # The dashboard's own list is the only list of areas
  def areas = File.read(PAGE)[/^const AREAS=\{(.*?)\};/, 1].scan(/(\w+):'([^']*)'/).to_h

  def list(area)
    items = all
    if area
      items.select { |item| item["area"] == area }.each do |item|
        puts "#{item['id']} #{item['status']} #{item['persona']}/#{item['kind']} #{item['question']}#{" (after #{item['follows']})" if item['follows']}"
      end
    else
      items.group_by { |item| item["area"] || "(no area)" }.each { |name, rows| puts format("%-18s %4d  %s", name, rows.size, rows.map { |row| row["status"] }.tally) }
    end
  end

  def add(file, write)
    drafts = JSON.parse(File.read(file))
    old = all
    asked = old.to_h { |item| [key(item["question"]), item["id"]] }
    last = old.map { |item| number(item["id"]) }.max
    problems = drafts.flat_map { |draft| problems_of(draft, asked, "G#{last += 1}") }
    # A follow-up names its question by id or by its exact words, in the file or in the set
    drafts.each do |draft|
      next if draft["follows"].to_s.empty?

      found = draft["follows"].match?(/\AG\d+\z/) ? draft["follows"] : asked[key(draft["follows"])]
      problems << "#{draft['question']}: follows a question that is not there" if found.nil? || (old + drafts).none? { |item| item["id"] == found }
      draft["follows"] = found
    end
    puts "#{drafts.size} questions, #{drafts.map { |draft| draft['kind'] }.tally}, #{drafts.map { |draft| draft['persona'] }.tally}", problems
    abort "not written: put these right first" if problems.any?
    return puts("checked, nothing written (add --write)") unless write

    drafts.each { |draft| File.write(path(draft["id"]), format(HEAD, draft["id"]) + file_of(draft).to_yaml.delete_prefix("---\n")) }
    puts "written as drafts: #{drafts.first['id']} to #{drafts.last['id']}"
  end

  # Also gives the draft its id
  def problems_of(draft, asked, id)
    question = draft["question"].to_s.strip
    found = []
    found << "already asked by #{asked[key(question)]}" if asked[key(question)]
    draft["id"] = asked[key(question)] = id
    { "area" => areas.keys, "persona" => personas, "kind" => KINDS, "type" => TYPES, "firm" => FIRMS }.each { |name, known| found << "#{name} is #{draft[name].inspect}, not one of #{known.join(', ')}" unless known.include?(draft[name]) }
    found << "no facts" if Array(draft["facts"]).empty?
    found << "no must_not" if Array(draft["must_not"]).empty?
    found << "holds something private" if draft.values_at("question", "facts", "must_not", "rationale").flatten.join(" ").match?(PRIVATE)
    found.map { |problem| "#{question}: #{problem}" }
  end

  def file_of(draft)
    { "id" => draft["id"], "status" => "draft", "source" => "synthetic", "area" => draft["area"], "persona" => draft["persona"], "login" => draft["login"], "kind" => draft["kind"],
      "question" => draft["question"], "follows" => draft["follows"], "firm" => draft["firm"], "rationale" => draft["rationale"],
      "notes" => "Answer worked out on #{Time.now.strftime('%-d %B %Y')} from the records of #{draft['firm']}. Answers may move with the date.", "truth" => draft["truth"],
      "expect" => { "type" => draft["type"], "facts" => draft["facts"], "must_not" => draft["must_not"] } }.compact
  end

  def ids(words) = words.flat_map { |word| word.include?("-") ? Range.new(*word.split("-").map { |id| number(id) }).map { |n| "G#{n}" } : [word] }

  # Only the status line changes, so a file keeps its own layout
  def ready(words)
    ids(words).each { |id| File.write(path(id), File.read(path(id)).sub(/^status: draft$/, "status: ready")) }
    puts "ready: #{ids(words).size}"
  end

  def retire(id, reason)
    abort "say why it is retired" if reason.to_s.empty?
    after = all.select { |item| item["follows"] == id && item["status"] == "ready" }.map { |item| item["id"] }
    abort "#{after.join(', ')} follow #{id}: give them another question to follow first" if after.any?

    text = File.read(path(id))
    head = text.lines.take_while { |line| line.start_with?("#") }.join
    item = YAML.safe_load(text)
    item["status"] = "draft"
    item["notes"] = [item["notes"], "Retired #{Time.now.strftime('%-d %B %Y')}: #{reason}."].compact.join(" ")
    File.write(path(id), head + item.to_yaml.delete_prefix("---\n"))
    puts "#{id} retired"
  end

  def area(name, title)
    abort "area KEY \"Name\"; the key in small letters" unless name.to_s.match?(/\A[a-z_]+\z/) && title.to_s.match?(/\A[^'<>\\]+\z/)
    abort "#{name} is there already" if areas.key?(name)

    page = File.read(PAGE)
    File.write(PAGE, page.sub(/^(const AREAS=\{.*?)\};/) { "#{Regexp.last_match(1)},#{name}:'#{title}'};" })
    puts "area #{name} opened: add its row to section 3 of the framework document too"
  end

  def dashboard
    page = File.read(PAGE)
    line = page.lines.find { |row| row.start_with?("const Q=") }
    shown = JSON.parse(line.strip.delete_prefix("const Q=").delete_suffix(";")).to_h { |item| [item["id"], item] }
    # The first questions have no area in their files: the page keeps the one it has
    items = all.each do |item|
      item["area"] ||= shown.dig(item["id"], "area") or abort("#{item['id']} has no area")
      item["state"] = shown.dig(item["id"], "state") || "ok"
    end
    page = page.sub(line) { "const Q=#{JSON.generate(items).gsub('</', '<\\/')};\n" }
    scores = File.exist?(SCORES) ? JSON.parse(File.read(SCORES)).fetch("questions").to_h { |one| [one["id"], one.except("id")] } : {}
    page = page.sub(/^const S=.*\n/) { "const S=#{JSON.generate(scores).gsub('</', '<\\/')};\n" }
    File.write(PAGE, page)
    puts "dashboard: #{items.size} questions, #{items.map { |item| item['status'] }.tally}, #{scores.size} with a score"
  end
end

command, *words = ARGV
case command
when "list" then GoldQuestions.list(words.first)
when "add" then GoldQuestions.add(words.first, words.include?("--write"))
when "ready" then GoldQuestions.ready(words)
when "retire" then GoldQuestions.retire(*words.first(2))
when "area" then GoldQuestions.area(*words.first(2))
when "dashboard" then GoldQuestions.dashboard
else abort File.readlines(__FILE__).grep(/^#   /).join
end
