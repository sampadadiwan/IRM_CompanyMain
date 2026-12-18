# frozen_string_literal: true

# Do the figures Jarvis SPOKE appear in what the server looked up for that turn? (design R4, D6)
#
# Reads the figures out of the spoken text the way people say them (JarvisSpokenNumber: digits, number words, "point", "and a half",
# lakh / crore / million / billion, Hindi करोड़ / लाख) and compares each with the figures stored on the turn's lookups: within 1%,
# or, when the speaker hedged ("about four crore"), within half the unit they stated, or 1%, whichever is wider (design D19).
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
    looked_up = turn.lookups.pluck(:figures).flatten.compact.map(&:to_f)
    return Result.new("none", nil) if spoken.empty? || looked_up.empty?

    notes = spoken.map { |figure| note(figure, looked_up) }
    Result.new(notes.all? { |entry| entry["ok"] } ? "ok" : "mismatch", notes.first(MAX_NOTES))
  end

  def note(figure, looked_up)
    matched = looked_up.min_by { |known| (figure[:value] - known).abs }
    close = matched && close?(figure, matched)
    { "phrase" => figure[:phrase], "value" => figure[:value], "hedged" => figure[:hedged], "matched" => (matched if close), "ok" => close ? true : false }
  end

  def close?(figure, known)
    allowed = [known.abs, 1].max * TOLERANCE
    allowed = [allowed, figure[:unit] / 2.0].max if figure[:hedged]
    (figure[:value] - known).abs <= allowed
  end
end
