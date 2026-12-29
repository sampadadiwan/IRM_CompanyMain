# frozen_string_literal: true

# Draws a deep dive card on the user's open panel (add-jarvis-slow-brain ⑧, owner decision 2026-12-18): the offer, the progress with its
# steps and elapsed time, and how the run ended. One Turbo stream per user, [user, :jarvis]; the panel is subscribed to it and each
# card replaces itself under one DOM id (the offer's, or the run's when there was no offer).
module JarvisDeepBroadcast
  module_function

  # @param record [JarvisDeepOffer, JarvisDeepRun]
  # @return [String] the card's DOM id
  def card_id(record)
    return "jarvis_deep_offer_#{record.id}" if record.is_a?(JarvisDeepOffer)

    record.jarvis_deep_offer_id ? "jarvis_deep_offer_#{record.jarvis_deep_offer_id}" : "jarvis_deep_run_#{record.id}"
  end

  # @return [String] the card's HTML for the record's state (the same markup the route response and the broadcast carry)
  def html_for(record)
    # Phase 5: a run that finished by the 30 second mark (or failed) is the answer card; one that finished later is the short "ready" line
    return JarvisDeepDelivery.card_html(record) if record.is_a?(JarvisDeepRun) && JarvisDeepDelivery.live?(record)

    locals = record.is_a?(JarvisDeepOffer) ? { offer: record, run: nil } : { offer: nil, run: record }
    ApplicationController.render(partial: "jarvis/deep_dive_card", locals: locals)
  end

  # Replaces the card on the user's panel. Never raises: a missed broadcast must not fail a run (the next open of the panel reads the card).
  def replace(record)
    Turbo::StreamsChannel.broadcast_replace_to([record.user, :jarvis], target: card_id(record), html: html_for(record))
    # A run that finished after the mark waits under Ready answers: the badge moves (D46)
    JarvisDeepDelivery.broadcast_ready_count(record.user) if record.is_a?(JarvisDeepRun) && record.status == "done" && !record.quick
  rescue StandardError => e
    Rails.logger.warn("[JarvisDeepBroadcast] #{e.class} for #{record.class.name.underscore} #{record.id}")
  end
end
