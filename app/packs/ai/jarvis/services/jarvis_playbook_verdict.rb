# frozen_string_literal: true

# Holds the answer's verdict to the checklist (add-jarvis-slow-brain D39, X321). The model writes one line,
# "**Verdict:** No subscribed contact [c2]"; it stands only when the words are on the checklist's list AND it cites one of the
# checklist's own lookups. Anything else becomes "Can't tell" and the run is marked for review. Phase 5 parses the rest of the answer.
module JarvisPlaybookVerdict
  CANT_TELL = "Can't tell"
  LINE = /^\W*verdict\W*:\W*(?<words>[^\[\n]+?)\s*(?:\[(?<refs>c\d+(?:\s*,\s*c\d+)*)\])?\s*$/i

  Outcome = Struct.new(:verdict, :needs_review, keyword_init: true)

  module_function

  # @param answer [String] the saved answer
  # @param result [JarvisPlaybookRunner::Result] a checklist that ran
  # @return [Outcome]
  def check(answer, result)
    match = LINE.match(answer.to_s)
    verdict = match && result.playbook.verdict_named(match[:words])
    cited = match && match[:refs].to_s.split(",").map(&:strip)
    checks = result.reads.map(&:ref)
    return Outcome.new(verdict: verdict, needs_review: false) if verdict && verdict != CANT_TELL && cited.intersect?(checks)
    return Outcome.new(verdict: CANT_TELL, needs_review: false) if verdict == CANT_TELL

    Outcome.new(verdict: CANT_TELL, needs_review: true)
  end
end
