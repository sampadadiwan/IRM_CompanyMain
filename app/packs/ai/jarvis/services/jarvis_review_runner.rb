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
    # Only the kinds that take more than an id get extra arguments: a note is built from this sitting's lookups, a KPI comparison
    # takes the standard KPI names asked for
    extra = case ref["kind"]
            when "note" then { session: run.jarvis_session, about: ref["about"], audience: ref["audience"] }
            when "kpi_comparison" then { options: ref.slice("kpis") }
            else {}
            end
    pack = JarvisReviewPack.build(kind: ref["kind"], id: ref["id"], user: run.user, on_step: on_step, **extra)
    return "not_found" unless pack

    on_step&.call("Writing the review")
    raise JarvisDeepRun::Cancelled if run.cancel_requested?

    # From here the run costs the firm money (it counts against the limit even if cancelled)
    run.update_columns(model_started_at: Time.current)
    written = JarvisReviewWriter.call(pack, run)
    raise JarvisDeepRun::Cancelled if run.cancel_requested?

    on_step&.call("Checking every figure against the facts")
    result = JarvisReviewVerifier.call(written, pack)
    unchecked = pack.kind == "note" ? note_header(result.review, written, pack) : result.unchecked
    result.review["changed"] = JarvisReviewChanges.call(run, result.review) unless pack.kind == "note"
    run.update_columns(spoken_text: result.review["spoken"], key_figures: result.review, key_points: [], needs_review: unchecked.positive?)
    nil
  rescue JarvisReviewWriter::Failed => e
    e.key
  end

  # A note's title (the writer's, only when it holds no figure the facts do not back and no promise or recommendation), its "Data as of" line
  # (Ruby's, never the writer's) and the draft mark. A note also never forecasts, promises or recommends anywhere: a paragraph, question or next
  # step that does is marked not checked (the verifier's check is narrower). An investor note has no questions or next steps.
  # @return [Integer] how many paragraphs, questions and next steps are not checked
  def note_header(review, written, pack)
    numbers = pack.facts.flat_map { |fact| JarvisReviewNumbers.fact_numbers(fact) }
    dates = pack.facts.flat_map { |fact| JarvisReviewNumbers.fact_dates(fact) }
    title = written["title"].to_s.squish.truncate(80)
    title = "Note on #{pack.about.presence || 'these answers'}".truncate(80) if title.blank? || JarvisReviewVerifier.unbacked(title, numbers, dates) || JarvisReviewPack::Note.forbidden?(title)
    review["note"] = { "title" => title, "audience" => pack.audience, "about" => pack.about, "data_as_of" => pack.data_as_of, "draft" => true, "used" => pack.used }
    review["questions"] = review["next_steps"] = [] if pack.audience == "investors"
    items = review["sections"].flat_map { |section| section["findings"] } + review["questions"] + review["next_steps"]
    items.each do |item|
      next unless JarvisReviewPack::Note.forbidden?(item["text"])

      item.merge!("state" => "not_checked", "reason" => "recommendation")
    end
    review["spoken"] = "The draft note is ready. Check it before sending." if JarvisReviewPack::Note.forbidden?(review["spoken"]) || review["spoken"] == format(JarvisReviewVerifier::SAFE_SPOKEN, subject: pack.subject)
    items.count { |item| item["state"] != "verified" }
  end
end
