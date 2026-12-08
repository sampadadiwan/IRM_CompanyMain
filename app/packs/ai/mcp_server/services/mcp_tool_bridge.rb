# frozen_string_literal: true

# The MCP tools as chat tools: each MCP tool class the user may call (McpToolRegistry.for) becomes a
# RubyLLM::Tool that runs it in-process, as that user, in their entity — exactly what an external AI
# client gets over /mcp, with the same ontology-generated name, description and input schema.
#
# Same shape as RubyLLM's own RubyLLM::MCP::Tool (an instance carrying name, description and schema).
# Spike 0.1 (openspec/changes/add-support-assistant/spike.md) fixed two details: the schema's
# "$schema" key is dropped, and argument names outside the schema are refused with a message the
# model can act on (an unknown keyword would otherwise raise ArgumentError in the tool).
#
# @see openspec/changes/add-support-assistant/design.md (card ④ Data tools)
module McpToolBridge
  module_function

  # @param user [User]
  # @param entity [Entity]
  # @param recorder [#call, nil] called after each call with tool:, summary:, outcome:, reason:
  # @param keep_terms [Set, nil] the chat's collector for names its answer check must keep (merge field names
  #   from check_document_template, add-sablon-template-check H11); /mcp passes none
  # @return [Array<RubyLLM::Tool>]
  def tools_for(user:, entity:, recorder: nil, keep_terms: nil)
    # H7, E14 — the tools /mcp would offer this user, no more
    server_context = { user: user, entity: entity, keep_terms: keep_terms }.compact
    McpToolRegistry.for(user).map { |klass| Tool.new(klass, server_context, recorder) }
  end

  # Keeps an argument summary short: names and values, each value cut to 100 characters (E26).
  #
  # @param args [Hash]
  # @return [String] at most 255 characters
  def summarize(args)
    args.map { |key, value| "#{key}: #{(value.is_a?(String) ? value : value.to_json).truncate(100)}" }
        .join(", ").truncate(255)
  end

  # One MCP tool class as a chat tool.
  class Tool < RubyLLM::Tool
    attr_reader :name, :description, :parameters_schema

    # @param mcp_class [Class<ApplicationMcpTool>]
    # @param server_context [Hash] { user:, entity: } — what McpController passes to MCP::Server
    # @param recorder [#call, nil]
    def initialize(mcp_class, server_context, recorder)
      super()
      @mcp_class = mcp_class
      @server_context = server_context
      @recorder = recorder
      @name = mcp_class.tool_name
      @description = mcp_class.description
      # Spike 0.1 — "$schema" is not needed by any provider and a strict one may reject it
      @parameters_schema = mcp_class.input_schema.to_h.deep_stringify_keys.except("$schema")
    end

    # Any keyword: RubyLLM checks arguments against execute's signature, and the schema decides here.
    def execute(**args)
      args = args.transform_keys(&:to_s)
      # E13 — a name the schema doesn't have is refused with the allowed names, so the model retries
      unknown = args.keys - @parameters_schema.fetch("properties", {}).keys
      return refuse(args, "unknown argument: #{unknown.join(', ')}. Allowed: #{@parameters_schema.fetch('properties', {}).keys.join(', ')}") if unknown.any?

      missing = Array(@parameters_schema["required"]) - args.keys
      return refuse(args, "missing argument: #{missing.join(', ')}") if missing.any?

      response = @mcp_class.call(server_context: @server_context, **args.transform_keys(&:to_sym))
      text = Array(response.content).filter_map { |part| part[:text] || part["text"] }.join("\n")
      # X13, X17 — a refusal (ontology, not found or no access) reaches the model as the tool's error text
      # (ApplicationMcpTool#error answers with an {"error": …} body, not an MCP error flag)
      record(args, response.error? || text.start_with?('{"error"') ? "error" : "ok")
      text
    rescue StandardError => e
      # Never raise into the chat loop: the model gets a short error and the turn goes on
      Rails.logger.error("[McpToolBridge] #{name} failed: #{e.class}: #{e.message}")
      record(args, "error", reason: e.class.name.demodulize.truncate(60))
      { error: "lookup failed" }
    end

    private

    def refuse(args, message)
      record(args, "error", reason: "invalid_arguments")
      { error: message }
    end

    def record(args, outcome, reason: nil)
      @recorder&.call(tool: name, summary: McpToolBridge.summarize(args), outcome: outcome, reason: reason)
    end
  end
end
