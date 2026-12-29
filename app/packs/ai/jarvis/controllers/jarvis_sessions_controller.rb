# frozen_string_literal: true

# Opens, reconnects and ends a Jarvis (voice) session and hands the browser its one-use Gemini token. JSON only; the
# panel calls it with fetch from the dashboard or any page (Alt+J).
#
#   POST   /jarvis_sessions                  create     H2, H10, E1, E2, E18, E22, E27, E28, X1–X6, X16, X22, X24
#   POST   /jarvis_sessions/:id/reconnect    reconnect  H3, X7
#   DELETE /jarvis_sessions/:id              destroy    E2, X7
#   PATCH  /jarvis_sessions/:id/page_scope   page_scope  the "This page" pill: limit lookups to the page's record, or not
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (card ② Gate and session)
class JarvisSessionsController < ApplicationController
  NO_KEY = "Add your firm's Gemini key in Entity Settings to use Jarvis."
  COULD_NOT_CONNECT = "Jarvis couldn't connect — try again"
  SESSION_ENDED = "Jarvis session ended — click Start Jarvis to continue."

  # Refusals here are JSON messages, not the redirect the rest of the app answers a denial with
  rescue_from Pundit::NotAuthorizedError, with: :refuse
  rescue_from ActiveRecord::RecordNotFound do
    render json: { error: "Not found" }, status: :not_found
  end

  # add-jarvis-wow D74: where the panel is drawn. Unknown values fall back to the dashboard card; the browser cannot invent a surface.
  SURFACES = %w[inline floating stage].freeze

  def create
    authorize JarvisSession
    surface = SURFACES.include?(params[:surface].to_s) ? params[:surface].to_s : "inline"
    # X410 — a hand-made request for a stage session is refused like the page is, before anything is counted or minted
    return render(json: { error: JarvisSessionPolicy::NOT_ON_STAGE }, status: :forbidden) if surface == "stage" && !policy(JarvisSession).stage?

    entity = current_user.entity
    # D48 — voice switched off by CapHive: typed mode only, so no Gemini key is needed and none is used
    typed_only = policy(JarvisSession).typed_only?
    # X5 — no firm key, no session
    return render(json: { error: NO_KEY }, status: :unprocessable_content) if !typed_only && entity.entity_setting&.gemini_api_key.blank?

    rule = JarvisHouseRule.find_by(entity_id: entity.id)
    ref = page_ref
    session = start_session(entity, rule, ref, surface)
    # E1, E22 — over the firm's daily limit (session is nil)
    return render(json: { error: JarvisLimits.daily_limit_message(current_user) }, status: :too_many_requests) if session.nil?

    return render_typed_only(session, ref) if typed_only

    mint_and_render(session, status: :created, page_ref: ref, house_rule: rule)
  end

  def reconnect
    session = policy_scope(JarvisSession).find(params[:id])
    authorize session
    # E3, X8 — an ended or expired session is gone (410), not merely refused
    return render(json: { error: SESSION_ENDED }, status: :gone) unless session.open?

    # E24 — a fresh token is a call to Google on the firm's key: capped per session
    return render(json: { error: JarvisLimits::RECONNECT_LIMIT_MESSAGE }, status: :too_many_requests) unless JarvisLimits.reconnect_allowed?(session)

    # The page is sent again so the locked token setup keeps the same page context as the session's first token
    mint_and_render(session, status: :ok, reconnect: true, page_ref: page_ref)
  end

  # The pill. The limit is the server's: on turns it on only for the record the session was started on, and only if the user may still
  # see that record. A closed session is gone (410), another user's is not found (404).
  def page_scope
    session = policy_scope(JarvisSession).find(params[:id])
    authorize session
    return render(json: { error: SESSION_ENDED }, status: :gone) unless session.open?

    scope = session.page_scope
    return render(json: { error: "This page has no record to limit to" }, status: :unprocessable_content) unless scope.is_a?(Hash) && scope["id"]

    on = ActiveModel::Type::Boolean.new.cast(params[:on]) && still_visible?(scope)
    session.update!(page_scope: scope.merge("on" => on ? true : false))
    render json: { on: session.page_scope["on"], label: scope["label"] }
  end

  # add-jarvis-wow D73 — the floating panel survived a Turbo visit and reports the page it is on now. Re-checked as the user exactly like the
  # page at start (an app path; a record looked up again with Pundit scope + show?); `current_page` reads it. An unusable page is forgotten.
  def page
    session = policy_scope(JarvisSession).find(params[:id])
    authorize session
    return render(json: { error: SESSION_ENDED }, status: :gone) unless session.open?

    ref = page_ref
    JarvisPageContext.remember(session, ref)
    render json: { page_scope: session.page_scope&.slice("on", "label"), chip: ref&.record? ? ref.chip_text : nil }
  end

  def destroy
    session = policy_scope(JarvisSession).find(params[:id])
    authorize session
    session.end!
    head :no_content
  end

  private

  # E2 — one open session per user: starting again ends the old one. The daily count and the new row are made under the
  # user's row lock so two tabs cannot both slip under the limit (lld Transactions). The Gemini call is made after this
  # commits, never inside it.
  #
  # @return [JarvisSession, nil] nil when the day's limit is reached
  # D22 — the firm's house rules as they are now: their version is snapshotted on the session, so a reconnect repeats the same instruction
  def start_session(entity, rule = nil, ref = nil, surface = "inline")
    ActiveRecord::Base.transaction do
      User.lock.find(current_user.id)
      return nil unless JarvisLimits.session_allowed?(current_user)

      JarvisSession.where(user_id: current_user.id, status: "open").find_each(&:end!)
      allowance = JarvisLimits.for(entity)
      # D9 — the firm's allowance as it is now; a later change applies from the next session
      JarvisSession.create!(entity: entity, user: current_user, expires_at: JarvisSession::DURATION.from_now,
                            live_model: JarvisTokenService.live_model,
                            lookup_limit: allowance.lookups_per_session, minute_limit: allowance.lookups_per_minute,
                            house_rules_version: rule&.version, page_scope: JarvisPageScope.for_ref(ref), surface: surface)
    end
  end

  # D48 — a session with no Gemini: no token, no instruction, no tools; the panel only posts routes and reads the cards
  def render_typed_only(session, ref = nil)
    render json: { typed_only: true, id: session.id, expires_at: session.expires_at, page_scope: session.page_scope&.slice("on", "label"),
                   chip: chip_for(ref),
                   limits: { lookups_per_session: session.lookup_limit, lookups_per_minute: session.minute_limit } }, status: :created
  end

  def mint_and_render(session, status:, page_ref: nil, reconnect: false, house_rule: nil)
    setup = JarvisTokenService.setup_for(session, page_ref: page_ref, house_rule: house_rule)
    minted = JarvisTokenService.call(session, setup: setup)
    body = { token: minted[:token], expires_at: minted[:expires_at] }
    # phase 5: a resume after a full page load has no first answer to read the setup from, so it asks for it (`resume`)
    unless reconnect && !params[:resume]
      body.merge!(page_scope: session.page_scope&.slice("on", "label"), chip: chip_for(page_ref), id: session.id, model: session.live_model, system_instruction: setup[:system_instruction],
                  tools: setup[:tools], limits: { lookups_per_session: session.lookup_limit, lookups_per_minute: session.minute_limit })
    end
    render json: body, status: status
  rescue JarvisTokenService::Error => e
    # X16 — the session is not left open; the developers are told
    session.end! unless reconnect
    Rails.logger.error("[Jarvis] token failed entity=#{session.entity_id} session=#{session.id} reason=#{e.reason} status=#{e.status}")
    ErrorReport.notify(e, source: "JarvisSessionsController")
    render json: { error: COULD_NOT_CONNECT }, status: :bad_gateway
  end

  # X15, X22 — the page the panel is on, re-checked as the user exactly as the Support Assistant does: an app path only, a
  # record looked up again with Pundit scope + show?, label from the server. Anything else: no page reference.
  def page_ref
    JarvisPageContext.ref_for(current_user, params)
  end

  # The "This page" pill's words for the page a session starts or resumes on. The floating window survives page changes, so the words it was
  # drawn with may be another page's (owner, Dec 19, 2026: a new sitting on a distribution still read "This page: Kirana … (Investor)")
  def chip_for(ref) = ref&.record? ? ref.chip_text : nil

  def still_visible?(scope)
    record, _error = McpRecordLookup.find(current_user, scope["type"], scope["id"])
    record.present?
  end

  def refuse(exception = nil)
    message = exception&.policy.is_a?(JarvisSessionPolicy) ? exception.policy.refusal : nil
    render json: { error: message || "Access Denied" }, status: :forbidden
  end
end
