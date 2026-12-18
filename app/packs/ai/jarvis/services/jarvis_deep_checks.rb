# frozen_string_literal: true

# Runs the answer checks of a finished deep run in their fixed order (add-jarvis-slow-brain design ⑦) and stores what they found on the
# run, so delivery (the card, the voice) shows only checked fields:
#
#   1 filter     already done by the engine before the answer was saved (SupportAssistantAnswerFilter)
#   2 parse      JarvisDeepAnswer          Spoken, key points, key figures, verdict
#   3 figures    JarvisFigureVerifier      verified / not_verified, against the run's own lookups
#   4 evidence   JarvisEvidenceCheck       one no-tools call; failure -> points "not_checked" AND Spoken replaced (E366)
#   5 spoken     JarvisSpokenCheck         <= 3 sentences, <= 2 figures, each a verified key figure
#
# A failing check never fails the run: the answer was already saved and is shown whole; what cannot be checked is shown as such. The
# access reply is the whole answer on both brains (X324).
module JarvisDeepChecks
  module_function

  # @param run [JarvisDeepRun] done or finishing; its lookups' results are still in Redis
  # @param answer [String] the saved (filtered) answer
  # @return [JarvisDeepRun] the run with spoken_text, key_points, key_figures and verdict written
  def call(run, answer)
    parsed = JarvisDeepAnswer.parse(answer)
    if parsed.access_reply
      run.update_columns(spoken_text: parsed.spoken, key_points: [], key_figures: [], verdict: nil)
      return run
    end

    figures = JarvisFigureVerifier.verify(parsed.key_figures, run)
    evidence = JarvisEvidenceCheck.call(parsed.key_points, run, model: run.model)
    spoken = evidence.failed ? JarvisDeepAnswer::FALLBACK_SPOKEN : JarvisSpokenCheck.call(parsed.spoken, figures)
    run.update_columns(spoken_text: spoken, key_points: evidence.points, key_figures: figures, verdict: parsed.verdict&.truncate(80))
    run
  rescue StandardError => e
    Rails.logger.error("[JarvisDeepChecks] run=#{run.id} checks failed: #{e.class}")
    run.update_columns(spoken_text: JarvisDeepAnswer::FALLBACK_SPOKEN, key_points: [], key_figures: [])
    run
  end
end
