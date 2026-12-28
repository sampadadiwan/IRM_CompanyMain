# frozen_string_literal: true

# The lookups Jarvis answers itself instead of through an MCP tool: three name resolvers and "what changed". Each looks like
# a bridge tool (name, description, parameters_schema, execute) so the allowlist, the declarations and the runner treat them
# as lookups: counted, recorded, cached and repeated by call_ref. `check` is asked first, so a bad argument is answered without
# using up one of the session's lookups.
#
# execute answers { "data" => what the model gets, "rows" => what the table and chart draw from, "words" => optional sentence that replaces data }
module JarvisLookupTools
  RESOLVERS = { "resolve_investor" => "investor", "resolve_fund" => "fund", "resolve_portfolio_company" => "portfolio_company" }.freeze
  NAMES = [*RESOLVERS.keys, "what_changed", "search_user_guides"].freeze

  # One tool of the four
  class Tool
    attr_reader :name

    def initialize(name, user, session)
      @name = name
      @user = user
      @session = session
    end

    def description = JarvisToolDeclarations::LOOKUPS.fetch(name)[:description]
    def parameters_schema = JarvisToolDeclarations::LOOKUPS.fetch(name)[:parameters].deep_stringify_keys

    # @return [String, nil] why the arguments are no good, in words the model can act on
    def check(args)
      allowed = parameters_schema["properties"].keys
      unknown = args.keys - allowed
      return "unknown argument: #{unknown.join(', ')}. Allowed: #{allowed.join(', ')}" if unknown.any?

      return JarvisGuideSearch.check(args["keywords"], open: args["open"]) if name == "search_user_guides"

      RESOLVERS.key?(name) ? check_name(args["name"].to_s.strip) : check_since(args["since"])
    end

    def execute(**args)
      args = args.stringify_keys
      return JarvisGuideSearch.call(args["keywords"].to_s.strip, open: args["open"]) if name == "search_user_guides"

      RESOLVERS.key?(name) ? resolve(args["name"].to_s.strip) : briefing(args["since"])
    end

    private

    def check_name(text)
      return "name is required" if text.empty?

      "name is too long (at most #{JarvisNameResolver::NAME_MAX} characters)" if text.length > JarvisNameResolver::NAME_MAX
    end

    def check_since(text)
      return nil if text.blank?

      JarvisBriefing.call(user: @user, since: text.to_s) && nil
    rescue ArgumentError => e
      e.message
    end

    def resolve(text)
      found = JarvisNameResolver.call(user: @user, kind: RESOLVERS.fetch(name), name: text, page: JarvisPageScope.active(@session))
      { "data" => found.deep_stringify_keys, "rows" => (found[:matches].presence || found[:nearest]).map(&:stringify_keys) }
    end

    def briefing(text)
      result = JarvisBriefing.call(user: @user, since: text.presence, previous_session_at: previous_session_at)
      since = "#{I18n.l(result[:since].to_date)} #{result[:since].strftime('%H:%M')}"
      rules = JarvisHouseRule.for_session(@session)
      kinds = result[:kinds].map do |kind|
        # E182 — each currency's total said in the firm's style ("3.1 crore rupees and 1.2 lakh dollars")
        spoken = kind[:amounts]&.map { |amount, currency| JarvisSpokenMoney.say(amount, currency, style: rules.amount_style, decimals: rules.spoken_decimals) }
        kind.except(:amounts).compact.transform_keys(&:to_s).merge("names" => kind[:names], "total_spoken" => spoken&.join(" and ")).compact
      end
      data = { "since" => since, "clamped" => result[:clamped] && "limited to #{result[:clamped]}", "kinds" => kinds }.compact
      rows = kinds.map { |kind| { "kind" => kind["kind"], "count" => kind["count"], "total" => kind["total"].to_s, "newest" => kind["names"].join("; ") } }
      # (every row carries every column: the table's columns are the first row's, so a payments total must not depend on row order)
      words = "Nothing new since #{since}#{" (limited to #{result[:clamped]})" if result[:clamped]}" if kinds.all? { |kind| kind["count"].zero? }
      { "data" => data, "rows" => rows, "words" => words }
    end

    # The start of the user's session before this one
    def previous_session_at
      JarvisSession.where(user_id: @user.id).where.not(id: @session.id).where(created_at: ...@session.created_at).maximum(:created_at)
    end
  end

  # @return [Hash{String => Tool}]
  def self.for(user:, session:)
    NAMES.index_with { |name| Tool.new(name, user, session) }
  end
end
