# frozen_string_literal: true

# A review run, start to finish (reviews design §2). Called by JarvisDeepRunJob for a run whose profile is "review":
#
#   1 model     JarvisSlowBrainModel.for(profile: :review): Gemini 3.8 Flash on the firm's own key, or no review. Asked again here:
#               the key may have gone since the run was queued
#   2 pack      JarvisReviewPack, as the run's user, by the id in page_ref. A record the user cannot see: failed, not_found
#   3 writer    JarvisReviewWriter, one call, no tools, no retry on another model
#   4 verify    JarvisReviewVerifier, fact by fact; what fails is marked "not checked" and never spoken
#   5 store     spoken_text (only verified figures) and the whole review on the run (key_figures), for the card and the page
#
# A failing step ends the run with a fixed failure key (JarvisDeepRun::FAILURES); the run is never retried, because a retry asks the
# model again and double-bills the firm.
module JarvisReviewRunner
  module_function

  # @param run [JarvisDeepRun] running, profile review
  # @param on_step [#call, nil] gets each step's label (progress card, cancel check)
  # @return [String, nil] a failure key, or nil when the review is stored
  def call(run, on_step: nil)
    return "no_model" unless JarvisSlowBrainModel.for(run.entity, profile: :review)

    ref = run.page_ref.to_h.stringify_keys["review"].to_h.stringify_keys
    pack = JarvisReviewPack.build(kind: ref["kind"], id: ref["id"], user: run.user, on_step: on_step, options: ref.slice("kpis"))
    return "not_found" unless pack

    on_step&.call("Writing the review")
    raise JarvisDeepRun::Cancelled if run.cancel_requested?

    # From here the run costs the firm money (it counts against the limit even if cancelled)
    run.update_columns(model_started_at: Time.current)
    written = JarvisReviewWriter.call(pack, run)
    raise JarvisDeepRun::Cancelled if run.cancel_requested?

    on_step&.call("Checking every figure against the facts")
    result = JarvisReviewVerifier.call(written, pack)
    run.update_columns(spoken_text: result.review["spoken"], key_figures: result.review, key_points: [], needs_review: result.unchecked.positive?)
    nil
  rescue JarvisReviewWriter::Failed => e
    e.key
  end
end
