# frozen_string_literal: true

# `read_briefing`: the Jarvis read tool that reads the user's briefing aloud (add-jarvis-wow D65). Like the console's own lookups
# (JarvisLookupTools) it looks like a bridge tool - name, description, parameters_schema, execute - so the allowlist, the declarations
# and the runner treat it as a lookup: counted, recorded, cached (the table can draw its rows) and repeated by call_ref.
#
# execute answers the runner's own-tool shape: { "data" =>, "rows" =>, "words" =>, "more" => }. The model hears the first SPOKEN lines
# (each money value gets its `_spoken` words from the runner) and "N more on screen"; the cache keeps every listed line. Reading it
# is what marks it heard (D62): the session's briefed_through moves to the newest event of the set, so the next panel open shows no card
# and a second "brief me" says "Nothing new since <that time>" (E417).
#
# @see openspec/changes/add-jarvis-wow/design.md (D62, D65)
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
    def parameters_schema = { "type" => "object", "properties" => {} }

    # It takes no arguments; anything the model adds is refused rather than ignored
    def check(args)
      "read_briefing takes no arguments" if args.any?
    end

    def execute(**)
      result = JarvisBriefingInbox.for(@user, limit: JarvisBriefingInbox::LIST)
      return { "data" => [], "rows" => [], "words" => "Nothing new since #{stamp(result[:since])}." } if result[:items].empty?

      JarvisBriefingInbox.mark_heard(@session, result[:through]) if @session.persisted?
      rows = result[:items].pluck(:row)
      more = result[:total] - JarvisBriefingInbox::SPOKEN
      { "data" => rows.first(JarvisBriefingInbox::SPOKEN), "rows" => rows, "since" => stamp(result[:since]),
        "more" => ("#{more} more on screen" if more.positive?) }.compact
    end

    private

    def stamp(time) = "#{I18n.l(time.to_date)} #{time.strftime('%H:%M')}"
  end

  # @return [Hash{String => Tool}]
  def self.for(user:, session:)
    { NAME => Tool.new(user, session) }
  end
end
