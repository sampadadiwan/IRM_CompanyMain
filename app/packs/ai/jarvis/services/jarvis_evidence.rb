# frozen_string_literal: true

# "How do you know?" (design card ⑥): the card Jarvis shows for its previous answer, built from the lookups the SERVER recorded for the
# previous turn (the same rows the activity screen lists), never from anything the model says about them. Each row is a lookup: what
# it was, its filters, how many rows it read and how it went. A link opens the turn in Jarvis activity (a new tab, so the panel stays).
#
# @see openspec/changes/add-jarvis-console/design.md (card ⑥), lld.md (Method Contracts)
module JarvisEvidence
  PARTIAL = "jarvis/evidence"
  NONE = "no lookups in the previous answer"

  module_function

  # @param session [JarvisSession]
  # @param turn_seq [Integer] the turn being answered now; the evidence is the one before it
  # @return [Hash] { html: } or { refusal: } when the previous answer read nothing
  def render(session:, turn_seq:)
    previous = turn_seq.to_i - 1
    lookups = previous.positive? ? JarvisLookup.reads.where(jarvis_session_id: session.id, turn_seq: previous).order(:id).to_a : []
    return { refusal: NONE } if lookups.empty?

    reported = JarvisTurn.where(jarvis_session_id: session.id, turn_seq: previous).pick(:id)
    html = ApplicationController.render(partial: PARTIAL, formats: [:html], locals: { lookups: lookups, turn_id: reported })
    { html: html }
  end
end
