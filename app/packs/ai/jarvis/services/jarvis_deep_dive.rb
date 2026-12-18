# frozen_string_literal: true

# Approving, declining and cancelling a deep dive (add-jarvis-slow-brain, owner decision 2026-12-18), for both doors: the buttons on the
# card (JarvisDeepOffersController, JarvisDeepRunsController) and the voice tools Gemini relays (approve_deep_dive, cancel_deep_dive,
# deep_answer). One place, so a click and a spoken yes mean the same and a stray yes means nothing.
module JarvisDeepDive
  STARTED = "I'm digging deeper now. You'll see the steps on screen, and you can say stop to cancel."
  NOTHING_RUNNING = "There is nothing running to cancel."
  CANCELLED = "Cancelled. Nothing was saved."

  Outcome = Struct.new(:kind, :record, :message, keyword_init: true)

  module_function

  # The user said yes (voice) or clicked Dig deeper. The offer must be OPEN, belong to this session's user, and be the one named.
  #
  # @param session [JarvisSession]
  # @param offer_id [Integer, String, nil]
  # @return [Outcome] kind :started, :refused, :nothing (no open offer, a stray yes)
  def approve_spoken(session:, offer_id:)
    offer = JarvisDeepOffer.open_in(session)
    return nothing unless offer && offer.id.to_s == offer_id.to_s

    approve(offer)
  end

  # @param offer [JarvisDeepOffer] already found among the signed-in user's own
  # @return [Outcome]
  def approve(offer)
    result = offer.approve!
    case result
    when JarvisDeepRun
      # Reloaded: the job may already have moved the run on (the queue is inline in tests, and fast in a quiet minute)
      result.reload
      JarvisDeepBroadcast.replace(result)
      Outcome.new(kind: :started, record: result, message: STARTED)
    when JarvisDeepRun::Refusal then Outcome.new(kind: :refused, record: offer, message: result.message)
    else
      Outcome.new(kind: :nothing, record: offer, message: JarvisDeepOffer::EXPIRED)
    end
  end

  def decline(offer)
    offer.decline!
    JarvisDeepBroadcast.replace(offer.reload)
    Outcome.new(kind: :declined, record: offer, message: "Okay, not now.")
  end

  # The user said stop or cancel (voice) or clicked Cancel. Ends their running deep dive of this session, or the named run.
  #
  # @param user [User]
  # @param run [JarvisDeepRun, nil] nil: the user's active run
  # @return [Outcome] kind :cancelled, :nothing
  def cancel(user:, run: nil)
    run ||= JarvisDeepRun.active.where(user_id: user.id).order(:id).last
    return Outcome.new(kind: :nothing, message: NOTHING_RUNNING) unless run&.request_cancel!

    JarvisDeepBroadcast.replace(run.reload)
    Outcome.new(kind: :cancelled, record: run, message: CANCELLED)
  end

  def nothing
    Outcome.new(kind: :nothing, message: JarvisDeepOffer::NOTHING_TO_APPROVE)
  end
end
