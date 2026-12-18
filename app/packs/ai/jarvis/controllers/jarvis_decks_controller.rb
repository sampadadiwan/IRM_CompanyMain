# frozen_string_literal: true

# The IC deck page (add-jarvis-wow card ⑦, D67–D69): the slides Jarvis built from a sitting's answers, their titles editable, a
# review step that unlocks the downloads. Only the deck's own builder may open it (JarvisDeckPolicy, X407): the record is found
# by id and then authorised, so a colleague or a firm admin gets the standard refusal rather than a 404 that hints at nothing.
#
#   GET    /jarvis_decks/:id          show     H409
#   PATCH  /jarvis_decks/:id          update   H410, E420, X406, X408  (slide titles only)
#   POST   /jarvis_decks/:id/review   review   H410
#   DELETE /jarvis_decks/:id          destroy
class JarvisDecksController < ApplicationController
  before_action :set_deck

  def show
    authorize @deck
    @bread_crumbs = { Jarvis: nil, 'IC deck': nil }
  end

  # X408 — the only thing a request can change is a slide's title: figures, status and owner are never permitted params
  def update
    authorize @deck
    @index = params[:slide_index]
    @deck.retitle!(slide_titles)
    respond_to do |format|
      format.turbo_stream { render :update }
      format.html { redirect_to jarvis_deck_path(@deck), notice: "Slide title saved." }
    end
  rescue ActiveRecord::RecordInvalid => e
    # X406 — the old title stays: the deck is read again so the page shows what is saved
    @error = e.record.errors.full_messages.to_sentence
    @deck.reload
    respond_to do |format|
      format.turbo_stream { render :update, status: :unprocessable_content }
      format.html { redirect_to jarvis_deck_path(@deck), alert: @error }
    end
  end

  def review
    authorize @deck
    @deck.review!(current_user)
    respond_to do |format|
      format.turbo_stream { render :update }
      format.html { redirect_to jarvis_deck_path(@deck), notice: "Deck reviewed. Downloads are unlocked." }
    end
  end

  def destroy
    authorize @deck
    @deck.destroy!
    redirect_to root_path, notice: "Deck deleted.", status: :see_other
  end

  private

  def set_deck
    @deck = JarvisDeck.find(params[:id])
  end

  # { "0" => "title" }: only integer-like keys with text values
  def slide_titles
    raw = params[:slide_titles]
    return {} unless raw.respond_to?(:each_pair)

    raw.each_pair.select { |index, text| index.to_s.match?(/\A\d+\z/) && text.is_a?(String) }.to_h
  end
end
