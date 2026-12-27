# frozen_string_literal: true

# Did Jarvis answer without looking anything up, when it should have? Then it is sent back once to look (jarvis_controller.js lookAgain).
#
# Why it exists (spoken test, Dec 21, 2026): "What's our IRR on it?" was answered with 34.6% and 47.9%, dated and per fund, and no lookup had
# returned either (they are 45.5% and 60.1%). The instructions already forbid that, so wording alone cannot prevent it. Three cases, and only for a
# turn that ran no lookup of its own:
#   invented   it said a percentage or an amount that nothing in this sitting gave it: no lookup, no earlier answer that was checked, no deep dive or
#              review, and not the user
#   not drawn  it was asked to show something, or said that it had, and drew nothing: "I have reloaded the table on your screen" (Dec 21, 2026)
#   no facts   it was asked why, or what looks wrong, about portfolio companies or a fund's calls, notices, ratios and balances, and gave no
#              figure at all
#
# The turn's text comes from the browser and may be forged (design R6). The worst a forged text can do is make the user's own Jarvis look again.
module JarvisAnswerGuard
  # What the browser puts before the text, so that the second answer is never itself sent back
  MARK = "App check:"
  PORTFOLIO_TOOLS = %w[compare_portfolio_kpis list_portfolio_kpis list_kpi_reports company_submissions check_papers_against_kpis promises_and_results explain_margin_change
                       prepare_board_meeting compare_portfolio_holdings check_fund_limits list_portfolio_holdings companies_needing_attention
                       compare_value_with_trading value_by_kpi_result board_requests compare_kpi_against_kpi get_portfolio_company_snapshot list_valuations list_fund_ratios fund_performance].freeze
  PORTFOLIO_WORDS = /\b(kpis?|revenue|sales|ebitda|pat|profit|margin|budget|cash|portfolio compan|multiples?\b|moic|irr|valuations?\b|valued|(write|wrote|written|mark|marked)\b.{0,20}\b(down|off|up)\b)/i

  # What `explain` can answer. "Why hasn't Vridhi's notice gone out?" can be answered with no figure, but not with no lookup
  FUND_WORDS = /\b(capital calls?|drawdowns?|remittances?|notices?|distributions?|payouts?|tvpi|dpi|rvpi|uncalled|commitments?|dry powder|call \d+)\b/i

  # "I don't see the table", "print it out", "show me that again"
  ASKED_TO_SEE = /\b(show|see|print|display|draw|pull up|put)\b.*\b(table|chart|graph|it|that|them|this|screen|again)\b|\b(table|chart|graph)\b.*\b(gone|missing|where|again|disappeared)\b/i
  SAID_IT_DREW = /\b(reloaded|redrawn|displayed|shown|showing|pulled up|on (your|the) screen)\b/i
  # Said of something it cannot do, or was asked not to
  NOT_DRAWN = /\b(cannot|can't|unable|not able|no (table|chart))\b[^.]*\b(show|display|draw|print|open)\b(?!.*\b(reloaded|redrawn|have (displayed|shown))\b)/i

  EXPLAIN_IT = "#{MARK} you answered without a lookup. Find the record's id with a list lookup, call explain for it now, then answer with the reason it gives. " \
               "If it gives none, say that the records do not give one. Do not offer to dig deeper.".freeze

  # look_again: what the model is told, nil when the answer stands. notes: the invented figures, in JarvisFigureCheck's form
  Verdict = Struct.new(:look_again, :notes)
  FINE = Verdict.new(nil, []).freeze

  module_function

  # @param turn [JarvisTurn] not saved yet; question_type is the server's own
  # @return [Verdict]
  def call(turn)
    return FINE if turn.heard_text.to_s.start_with?(MARK) || turn.lookups.exists?

    # A sitting is capped at its lookup limit, so this stays one small read
    earlier = JarvisLookup.where(jarvis_session_id: turn.jarvis_session_id, turn_seq: ...turn.turn_seq, outcome: "ok").order(:id).pluck(:tool_name, :figures)
    # The first question of a sitting counts too: a figure said before anything was looked up can only come from memory
    invented = given_elsewhere?(turn) ? [] : not_looked_up(turn, earlier.flat_map(&:last).compact.map(&:to_f))
    return Verdict.new(invented_words(invented), invented) if invented.any?

    unseen = not_drawn(turn)
    return Verdict.new(unseen, []) if unseen
    return FINE unless turn.question_type == "C" && no_figure?(turn.spoken_text)

    # The question's own words decide before the sitting's last lookup does: "why is TVPI down?" after a look at Kirana is about the fund
    return Verdict.new(EXPLAIN_IT, []) if turn.heard_text.to_s.match?(FUND_WORDS)
    return FINE unless portfolio?(turn, earlier.last&.first)

    Verdict.new("#{MARK} you answered without a lookup. Make the lookups for that question now, then answer it with the figures that moved, or that are " \
                "unapproved or missing. Do not offer to dig deeper.", [])
  end

  # A turn with no tool call drew nothing, whatever it said. Only where there is something to draw again; a review or an Outbox card has its own place
  def not_drawn(turn)
    return unless turn.heard_text.to_s.match?(ASKED_TO_SEE) && turn.spoken_text.to_s.match?(SAID_IT_DREW) && !turn.spoken_text.to_s.match?(NOT_DRAWN)

    last = JarvisLookup.where(jarvis_session_id: turn.jarvis_session_id, turn_seq: ...turn.turn_seq, outcome: "ok", row_count: 1..)
                       .where("tool_name LIKE 'list\\_%' OR tool_name LIKE 'compare\\_%' OR tool_name IN ('companies_needing_attention', 'value_by_kpi_result', 'board_requests')").order(:id).last
    return unless last

    "#{MARK} you said it is on screen, but you drew nothing in that answer, and the earlier table is folded away. Call show_table now with call_ref " \
      "#{last.call_ref}, then say in a few words that it is there now."
  end

  # A deep dive, a review or a note puts figures on screen that are in no lookup of the sitting. Told that they came from nowhere, Jarvis would
  # take back a figure that is right, so the check stands aside
  def given_elsewhere?(turn)
    JarvisDeepRun.exists?(jarvis_session_id: turn.jarvis_session_id)
  end

  # Figures that no lookup of the sitting returned. One the user said ("is it over 40 percent?") may be repeated
  def not_looked_up(turn, known)
    said = figures_in(turn.heard_text)
    # "Some report in crores, others in millions" names units, not amounts
    amounts = figures_in(turn.spoken_text).reject { |figure| figure[:value].zero? || figure[:phrase].match?(/\A(0|zero)\b/) || JarvisSpokenNumber::SCALES.key?(figure[:phrase]) }
    amounts.reject { |figure| (known + said.pluck(:value)).any? { |number| JarvisFigureCheck.close?(figure, number) } }
           .map { |figure| { "phrase" => figure[:phrase], "value" => figure[:value], "hedged" => figure[:hedged], "matched" => nil, "ok" => false } }
  end

  def figures_in(text) = JarvisSpokenNumber.scan(text) + JarvisSpokenNumber.percentages(text)

  def no_figure?(text) = figures_in(text).empty?

  def portfolio?(turn, last_tool) = PORTFOLIO_TOOLS.include?(last_tool) || turn.heard_text.to_s.match?(PORTFOLIO_WORDS)

  def invented_words(invented)
    "#{MARK} you said #{invented.pluck('phrase').first(5).join(', ')}, which you did not look up. Look it up now and give the figure. If it differs from what you said, say plainly that the one before was wrong."
  end
end
