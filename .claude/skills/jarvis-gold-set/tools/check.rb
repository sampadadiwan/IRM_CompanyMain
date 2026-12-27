# frozen_string_literal: true

# Checks the whole gold set against the code, reads only, no model, about 20 seconds:
#   bin/rails runner .claude/skills/jarvis-gold-set/tools/check.rb 2>/dev/null | grep -a '^CHECK'
ActiveRecord::Base.logger = nil
ActiveRecord::Base.connection.execute("SET SESSION TRANSACTION READ ONLY")
say = ->(name, found) { puts "CHECK #{found.empty? ? 'ok  ' : 'LOOK'} #{name}#{": #{found.first(25).join(' | ')}" if found.any?}" }

# Loading validates every file and raises naming the bad one
items = JarvisGold::Item.all
ready = items.select(&:ready?)
puts "CHECK      #{items.size} questions, #{ready.size} ready"
say.call("every ready question is asked (a follow-up needs its question to be ready)", ready.map(&:id) - JarvisGold::Item.sittings(ready).flatten.map(&:id))

# `type` is the way the router sends the question, not how hard it is
page = ->(item) { (type = item.page&.dig(:type)) && Struct.new(:type).new(type) }
say.call("type is what the router gives (set expect.type to the second)", items.filter_map do |item|
  route = JarvisRouter.call(text: item.question, entity: nil, page_ref: page.call(item), classifier: ->(_) { item.type })
  "#{item.id} #{item.type}->#{route.type}" if route.type != item.type || route.playbook != item.playbook
end)

# The right answer itself must score full marks, and make none of the claims it must not
say.call("a must_not that the right answer itself makes", ready.flat_map do |item|
  answer = JarvisGold::AnswerMatch.new(item.facts.join(". "))
  item.must_not.select { |claim| answer.breaks?(claim) }.map { |claim| "#{item.id} #{claim}" }
end)
say.call("facts that their own words do not earn", ready.flat_map { |item| item.facts.reject { |fact| JarvisGold::AnswerMatch.new(item.facts.join(". ")).points(fact) == 2 }.map { |fact| "#{item.id} #{fact.truncate(60)}" } })

firms = Entity.where(name: JarvisGold::Item::STANDING_FIRMS).index_by(&:name)
say.call("figures gone stale (rake jarvis:gold:truth)", ready.select { |item| item.truth.any? && firms[item.firm] }.flat_map do |item|
  item.truth.filter_map { |key, typed| (now = JarvisGold::Truth.call(key, entity: firms[item.firm])) != typed ? "#{item.id} #{key} #{typed}->#{now}" : nil }
end)

text = items.to_h { |item| [item.id, [item.question, item.facts, item.must_not, item.rationale, item.notes].flatten.join(" ")] }
say.call("something private", text.filter_map { |id, words| id if JarvisGold::Importer::CHECKS.any? { |_, pattern| words.match?(pattern) } })
entities = McpOntology.build_entities(McpOntology::ONTOLOGY_DIR.to_s)
puts "CHECK ok   ontology loads: #{entities.size} entities, #{entities.values.sum { |entity| entity.tools.size }} lookups"
