# frozen_string_literal: true

# What an assistant reads about some lookups, as generated from the ontology: the text it chooses by, the arguments and the result fields.
# Reads only, no model:
#   WORDS=compliance bin/rails runner .claude/skills/jarvis-gold-set/tools/ontology.rb 2>/dev/null
# WORDS: part of a lookup's name, its entity or its MCP area; several with commas. JARVIS=1 shows the short text Jarvis gets.
words = ENV.fetch("WORDS").split(",").map(&:strip)
jarvis = YAML.safe_load_file(Rails.root.join("app/packs/ai/jarvis/config/jarvis_tools.yml")).fetch("tools")
topics = File.read(Rails.root.join("app/packs/ai/support_assistant/config/lookup_topics.yml"))
found = McpOntology.build_entities(McpOntology::ONTOLOGY_DIR.to_s).values.flat_map { |entity| entity.tools.values.map { |tool| [entity, tool] } }
                   .select { |entity, tool| words.any? { |word| [tool.name, entity.name, tool.area].any? { |text| text.to_s.include?(word) } } }
abort "no lookup matches #{words.join(', ')}" if found.empty?
found.each do |entity, tool|
  text = ENV["JARVIS"] ? tool.brief_description : tool.description
  puts "=" * 100, "#{tool.name}  (#{entity.name}.yml, #{text.bytesize} bytes)  Jarvis: #{jarvis.include?(tool.name) ? 'yes' : 'NO'}  Support Assistant topic: #{topics.match?(/\b#{tool.name}\b/) ? 'yes' : 'NO'}"
  puts text
  schema = tool.input_schema.deep_stringify_keys
  schema.fetch("properties", {}).each { |name, spec| puts "  arg #{name}#{'*' if Array(schema['required']).include?(name)}: #{spec['type']} #{Array(spec['enum']).first(12).join('|')} #{spec['description'].to_s.squish.truncate(200)}" }
end
