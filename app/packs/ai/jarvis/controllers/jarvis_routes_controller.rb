# frozen_string_literal: true

# Sorts what the user asked into A (a lookup), B (how do I) or C (why / explain) on the server, and for C offers a deep dive
# (POST /jarvis_sessions/:jarvis_session_id/routes). The browser posts the question text and the page; the type is never read from it (X305).
#
#   A, B   {type, source}; nothing else
#   C      the same plus an open offer and the "Deep dive" card (Dig deeper / Not now). Nothing starts until the user says yes
#          (owner decision 2026-12-18): the offer is a record, the run is created on approval.
#   dig    the user clicked Dig deeper on an answer: that click is the approval, the run is created now
#
# Repeating a post for the same (session, turn_seq) returns the first answer and starts nothing twice (E322). The route is kept in Redis
# until the session's end and copied onto the turn record by JarvisTurnsController, server-side (E325).
#
# @see openspec/changes/add-jarvis-slow-brain/design.md (D31, ②) and lld.md (Controllers)
class JarvisRoutesController < ApplicationController
  rescue_from Pundit::NotAuthorizedError do |exception|
    render json: { error: exception.policy.try(:refusal) || "Access Denied" }, status: :forbidden
  end
  rescue_from ActiveRecord::RecordNotFound do
    render json: { error: "Not found" }, status: :not_found
  end

  def create
    # X306 — only the user's own open session; an ended one reads as not found
    session = policy_scope(JarvisSession).find(params[:jarvis_session_id])
    authorize session, :route?
    raise ActiveRecord::RecordNotFound unless session.open?

    problem = JarvisRouter.refusal(params[:text])
    return render(json: { error: problem }, status: :unprocessable_content) if problem

    turn_seq = params[:turn_seq].to_i
    stored = read_route(session, turn_seq)
    return render(json: stored) if stored

    body = route_question(session, turn_seq)
    write_route(session, turn_seq, body)
    render json: body
  end

  private

  def route_question(session, turn_seq)
    ref = JarvisPageContext.ref_for(current_user, params)
    dig = ActiveModel::Type::Boolean.new.cast(params[:dig])
    route = JarvisRouter.call(text: params[:text], entity: current_user.entity, page_ref: ref, resolved_types: resolved_types(session, turn_seq), dig: dig)
    body = { type: route.type, source: route.source, playbook: route.playbook }
    # D48, H321 — voice off: there is no Gemini to answer a lookup or a how-to, so the quick profile answers it as a run (C below is offered as ever)
    return body.merge(quick_run(session, turn_seq, route, ref)) if !route.deep? && policy(JarvisSession).typed_only?
    return body unless route.deep?

    # A firm whose front door is still the Support Assistant gets the type recorded and nothing else (E324)
    refusal = JarvisDeepRun.refusal_for(current_user)
    return body if refusal&.key == :not_available

    body.merge(deep_dive(session, turn_seq, route, ref, dig, refusal))
  end

  # A typed A or B question of a session with no voice: a quick-profile run (fast model, no code tools, 10 lookups, 60 s); no checklist
  def quick_run(session, turn_seq, route, ref)
    started = JarvisDeepRun.start!(user: current_user, session: session, turn_seq: turn_seq, text: params[:text], source: route.source,
                                   type: route.type, page_ref: ref&.to_h, profile: :quick)
    return { message: started.message, card_html: render_to_string(partial: "jarvis/deep_dive_notice", formats: [:html], locals: { message: started.message }) } if started.is_a?(JarvisDeepRun::Refusal)

    # Reloaded: the queue may already have finished it (inline in tests)
    { run_id: started.id, card_html: JarvisDeepBroadcast.html_for(started.reload) }
  end

  # Offer (or, for the Dig deeper button, start) the deep dive; or say why not, as a card
  def deep_dive(session, turn_seq, route, ref, dig, refusal)
    return { message: refusal.message, card_html: render_to_string(partial: "jarvis/deep_dive_notice", formats: [:html], locals: { message: refusal.message }) } if refusal

    offer = JarvisDeepOffer.open_for!(session: session, turn_seq: turn_seq, text: params[:text], route: route, page_ref: ref&.to_h)
    return { offer_id: offer.id, message: JarvisDeepOffer::PROMPT, card_html: JarvisDeepBroadcast.html_for(offer) } unless dig

    outcome = JarvisDeepDive.approve(offer)
    record = outcome.kind == :started ? outcome.record : offer.reload
    { offer_id: offer.id, run_id: (record.id if outcome.kind == :started), message: outcome.message, card_html: JarvisDeepBroadcast.html_for(record) }
  end

  # Record types the user resolved by name earlier in this turn (resolve_investor found exactly one): a checklist may use them
  def resolved_types(session, turn_seq)
    kinds = { "resolve_investor" => "Investor", "resolve_fund" => "Fund" }
    JarvisLookup.where(jarvis_session_id: session.id, turn_seq: turn_seq, tool_name: kinds.keys, row_count: 1).distinct.pluck(:tool_name).map { |name| kinds.fetch(name) }
  end

  def read_route(session, turn_seq) = JarvisRoute.read(session, turn_seq)

  def write_route(session, turn_seq, body)
    ttl = [(session.expires_at - Time.current).ceil, 1].max
    JarvisLimits.redis.set(JarvisRoute.key(session, turn_seq), body.to_json, ex: ttl)
  rescue Redis::BaseError => e
    Rails.logger.warn("[JarvisRoutesController] route not kept session=#{session.id}: #{e.class}")
  end
end
