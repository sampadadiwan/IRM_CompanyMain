# frozen_string_literal: true

# The Gemini function declarations Jarvis registers: each allowed MCP tool's name, description and parameter schema, and
# show_table. Only this class, JarvisTokenService and gemini_live_client.js know Gemini's shapes (design R5).
#
# The tools are the YAML read list (JarvisToolAllowlist, design D4). The model's tools never widen what the user may read: every call is run again by
# Rails with the user's own access (design D2).
#
# @see openspec/changes/add-jarvis-voice-spike/lld.md (Method Contracts)
class JarvisToolDeclarations
  # JSON Schema keywords Gemini's function-declaration schema rejects (R2)
  UNSUPPORTED = %w[$schema $id $ref $defs definitions additionalProperties default examples title const].freeze

  SHOW_TABLE = {
    name: "show_table",
    description: "Show the rows of an earlier lookup on screen as a table. Pass the call_ref of that lookup and the column names to show.",
    parameters: {
      type: "object",
      properties: {
        call_ref: { type: "string", description: "The call_ref of the lookup whose rows to show" },
        columns: { type: "array", items: { type: "string" }, description: "Column names, in the order to show them" },
        title: { type: "string", description: "A short title for the table, a few words" }
      },
      required: %w[call_ref columns]
    }
  }.freeze

  # @param user [User]
  # @param entity [Entity]
  # @return [Array<Hash>]
  def self.for(user:, entity:)
    tools = JarvisToolAllowlist.tools_for(user: user, entity: entity).values
    tools.map { |tool| { name: tool.name, description: tool.description, parameters: clean(tool.parameters_schema) } } + [SHOW_TABLE]
  end

  # Property names are the tool's own filter names: a property called "title" or "default" must survive
  def self.clean_properties(properties)
    properties.transform_values { |schema| clean(schema) }
  end

  # Strips keywords Gemini rejects, recursively; a type list such as ["string", "null"] becomes the type plus nullable
  def self.clean(node)
    case node
    when Hash
      cleaned = node.except(*UNSUPPORTED).to_h { |key, value| [key, key == "properties" ? clean_properties(value) : clean(value)] }
      if cleaned["type"].is_a?(Array)
        types = cleaned["type"] - ["null"]
        cleaned["nullable"] = true if cleaned["type"].include?("null")
        cleaned["type"] = types.first
      end
      cleaned
    when Array then node.map { |value| clean(value) }
    else node
    end
  end
end
