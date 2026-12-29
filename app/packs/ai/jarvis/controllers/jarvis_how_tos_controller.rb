# frozen_string_literal: true

# The "How to use" guide of the Jarvis panel, fetched when it is first opened so no page pays for its lookups.
#
#   GET /jarvis_how_to  show  (guide HTML)
class JarvisHowTosController < ApplicationController
  rescue_from Pundit::NotAuthorizedError do |exception|
    render json: { error: exception.policy.try(:refusal) || "Access Denied" }, status: :forbidden
  end

  def show
    authorize JarvisSession, :new?
    reviews = %w[both jarvis].include?(current_user.entity&.entity_setting&.jarvis_front_door)
    render partial: "jarvis/how_to", locals: { sections: JarvisHowTo.for(current_user, reviews:) }, formats: [:html]
  end
end
