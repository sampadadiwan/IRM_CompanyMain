# frozen_string_literal: true

# Puts a finished deep run in front of the user (add-jarvis-slow-brain design ⑧, D45, D46). It only READS the checked parts the run holds
# (spoken_text, key_points, key_figures: JarvisDeepChecks) and never the model's raw answer for the voice, so Gemini is only ever given the
# filtered Spoken script (X323).
#
#   live         a run that finished by the 30 second mark (quick), or failed: the card replaces the progress card in the open panel and,
#                with a live session and Speak answers on, the panel has Gemini read the Spoken text word for word
#   ready        a run that finished after the mark: the panel shows a one-line "ready" card and the launcher badge counts it; the full
#                card is drawn when the user opens it from Ready answers
#   delivered    PATCH delivered_at once the card has been shown (live) or opened (Ready answers); the badge falls by one
module JarvisDeepDelivery
  FAILURE_LINE = "I couldn't finish looking into this. Please try again, or pass it to CapHive support."
  SUPPORT_LINK = "mailto:#{ENV.fetch('SUPPORT_EMAIL', 'support@caphive.com')}?subject=Question%20from%20Jarvis".freeze

  module_function

  # @return [Boolean] the answer is shown (and read) straight away rather than waiting under Ready answers
  def live?(run)
    run.status == "failed" || (run.status == "done" && run.quick)
  end

  # @return [Boolean] the run is finished and has something to open
  def finished?(run) = %w[done failed].include?(run.status)

  # @param run [JarvisDeepRun] finished
  # @param dom_id [String, nil] the card's id (the progress card's, so a Turbo stream replaces it; the Ready answers pane uses its own)
  # @param live [Boolean] true: the card arrived by itself (the panel marks it delivered and has it read); false: the user opened it from Ready answers
  # @return [String] the full card
  # full / print: a review on its run page (every table row) and in its PDF (no buttons, nothing folded); the panel passes neither
  def card_html(run, dom_id: nil, live: true, full: false, print: false)
    # A review has its own card (sections, cited facts, questions, next steps); the same data-jarvis-* hooks, so the panel treats it alike
    partial = run.review? ? "jarvis/review_card" : "jarvis/deep_card"
    ApplicationController.render(partial: partial, locals: { run: run, dom_id: dom_id || JarvisDeepBroadcast.card_id(run), live: live, answer: answer_text(run),
                                                             full: full, print: print })
  end

  # @return [String, nil] the saved (filtered) answer, minus the Spoken section (the card shows that as the script, not as prose)
  def answer_text(run)
    return nil unless run.agent_chat_message_id

    content = AgentChatMessage.where(id: run.agent_chat_message_id).pick(:content)
    # The [c5] call references are the checker's working marks, not for the reader
    content && JarvisDeepAnswer.parse(content).body.gsub(/ ?\[c\d+(?:\s*,\s*c\d+)*\]/, "")
  end

  # @return [Array<Hash>] the points the evidence check supported: only these are lit while the voice reads and only these head the card
  def supported_points(run)
    Array(run.key_points).select { |point| point["state"] == "supported" }
  end

  # @return [Array<Hash>] the rest: could not be checked (or the check did not run); shown under "Could not check", never lit
  def unchecked_points(run)
    Array(run.key_points).reject { |point| point["state"] == "supported" }
  end

  # @return [String] what Jarvis says when the run did not finish; the checked Spoken text otherwise
  def script_for(run)
    run.status == "failed" ? FAILURE_LINE : run.spoken_text.to_s
  end

  # The "N answers ready" badge on the launcher and the panel header; every element with the class is replaced together
  def ready_count_html(user)
    ApplicationController.render(partial: "jarvis/ready_count", locals: { count: JarvisDeepRun.ready_count_for(user) })
  end

  # Moves the badge on an open panel (a run finished after the mark, or one was opened). Never raises: a missed update is fixed by the next page.
  def broadcast_ready_count(user)
    Turbo::StreamsChannel.broadcast_replace_to([user, :jarvis], targets: ".jv-ready-count", html: ready_count_html(user))
  rescue StandardError => e
    Rails.logger.warn("[JarvisDeepDelivery] ready count not broadcast: #{e.class}")
  end

  # @return [ActiveRecord::Relation] the Ready answers list: columns the list shows only, the answer's text is not loaded
  def ready_list(user)
    JarvisDeepRun.ready_for(user).select(:id, :question, :finished_at, :status, :failure, :needs_review)
  end
end
