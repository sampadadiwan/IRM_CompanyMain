# frozen_string_literal: true

# Do the figures Jarvis SPOKE appear in what the server looked up for that turn? (design R4, D6)
#
# Reads the figures out of the spoken text the way people say them (JarvisSpokenNumber: digits, number words, "point", "and a half",
# lakh / crore / million / billion, Hindi करोड़ / लाख) and compares each with the figures stored on the lookups of that turn and the one before: within 1%,
# or, when the speaker hedged ("about four crore") or gave decimals ("2.9 crore" for 2.94), within half the unit they stated, or 1%,
# whichever is wider (design D19). Sizes are compared, not signs: "a loss of 1.28 crore" and "6.3 crore short" are how -1.28 and -6.3 are
# said, so a loss read out as a profit is NOT caught here.
#
#   "ok"        every spoken figure matches a looked-up figure
#   "mismatch"  at least one spoken figure matches none — flagged for review ("spoken figure not found in lookups")
#   "none"      no figure was spoken, or the turn made no lookup
#
# Not figures: small plain numbers ("7 investors", "17 December", "2026") — counts are the model's own words, and a year
# or a date would flag a correct answer. A review reads those in the turn text.
#
# The notes explain the verdict on the activity screen: each spoken figure, whether it was hedged, and which looked-up figure it matched.
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (card ⑦)
# @see openspec/changes/add-jarvis-console/design.md (D19)
module JarvisFigureCheck
  TOLERANCE = 0.01
  MAX_NOTES = 20

  Result = Struct.new(:check, :notes)

  module_function

  # @param turn [JarvisTurn]
  # @return [Result] check "ok", "mismatch" or "none"; notes: [{ "phrase", "value", "hedged", "matched" (nil when none), "ok" }] (nil for "none")
  def call(turn)
    spoken = JarvisSpokenNumber.scan(turn.spoken_text)
    # The turn before counts too: "why did it go negative?" repeats the figure just looked up for "how is Tandoor doing?"
    looked_up = JarvisLookup.where(jarvis_session_id: turn.jarvis_session_id, turn_seq: (turn.turn_seq - 1)..turn.turn_seq).pluck(:figures).flatten.compact.map(&:to_f)
    return Result.new("none", nil) if spoken.empty? || looked_up.empty?

    notes = spoken.map { |figure| note(figure, looked_up) }
    Result.new(notes.all? { |entry| entry["ok"] } ? "ok" : "mismatch", notes.first(MAX_NOTES))
  end

  def note(figure, looked_up)
    matched = looked_up.min_by { |known| gap(figure, known) }
    close = matched && close?(figure, matched)
    { "phrase" => figure[:phrase], "value" => figure[:value], "hedged" => figure[:hedged], "matched" => (matched if close), "ok" => close ? true : false }
  end

  def close?(figure, known)
    allowed = [known.abs, 1].max * TOLERANCE
    # Rounded to the decimals it was said with; "4 crore" for 4.3 is still a mismatch unless it was hedged
    allowed = [allowed, figure[:unit] / 2.0].max if figure[:hedged] || figure[:phrase].match?(/\d\.\d/)
    gap(figure, known) <= allowed
  end

  def gap(figure, known)
    (figure[:value].abs - known.abs).abs
  end
end
