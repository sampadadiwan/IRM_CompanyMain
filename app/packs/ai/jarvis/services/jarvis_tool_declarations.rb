# frozen_string_literal: true

# The Gemini function declarations Jarvis registers: each allowed MCP tool's name, description and parameter schema, and
# show_table. Only this class, JarvisTokenService and gemini_live_client.js know Gemini's shapes (design R5).
#
# The tools are the YAML read list (JarvisToolAllowlist, design D4). The model's tools never widen what the user may read: every call is run again by
# Rails with the user's own access (design D2).
#
# @see openspec/changes/add-jarvis-voice-spike/lld.md (Method Contracts)
class JarvisToolDeclarations
  # The model must wait for a tool's answer before it speaks. gemini-4-live runs tools in the background unless told otherwise, and so it
  # answered before its lookups were back, then again after each one: "My apologies, the previous update didn't go through" (Dec 21, 2026).
  # https://ai.google.dev/gemini-api/docs/live-tools (asynchronous function calling)
  WAIT = "BLOCKING"

  # JSON Schema keywords Gemini's function-declaration schema rejects (R2)
  UNSUPPORTED = %w[$schema $id $ref $defs definitions additionalProperties default examples title const].freeze

  # Which rows of the lookup to draw, shared by show_table and show_chart (JarvisRowPick)
  ONLY = {
    type: "array",
    description: "Draw only these rows of the lookup, e.g. [{\"column\": \"name\", \"values\": [\"Revenue\", \"EBITDA\", \"PAT\"]}]. Use it whenever the user " \
                 "names the KPIs, companies or periods they want and the lookup holds more. Several conditions must all hold.",
    items: {
      type: "object",
      properties: {
        column: { type: "string", description: "A column of the lookup, e.g. name, portfolio_company or as_of_date" },
        values: { type: "array", items: { type: "string" }, description: "The values to keep" }
      },
      required: %w[column values]
    }
  }.freeze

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
        only: ONLY,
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
    description: "Draw a chart of an earlier lookup on screen: a line, bar or scatter chart. Pass the call_ref of that lookup, the column for the " \
                 "x axis, the numeric column for the y axis (or up to four numeric columns to plot together, e.g. realized and unrealized gains) " \
                 "and, to split one column into several lines or bars, the column that names them (series); several y columns and series cannot be combined. " \
                 "For KPIs: x as_of, y [\"value\"], series name (one company) or portfolio_company (one KPI). " \
                 "To plot one KPI against another, a point for each company: kind scatter on a compare_kpi_against_kpi lookup, x x_value, y [\"y_value\"]. " \
                 "Amounts in several currencies are drawn as one chart per currency in the same card, automatically; pass currency only " \
                 "to show one. A second chart in the same answer replaces the first, so never call it twice for two currencies.",
    parameters: {
      type: "object",
      properties: {
        call_ref: { type: "string", description: "The call_ref of the lookup to draw" },
        x: { type: "string", description: "The column on the x axis, e.g. as_of or investor" },
        y: { type: "array", items: { type: "string" }, description: "The numeric or money column on the y axis, e.g. [\"value\"]; up to four columns in the same currency to plot together" },
        series: { type: "string", description: "Optional column whose values become separate lines or bars, e.g. portfolio_company" },
        kind: { type: "string", enum: %w[line bar stacked_bar scatter], description: "line for a trend, bar to compare, stacked_bar to stack series, scatter for one KPI against another" },
        title: { type: "string", description: "A short title, a few words" },
        only: ONLY,
        currency: { type: "string", description: "Optional ISO code (e.g. INR, USD) to chart only that currency's rows" }
      },
      required: %w[call_ref x y kind]
    }
  }.freeze

  # add-jarvis-wow H409 — the IC deck: copies answers already shown (their lookups, same arguments), never figures the model types
  BUILD_DECK = {
    name: "build_deck",
    description: "Turn the answers already shown in this sitting into an IC deck the person can review and download. " \
                 "Leave slides out to include every table, comparison, chart and tiles drawn in this sitting, in order: do that unless the " \
                 "user picks particular answers. Each slide copies what you already drew; you never type a figure or slide text. " \
                 "At most twelve slides.",
    parameters: {
      type: "object",
      properties: {
        slides: {
          type: "array", description: "Only when the user picks particular answers (at most twelve); leave out for the whole sitting",
          items: {
            type: "object",
            properties: {
              call_ref: { type: "string", description: "The call_ref of the lookup the slide is drawn from" },
              show: { type: "string", enum: %w[table chart tiles], description: "What to draw from it" },
              args: { type: "object", description: "The same arguments you gave show_table (columns, pivot, title), show_chart (x, y, series, kind, title) or show_kpis (items)" }
            },
            required: %w[call_ref show]
          }
        },
        caption: { type: "string", description: "A short title for the deck, at most 80 characters (optional)" }
      }
    }
  }.freeze

  SHOW_KPIS = {
    name: "show_kpis",
    description: "Show up to four headline figures as tiles. Each tile reads one figure from an earlier lookup: the total of a money " \
                 "column, a count of rows, a count of different values (count_distinct: how many investors), or the value of one row " \
                 "picked by match. A tile always covers every row of its lookup: to show a figure for part of them, look that part " \
                 "up first. You never type the figure.",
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
              pick: { type: "string", enum: %w[total count count_distinct value],
                      description: "total adds up a money column, count counts rows, count_distinct counts different values of a column (investors), value reads one row" },
              match: {
                type: "object",
                description: "Only with pick value: picks the one row whose column equals this text",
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
                                         "Answers status one, several or none with the matching names and ids. Call it before a lookup that needs an investor. " \
                                         "Then filter by that id (investor_id_eq), never by a name or part of one: part of a name matches other investors too.",
                            parameters: RESOLVE_PARAMETERS },
    "resolve_fund" => { description: "Find the fund the user means from a spoken name (\"fund two\" finds Fund II). " \
                                     "Answers status one, several or none with the matching names and ids. Call it before a lookup that needs a fund. " \
                                     "Then filter by that id (fund_id_eq), never by a name or part of one.",
                        parameters: RESOLVE_PARAMETERS },
    "resolve_portfolio_company" => { description: "Find the portfolio company the user means from a spoken name. " \
                                                  "Answers status one, several or none with the matching names and ids. " \
                                                  "Then pass that id (a portfolio_company_id parameter, or portfolio_company_id_eq), never a name or part of one.",
                                     parameters: RESOLVE_PARAMETERS },
    "search_user_guides" => { description: "Find how to do something in CapHive in the user guides (\"how do I reissue a call notice\"). Pass a few keywords. " \
                                           "Answers whole sections (the first is on screen with a link) and more_sections, the headings nearby. When the sections do not answer the whole question, " \
                                           "read the headings for one that means the same in other words and call again with its key in open. For how-to questions, not for data.",
                              parameters: { type: "object", properties: { keywords: { type: "string", description: "A few words naming what the user wants to do" },
                                                                          open: { type: "array", items: { type: "string" }, description: "Up to 3 keys from more_sections, to read those sections" } } } },
    "what_changed" => { description: "What is new since the user last looked: new capital calls, payments received, KYCs changed, documents added, investments bought or sold, valuations recorded and KPI reports sent in by companies, " \
                                     "counted and named. Pass since (YYYY-MM-DD) only when the user names a day.",
                        parameters: { type: "object", properties: { since: { type: "string", description: "A past day, YYYY-MM-DD" } } } }
  }.freeze

  # JarvisExplainTool: one lookup for every fund-side "why". The enum of `about` is cut to what the user is offered (parameters_schema)
  EXPLAIN = {
    description: "Explain ONE figure or record of a fund, with its working from the records. Use it for why, how is it worked out, does it look right, what is left to do. " \
                 "about: fund_ratio = why a fund's or investor's IRR, TVPI, DPI, RVPI or MOIC is what it is (fund_id, name); investor_against_fund = why one investor's return is not the fund's (fund_id, name, investor_name); missing_ratio = why a ratio is missing or 0 (fund_id, name); ratio_change = why it rose or fell between two " \
                 "dates, and which companies moved it (fund_id, name TVPI); call_amount = why an investor was called that amount; missing_from_call = why an investor is not in a call; notice = whether an " \
                 "investor's notice went out and what stopped it; distribution_amount = why an investor is paid that amount, gross to net; missing_from_distribution = why " \
                 "an investor has no payment; investor_balance = what makes up one commitment's called, collected and uncalled; capital_call or capital_distribution = what " \
                 "is done, what is left and what blocks it; missing_units or units_not_redeemed = why an investor has none; call_preview = what each investor would be " \
                 "called if a call were made (fund_id, percentage or amount); distribution_preview = what each would be paid (fund_id, income); approval = who approved " \
                 "a call or distribution, and when. A preview saves nothing. Ids come from a lookup, never a guess. Say the reason it returns; if it returns none, say the records do not give one.",
    parameters: {
      type: "object",
      properties: {
        about: { type: "string", description: "What to explain" },
        fund_id: { type: "integer", description: "The ratio kinds and the previews: the fund" },
        percentage: { type: "number", description: "call_preview: percent of commitments to call, e.g. 10" },
        amount: { type: "number", description: "call_preview: the whole amount to call, instead of a percentage, in full (100000000, not 10 crore)" },
        income: { type: "number", description: "distribution_preview: the income to pay out, in full" },
        face_value_for_redemption: { type: "number", description: "distribution_preview: capital to give back by redeeming units, in full" },
        name: { type: "string", description: "The ratio kinds: the ratio, e.g. TVPI or IRR" },
        end_date: { type: "string", description: "fund_ratio, investor_against_fund, missing_ratio: the as-of date, YYYY-MM-DD. Left out, the latest" },
        from_date: { type: "string", description: "ratio_change: the earlier date, YYYY-MM-DD. Left out, the one before the latest" },
        to_date: { type: "string", description: "ratio_change: the later date, YYYY-MM-DD. Left out, the latest" },
        capital_call_id: { type: "integer", description: "The call, from list_capital_calls" },
        capital_remittance_id: { type: "integer", description: "The investor's row in a call, from list_capital_remittances" },
        capital_distribution_id: { type: "integer", description: "The distribution, from list_capital_distributions" },
        capital_distribution_payment_id: { type: "integer", description: "The investor's row in a distribution, from list_capital_distribution_payments" },
        capital_commitment_id: { type: "integer", description: "The investor's commitment, from list_capital_commitments" },
        investor_name: { type: "string", description: "With a call, a distribution or a ratio: the investor, exactly as a lookup returned the name" },
        folio_id: { type: "string", description: "The investor's folio, instead of the name" },
        notice: { type: "string", description: "notice: call_notice (default) or payment_confirmation for a call; leave out for a distribution" }
      },
      required: %w[about]
    }
  }.freeze

  # add-jarvis-outbox D40 (phase 6): the four Outbox tools. They only DRAFT and PROPOSE; there is no tool that confirms or sends (D32). Ids come
  # from the server: a capital call the user may see, or the call_ref of a lookup Jarvis already made. Declared only for firms with the outbox
  # on (JarvisToolAllowlist drops them otherwise).
  OUTBOX = {
    "draft_capital_call_reminders" => {
      description: "Draft payment reminders for the investors who have not paid a capital call in full, into the Outbox. NOTHING is sent: the drafts wait " \
                   "for the user to approve them on screen. Pass the capital call's id (from list_capital_calls). Optionally investor_ids to remind only some, " \
                   "and a short note (no figures, links or contact details).",
      parameters: { type: "object",
                    properties: { capital_call_id: { type: "integer", description: "The id of the capital call, from a list_capital_calls lookup" },
                                  investor_ids: { type: "array", items: { type: "integer" }, description: "Only these investors (ids from a lookup); omit for everyone who owes" },
                                  note: { type: "string", description: "An optional short note added to the email, plain words only" } },
                    required: %w[capital_call_id] }
    },
    "draft_kyc_reminders" => {
      description: "Draft KYC reminders into the Outbox for the investors in an earlier list_investor_kycs lookup whose KYC is not complete. NOTHING is sent: " \
                   "the drafts wait for the user to approve them on screen. Pass the call_ref of that lookup.",
      parameters: { type: "object",
                    properties: { call_ref: { type: "string", description: "The call_ref of the list_investor_kycs lookup" },
                                  note: { type: "string", description: "An optional short note added to the email, plain words only" } },
                    required: %w[call_ref] }
    },
    "draft_kpi_report_reminders" => {
      description: "Draft reminders to portfolio companies that have not sent the KPI figures they were asked for, into the Outbox. NOTHING is sent: the drafts " \
                   "wait for the user to approve them on screen. Pass portfolio_company_ids to remind those companies about their latest unanswered request; " \
                   "omit it for every company that is past its due date.",
      parameters: { type: "object",
                    properties: { portfolio_company_ids: { type: "array", items: { type: "integer" }, description: "Only these companies (ids from a lookup)" },
                                  as_of: { type: "string", description: "Only the request for this period end, as YYYY-MM-DD" } } }
    },
    "list_outbox" => {
      description: "Read the Outbox: the drafts of a batch (or the newest drafts) with each one's status, re-checked now. Use it to know what is waiting, " \
                   "approved or sent. Pass batch_ref (like OB-7K2Q) to look at one batch.",
      parameters: { type: "object", properties: { batch_ref: { type: "string", description: "A batch reference such as OB-7K2Q; omit for the newest drafts" } } }
    },
    "propose_outbox_decision" => {
      description: "Propose what to do with the drafts of a batch, using the names as the user said them. It shows an Approve card on screen; YOU CANNOT approve or " \
                   "send: the user taps Approve and confirms with their passkey. send is the names to send, or [\"all\"] for every draft not named in hold or " \
                   "discard. said_count is how many the user said would be sent.",
      parameters: { type: "object",
                    properties: { batch_ref: { type: "string", description: "The batch reference you were told, such as OB-7K2Q" },
                                  send: { type: "array", items: { type: "string" }, description: "Investor names to send, or [\"all\"]" },
                                  hold: { type: "array", items: { type: "string" }, description: "Investor names to hold back for now" },
                                  discard: { type: "array", items: { type: "string" }, description: "Investor names to drop" },
                                  said_count: { type: "integer", description: "How many reminders the user said would be sent" } },
                    required: %w[batch_ref] }
    }
  }.freeze

  # add-jarvis-wow D65: the briefing, read aloud. No arguments.
  READ_BRIEFING = {
    name: "read_briefing",
    description: "Brief the user live: what needs them, what is coming up, money moved and what is going well, read as them. Call it when the user asks " \
                 "to be briefed. Plain \"brief me\" is window week (the last 7 days, the default); \"brief me since my last update\" is window last_brief. " \
                 "The full brief is drawn on screen. Say the verdict, the top needs and the good news, then say the rest is on " \
                 "screen. Never read the tables out. Read each amount from its _spoken field.",
    parameters: { type: "object", properties: { window: { type: "string", enum: %w[week last_brief] } } }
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

  # Jarvis reviews (docs/modules/ai/jarvis/jarvis_reviews_design.md): starts a review of one record the conversation already resolved. Not a lookup.
  START_REVIEW = {
    name: "start_review",
    description: "Start a review when the user asks to review, check over or look over one record (\"review Call 4\", \"review Arora Holdings\"). " \
                 "First find its id, then pass kind and that id, never a name: capital_call = a capital call (list_capital_calls), capital_distribution = a capital distribution (list_capital_distributions), investor = an LP / investor (resolve_investor), fund = a fund (with its ratios) (resolve_fund), fund_onboarding = a fund's investor onboarding (resolve_fund), fund_portfolio = a fund's portfolio (resolve_fund), portfolio_company = one portfolio company (resolve_portfolio_company), kpi_comparison = KPIs compared across portfolio companies (id = a fund, or no id for every company) (resolve_fund). The review is written in the background from " \
                 "facts the application worked out and appears as a card; you are told it started and never any figures. Never say what it will find, " \
                 "and never give an investment recommendation.",
    parameters: { type: "object",
                  properties: { kind: { type: "string", enum: JarvisReviewPack::KINDS, description: "What to review" },
                                id: { type: "integer", description: "The record's id, from list_capital_calls (or the matching lookup). Optional for kpi_comparison: a fund's id, or none for every company" },
                                kpis: { type: "array", items: { type: "string" }, description: "kpi_comparison only: standard KPI names to compare, e.g. Revenue, EBITDA. Default Revenue, EBITDA, Gross margin" } },
                  required: %w[kind] }
  }.freeze

  # A note or summary written from this sitting's answers (reviews design, "Note / summary skill"). Not a lookup, and nothing is sent anywhere.
  WRITE_NOTE = {
    name: "write_note",
    description: "Write a short draft note or summary of what was looked up in this sitting, when the user asks for a note, a summary, a write-up or " \
                 "\"summarise this\" (for investors, or for the investment committee or the team). Look things up first if this sitting has none. " \
                 "Pass about (the subject in the user's words, such as \"KPI performance\") and audience (investors, or internal for the IC or the team). " \
                 "The note is written in the background from the figures the application worked out and appears as a card; you are told it started and " \
                 "never any figures. It is a draft: nothing is sent. Never say what it will say, and never give an investment recommendation.",
    parameters: { type: "object",
                  properties: { about: { type: "string", description: "What the note is about, in the user's words" },
                                audience: { type: "string", enum: JarvisReviewPack::Note::AUDIENCES, description: "investors for an outside reader, internal for the IC or the team" } },
                  required: %w[about audience] }
  }.freeze

  DEEP_TOOLS = [DEEP_ANSWER, APPROVE_DEEP_DIVE, CANCEL_DEEP_DIVE, START_REVIEW, WRITE_NOTE].freeze

  # add-jarvis-wow phase 5 (D71–D73): what the page shows now, and the two "ghost" tools. The last two are offered on the floating window only
  # (D74); the runner refuses them on any other surface as well, because the browser could forge a call.
  CURRENT_PAGE = {
    name: "current_page",
    description: "Ask which screen the user is on right now and which record it shows. Call it when they say this, here or it after they have clicked " \
                 "to another page. It takes no arguments."
  }.freeze

  NAVIGATE_TO = {
    name: "navigate_to",
    description: "Open a record in a new browser tab. Only a record a lookup in this conversation returned: pass its type and the id from that lookup. " \
                 "This is the only way to open a record: never say a record is open unless this tool said it is opening it. " \
                 "Say what you are opening; never say you clicked or typed anything.",
    parameters: {
      type: "object",
      properties: {
        type: { type: "string", enum: JarvisNavigation::TYPES.keys, description: "The kind of record" },
        id: { type: "integer", description: "The record's id, from an earlier lookup" }
      },
      required: %w[type id]
    }
  }.freeze

  # Built when read (it lists config/jarvis_highlights.yml)
  def self.highlight_declaration
    { name: "highlight",
      description: "Draw a ring for a few seconds around one named thing on the page the user is on. Use only a key listed here for that kind of page " \
                   "(#{JarvisHighlights.description_lines.join(' | ')}). Say what you are pointing at; never say you clicked or typed anything.",
      parameters: { type: "object", properties: { key: { type: "string", description: "One key from the list for the page type" } }, required: %w[key] } }
  end

  # @param user [User]
  # @param entity [Entity]
  # @param surface [String] inline, floating or stage (D74)
  # @return [Array<Hash>]
  def self.for(user:, entity:, surface: nil)
    tools = JarvisToolAllowlist.tools_for(user: user, entity: entity).values
    # The same tools on every surface (owner, Dec 19, 2026: "All jarvis should work the same"); surface is kept for callers
    ghost = [NAVIGATE_TO, highlight_declaration]
    lookups = tools.map { |tool| tool.name == "read_briefing" ? READ_BRIEFING : { name: tool.name, description: words_for(tool), parameters: clean(tool.parameters_schema) } }
    (lookups + [SHOW_TABLE, SHOW_CHART, SHOW_KPIS, BUILD_DECK, EXPLAIN_LAST_ANSWER, *DEEP_TOOLS, CURRENT_PAGE, *ghost]).map { |declaration| declaration.merge(behavior: WAIT) }
  end

  # The descriptions are shared with the Support Assistant and /mcp, which have these two lookups. Jarvis does not: its own do the same work
  OURS_INSTEAD = { "list_documents" => "find_documents", "list_account_entries" => "investor_positions (view capital_account)" }.freeze

  # An MCP lookup in its short form (McpOntology::Tool#brief_description); Jarvis's own tools as they are written here
  def self.words_for(tool)
    words = McpOntology.tools[tool.name]&.brief_description(returns: !JarvisFieldMeanings.beside_the_answer?) || tool.description
    words.gsub(/\b(#{OURS_INSTEAD.keys.join('|')})\b/, OURS_INSTEAD)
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
