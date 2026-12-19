# frozen_string_literal: true

# `read_briefing`: the Jarvis read tool behind "Brief me" (add-jarvis-wow D65, reworked Dec 19, 2026: docs/modules/ai/jarvis/jarvis_brief_me_design.md).
# Like the console's own lookups (JarvisLookupTools) it looks like a bridge tool - name, description, parameters_schema, execute - so the
# allowlist, the declarations and the runner treat it as a lookup: counted, recorded and repeated by call_ref.
#
# execute answers the runner's own-tool shape: { "data" =>, "rows" =>, "words" =>, "screen_html" =>, "slot" => }. The brief is built live
# as the user (JarvisBrief) and drawn as a card in the deep slot; the model gets only the short spoken hash (verdict, top needs, good news),
# never the card. Reading it moves the "since your last brief" marker (D62) to the moment the brief was built, whichever window was read.
#
# @see docs/modules/ai/jarvis/jarvis_brief_me_design.md
module JarvisBriefingTool
  NAME = "read_briefing"

  class Tool
    attr_reader :name

    def initialize(user, session)
      @name = NAME
      @user = user
      @session = session
    end

    def description = JarvisToolDeclarations::READ_BRIEFING[:description]

    def parameters_schema
      { "type" => "object",
        "properties" => { "window" => { "type" => "string", "enum" => JarvisBrief::WINDOWS,
                                        "description" => "week (default): the last 7 days. last_brief: only since the user's last brief." } } }
    end

    # One optional argument, `window`; anything else is refused rather than ignored
    def check(args)
      return "read_briefing takes only window (week or last_brief)" unless (args.keys - ["window"]).empty?

      "window must be week or last_brief" if args.key?("window") && JarvisBrief::WINDOWS.exclude?(args["window"])
    end

    def execute(**args)
      brief = JarvisBrief.for(@user, session: @session, window: args["window"].presence || "week")
      JarvisBriefingInbox.mark_heard(@session, Time.zone.iso8601(brief["through"])) if @session.persisted?
      words = "All clear #{brief['window_words']}. Nothing needs the user." if brief["empty"]
      { "data" => brief["spoken"], "rows" => [], "words" => words,
        "screen_html" => ApplicationController.render(partial: "jarvis/brief_card", locals: { brief: brief, print: false }),
        "slot" => "deep" }.compact
    end
  end

  # @return [Hash{String => Tool}]
  def self.for(user:, session:)
    { NAME => Tool.new(user, session) }
  end
end
