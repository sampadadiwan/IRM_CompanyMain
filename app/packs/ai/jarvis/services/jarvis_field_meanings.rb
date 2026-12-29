# frozen_string_literal: true

# What the fields of an answer mean, sent beside the answer and only for the fields that are in it. The words are the lookup's own `returns:` in
# the ontology. Sent before the conversation instead they were 64 KB for 58 lookups, read whether or not a lookup was used, and far from the figure
# they are about. JARVIS_FIELD_MEANINGS=up_front goes back to that.
class JarvisFieldMeanings
  KEY = "what_the_fields_mean"

  def self.beside_the_answer? = ENV["JARVIS_FIELD_MEANINGS"] != "up_front"

  # @param name [String] the lookup
  # @param for_model [Hash, String] what the model is about to read; a refusal is a sentence and has no fields
  # @return [Hash, String] the same, with the meanings when there are any
  def self.add(name, for_model)
    return for_model unless beside_the_answer? && for_model.is_a?(Hash)

    meanings = meanings_of(McpOntology.tools[name])
    return for_model if meanings.blank?

    seen = fields_in(for_model["data"], Set.new)
    told = meanings.select { |field, _| seen.include?(field.to_s) }.transform_values(&:squish)
    told.empty? ? for_model : for_model.merge(KEY => told)
  end

  # A record's answer is explained by the lookup; the extra columns of a list, which the short description only names, by the kind of record
  def self.meanings_of(tool)
    return if tool.nil?
    return tool.returns unless tool.list?

    tool.entity.returned_only.transform_values { |spec| spec["description"].to_s }.compact_blank.merge(tool.returns)
  end

  # Names of the fields that hold something, at any depth: what is empty needs no explaining
  def self.fields_in(node, seen)
    case node
    when Hash
      node.each do |key, value|
        next if value.nil? || value == [] || value == {}

        seen << key.to_s
        fields_in(value, seen)
      end
    when Array then node.each { |value| fields_in(value, seen) }
    end
    seen
  end
  private_class_method :meanings_of, :fields_in
end
