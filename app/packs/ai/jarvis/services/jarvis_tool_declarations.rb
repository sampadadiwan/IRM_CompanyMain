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
    description: "Show the rows of an earlier lookup on screen as a table. Pass the call_ref of that lookup and the column names to show. " \
                 "To compare periods or companies side by side, pass pivot instead of relying on columns: rows are the label column(s), " \
                 "across is the column whose values become the table's columns, value is the column shown in the cells.",
    parameters: {
      type: "object",
      properties: {
        call_ref: { type: "string", description: "The call_ref of the lookup whose rows to show" },
        columns: { type: "array", items: { type: "string" }, description: "Column names, in the order to show them" },
        title: { type: "string", description: "A short title for the table, a few words" },
        pivot: {
          type: "object",
          description: "A comparison: label column(s) down the side, one column per across value, one value column in the cells",
          properties: {
            rows: { type: "array", items: { type: "string" }, description: "One or two column names that label each row" },
            across: { type: "string", description: "The column whose values become the table's columns, e.g. as_of" },
            value: { type: "string", description: "The column shown in the cells" }
          },
          required: %w[rows across value]
        }
      },
      required: %w[call_ref]
    }
  }.freeze

  SHOW_CHART = {
    name: "show_chart",
    description: "Draw a chart of an earlier lookup on screen: a line or bar chart. Pass the call_ref of that lookup, the column for the " \
                 "x axis, the numeric column for the y axis and, to draw several lines or bars, the column that names them (series). " \
                 "A second chart in the same answer replaces the first.",
    parameters: {
      type: "object",
      properties: {
        call_ref: { type: "string", description: "The call_ref of the lookup to draw" },
        x: { type: "string", description: "The column on the x axis, e.g. as_of or investor" },
        y: { type: "string", description: "The numeric or money column on the y axis, e.g. value" },
        series: { type: "string", description: "Optional column whose values become separate lines or bars, e.g. portfolio_company" },
        kind: { type: "string", enum: %w[line bar stacked_bar], description: "line for a trend, bar to compare, stacked_bar to stack series" },
        title: { type: "string", description: "A short title, a few words" }
      },
      required: %w[call_ref x y kind]
    }
  }.freeze

  SHOW_KPIS = {
    name: "show_kpis",
    description: "Show up to four headline figures as tiles. Each tile reads one figure from an earlier lookup: the total of a money " \
                 "column, a count of rows, or the value of one row picked by match. You never type the figure.",
    parameters: {
      type: "object",
      properties: {
        items: {
          type: "array",
          description: "At most four tiles",
          items: {
            type: "object",
            properties: {
              label: { type: "string", description: "The tile's name, a few words" },
              call_ref: { type: "string", description: "The call_ref of the lookup to read" },
              column: { type: "string", description: "The column to read (needed for total and value)" },
              pick: { type: "string", enum: %w[total count value], description: "total adds up a money column, count counts rows, value reads one row" },
              match: {
                type: "object",
                description: "Picks the row (or rows to count) whose column equals this text",
                properties: { column: { type: "string" }, equals: { type: "string" } }
              }
            },
            required: %w[label call_ref pick]
          }
        }
      },
      required: %w[items]
    }
  }.freeze

  EXPLAIN_LAST_ANSWER = {
    name: "explain_last_answer",
    description: "Show what you read to give your previous answer: the lookups, their filters, how many rows and whether they worked. " \
                 "Call it when the user asks how you know something. It takes no arguments."
  }.freeze

  RESOLVE_PARAMETERS = {
    type: "object",
    properties: { name: { type: "string", description: "The name as the user said it, in any spelling or script" } },
    required: %w[name]
  }.freeze

  LOOKUPS = {
    "resolve_investor" => { description: "Find the investor the user means from a spoken name (any spelling, English or Hindi script). " \
                                         "Answers status one, several or none with the matching names and ids. Call it before a lookup that needs an investor.",
                            parameters: RESOLVE_PARAMETERS },
    "resolve_fund" => { description: "Find the fund the user means from a spoken name (\"fund two\" finds Fund II). " \
                                     "Answers status one, several or none with the matching names and ids. Call it before a lookup that needs a fund.",
                        parameters: RESOLVE_PARAMETERS },
    "resolve_portfolio_company" => { description: "Find the portfolio company the user means from a spoken name. " \
                                                  "Answers status one, several or none with the matching names and ids.",
                                     parameters: RESOLVE_PARAMETERS },
    "search_user_guides" => { description: "Find how to do something in CapHive in the user guides (\"how do I reissue a call notice\"). Pass a few keywords. " \
                                           "Answers up to three passages; the steps appear on screen with a link to the guide. Use it for how-to questions, not for data.",
                              parameters: { type: "object", properties: { keywords: { type: "string", description: "A few words naming what the user wants to do" } },
                                            required: %w[keywords] } },
    "what_changed" => { description: "What is new since the user last looked: new capital calls, payments received, KYCs changed and documents added, " \
                                     "counted and named. Pass since (YYYY-MM-DD) only when the user names a day.",
                        parameters: { type: "object", properties: { since: { type: "string", description: "A past day, YYYY-MM-DD" } } } }
  }.freeze

  # add-jarvis-slow-brain: asking for a deep dive, and answering the offer of one. Not lookups: nothing is counted or recorded as one.
  DEEP_ANSWER = {
    name: "deep_answer",
    description: "Offer to dig deeper into a question the user wants looked into properly (they said \"dig into this\" or \"look deeper\"). " \
                 "Pass the question in the user's words. The user sees a Deep dive card and must say yes before anything starts.",
    parameters: { type: "object", properties: { question: { type: "string", description: "The question to dig into, in the user's words" } }, required: %w[question] }
  }.freeze

  APPROVE_DEEP_DIVE = {
    name: "approve_deep_dive",
    description: "Call this when the user says yes (or \"go ahead\", \"dig deeper\") to your offer of a deep dive. Pass the offer_id you were told. " \
                 "Never call it unless the user has just agreed.",
    parameters: { type: "object", properties: { offer_id: { type: "integer", description: "The offer id from the app note" } }, required: %w[offer_id] }
  }.freeze

  CANCEL_DEEP_DIVE = {
    name: "cancel_deep_dive",
    description: "Call this when the user says stop or cancel while a deep dive is running. It takes no arguments."
  }.freeze

  DEEP_TOOLS = [DEEP_ANSWER, APPROVE_DEEP_DIVE, CANCEL_DEEP_DIVE].freeze

  # @param user [User]
  # @param entity [Entity]
  # @return [Array<Hash>]
  def self.for(user:, entity:)
    tools = JarvisToolAllowlist.tools_for(user: user, entity: entity).values
    tools.map { |tool| { name: tool.name, description: tool.description, parameters: clean(tool.parameters_schema) } } + [SHOW_TABLE, SHOW_CHART, SHOW_KPIS, EXPLAIN_LAST_ANSWER, *DEEP_TOOLS]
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
