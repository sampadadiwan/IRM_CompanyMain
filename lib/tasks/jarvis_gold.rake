# frozen_string_literal: true

# Jarvis slow brain: the gold question set and its score (openspec/changes/add-jarvis-slow-brain, design D50, D51).
#
#   rake jarvis:gold:scenarios                          builds the records the ready items are about, on Demo Capital
#   rake jarvis:gold:score ENGINE=both MODE=offline     scores Jarvis and/or the Support Assistant on the ready items
#   rake jarvis:gold:truth                              works the changing answers out again from the records and lists what went stale (reads only)
#   rake jarvis:gold:import FILE=tickets.csv [ENTITY_ID=1]   anonymised tickets -> DRAFT items (nothing depends on it)
#   rake jarvis:gold:promote KIND=turn|run ID=123       a demo-firm staging question -> a DRAFT item
#   rake jarvis:support_topics DAYS=90                  counts of skills and lookups the Support Assistant used (counts only)
namespace :jarvis do
  namespace :gold do
    desc "Build the gold items' scenario records on the demo firm"
    task scenarios: :environment do
      puts JarvisGold::Scenarios.call
    rescue JarvisDemoSeed::Refused, ArgumentError => e
      abort e.message
    end

    desc "Score the gold set: ENGINE=jarvis|support_assistant|both MODE=offline|live [ENTITY_ID=]"
    task score: :environment do
      entity = ENV["ENTITY_ID"].present? ? Entity.find(ENV["ENTITY_ID"]) : nil
      report = JarvisGold::Scorer.call(engine: ENV.fetch("ENGINE", "both"), mode: ENV.fetch("MODE", "offline"), entity: entity)
      puts report.lines
      puts "CSV: #{report.csv_path}"
    rescue JarvisGold::Scorer::Refused => e
      abort e.message
    end

    desc "Work out the gold answers that have a truth method again and list the stale ones (reads only)"
    task truth: :environment do
      items = JarvisGold::Item.ready.select { |item| item.truth.any? }
      firms = Entity.where(name: items.map(&:firm).uniq).index_by(&:name)
      # One read per figure and firm, however many questions use it
      now = Hash.new { |known, (firm, key)| known[[firm, key]] = JarvisGold::Truth.call(key, entity: firms.fetch(firm)) }
      stale = items.flat_map { |item| item.truth.filter_map { |key, typed| "#{item.id} #{key}: says #{typed}, is #{now[[item.firm, key]]}" if now[[item.firm, key]] != typed } }
      puts stale, "#{items.size} questions worked out again · #{stale.size} figures stale · #{JarvisGold::Item.ready.size - items.size} questions have typed answers only"
    end

    desc "Import anonymised tickets as draft gold items: FILE= [ENTITY_ID=]"
    task import: :environment do
      abort "FILE= is required" if ENV["FILE"].blank?
      report = JarvisGold::Importer.call(path: ENV.fetch("FILE"), entity_id: ENV["ENTITY_ID"].presence)
      puts report.lines
    rescue ArgumentError => e
      abort e.message
    end

    desc "Promote a demo-firm Jarvis turn or deep run to a draft gold item: KIND=turn|run ID="
    task promote: :environment do
      item = JarvisGold::Promoter.call(kind: ENV.fetch("KIND", "turn"), id: ENV.fetch("ID"))
      puts "#{item.id} written as a draft"
    rescue ArgumentError => e
      abort e.message
    end
  end

  desc "Count the skills and lookups the Support Assistant used: DAYS=90 (counts only, no text)"
  task support_topics: :environment do
    days = ENV.fetch("DAYS", "90").to_i.clamp(1, 90)
    reads = SupportAssistantRead.where(created_at: days.days.ago..)
    skills = reads.where(tool: "load_skill").group(:argument_summary).order(Arel.sql("COUNT(*) DESC")).limit(30).count
    tools = reads.where.not(tool: "load_skill").group(:tool).order(Arel.sql("COUNT(*) DESC")).limit(30).count
    puts format("%-50s %s", "Skill (last #{days} days)", "Count")
    skills.each { |name, count| puts format("%-50s %d", name.to_s.truncate(48), count) }
    puts "Lookup                                             Count"
    tools.each { |name, count| puts format("%-50s %d", name, count) }
  end
end
