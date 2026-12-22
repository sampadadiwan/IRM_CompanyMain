# frozen_string_literal: true

# The "Brief me" morning brief, built live as the user (docs/modules/ai/jarvis/jarvis_brief_me_design.md). Each section in jarvis_brief/
# reads through the user's own Pundit scope and drops flags, tiles and table rows on a shared JarvisBrief::Context; this class puts them in
# order and returns the hash the card draws (`layout` and `flags` are the shapes JarvisReviewLayout and the review flags already use).
#
# Open items (overdue, expired, coming up) are always live. The WINDOW only decides which news counts: "week" (default, the last 7 days, so a
# second brief never says nothing changed) or "last_brief" (since the user's marker, JarvisBriefingInbox.since_for). Under "week", things
# that arrived after the marker carry "new" => true. Read only: moving the marker is the caller's job (mark_heard with "through").
module JarvisBrief
  WINDOWS = %w[week last_brief].freeze
  SECTIONS = %w[OverdueCalls UnverifiedMoney Kycs Distributions ComplianceDuties Deadlines MyWork Documents MoneyMoved GoingWell DataIssues ComingUp PortfolioNeeds Portfolio].freeze
  TILE_ORDER = %i[overdue money kycs due documents kpis].freeze
  SEVERITY_ORDER = %w[high medium low info].freeze
  NEEDS_SPOKEN = 3
  GOOD_SPOKEN = 2
  ASKS = 5

  class << self
    # @param user [User]
    # @param session [JarvisSession, nil] unused for now; the caller moves the marker with `through`
    # @param window [String] "week" or "last_brief"
    # @return [Hash] string keys, every value already formatted
    def for(user, session: nil, window: "week")
      window = "week" unless WINDOWS.include?(window.to_s)
      ctx = JarvisBrief::Context.new(user, window.to_s)
      SECTIONS.each { |name| "JarvisBrief::#{name}".constantize.call(ctx) }
      assemble(ctx)
    end

    private

    def assemble(ctx)
      ranked = ctx.flags.each_with_index.sort_by { |flag, index| [SEVERITY_ORDER.index(flag["severity"]), index] }
      flags = ranked.map(&:first)
      needs = ranked.select { |flag, _| flag["kind"] == "issue" }
      money_in = ctx.tiles[:money]&.[](1)
      layout = layout_of(ctx, needs, money_in)
      since = stamp(ctx.window_start)
      { "since" => since, "through" => ctx.now.iso8601, "firm" => ctx.user.entity&.name.to_s, "window" => ctx.window,
        "window_words" => ctx.week? ? "this week" : "since your last brief, #{since}",
        "layout" => layout.to_h, "flags" => flags, "ask_next" => (ctx.asks + ctx.more_asks).uniq.first(ASKS),
        "spoken" => spoken(ctx, ranked, money_in), "empty" => empty?(ctx), "brief" => true,
        "amounts" => ctx.amounts.map { |text, (amount, currency)| { "text" => text, "amount" => amount.to_s, "currency" => currency } } }
    end

    def layout_of(ctx, needs, money_in)
      layout = JarvisReviewLayout.new
      layout.verdict(verdict(ctx, needs.size, money_in, needs.map { |_, index| ctx.shorts[index] }), tone: tone(needs.map(&:first)))
      TILE_ORDER.filter_map { |key| ctx.tiles[key] }.each { |label, value, opts| layout.tile(label, value, **opts) }
      # What needs attention in the portfolio is drawn first
      %i[needs coming_up money portfolio].each do |key|
        table = ctx.tables[key] or next
        layout.table(table[:title], table[:columns], table[:rows], total: table[:total])
      end
      layout
    end

    def verdict(ctx, needs, money_in, shorts)
      head = if needs.zero?
               "Nothing needs you today."
             else
               "#{needs} #{'thing'.pluralize(needs)} #{needs == 1 ? 'needs' : 'need'} you today: #{shorts.first(NEEDS_SPOKEN).to_sentence}#{", plus #{needs - NEEDS_SPOKEN} more on screen" if needs > NEEDS_SPOKEN}."
             end
      if money_in
        "#{head} #{money_in} came in #{ctx.week? ? 'this week' : 'since your last brief'}."
      else
        head
      end
    end

    def tone(issue_flags)
      return "bad" if issue_flags.any? { |flag| flag["severity"] == "high" }

      issue_flags.any? ? "warn" : "good"
    end

    def spoken(ctx, ranked, money_in)
      issues = ranked.select { |flag, _| flag["kind"] == "issue" }
      good = ranked.select { |flag, _| flag["kind"] == "good" }
      said = issues.first(NEEDS_SPOKEN) + good.first(GOOD_SPOKEN)
      { "verdict" => verdict(ctx, issues.size, money_in, issues.map { |_, i| ctx.shorts[i] }), "needs" => issues.first(NEEDS_SPOKEN).map { |flag, _| flag["text"] },
        "good" => good.first(GOOD_SPOKEN).map { |flag, _| flag["text"] }, "money_in" => money_in, "more_on_screen" => [ranked.size - said.size, 0].max }.compact
    end

    # Nothing to say at all: the card says "All clear"
    def empty?(ctx) = ctx.flags.empty? && ctx.tiles.empty? && ctx.tables.empty?

    def stamp(time) = "#{JarvisReviewFormat.date(time)} #{time.strftime('%H:%M')}"
  end
end
