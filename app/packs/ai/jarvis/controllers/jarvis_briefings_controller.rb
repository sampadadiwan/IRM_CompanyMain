# frozen_string_literal: true

# The briefing card on the Jarvis panel (add-jarvis-wow card ③, D62, D63): what CapHive noticed since this user last heard a briefing,
# only what they may open. Nothing is spoken here: the card is silent until Brief me.
#
#   GET  /jarvis_briefing           show     H405, E411-E416, X404  (card HTML, or 204 when there is nothing)
#   POST /jarvis_briefing/dismiss   dismiss  H407, X403             (marks the card heard; 204)
class JarvisBriefingsController < ApplicationController
  rescue_from Pundit::NotAuthorizedError do |exception|
    render json: { error: exception.policy.try(:refusal) || "Access Denied" }, status: :forbidden
  end
  rescue_from ActiveRecord::RecordNotFound do
    render json: { error: "Not found" }, status: :not_found
  end

  def show
    authorize JarvisSession, :new?
    return brief_pdf if request.format.pdf?

    @briefing = JarvisBriefingInbox.for(current_user)
    return head :no_content if @briefing[:items].empty?

    render partial: "jarvis/briefing_card", locals: { briefing: @briefing }, formats: [:html]
  end

  # X403 — the session must be the user's own (another's reads as not found). With no session at all (the card was shown before Jarvis
  # started) the marker rides on an ended placeholder sitting. `through` outside [marker, now] is refused, so it cannot hide later events.
  def dismiss
    authorize JarvisSession, :new?
    session = params[:session_id].present? ? policy_scope(JarvisSession).find(params[:session_id]) : latest_or_placeholder
    JarvisBriefingInbox.mark_heard(session, parse_through)
    head :no_content
  rescue ArgumentError
    render json: { error: "That time is not valid for this briefing." }, status: :unprocessable_content
  end

  private

  # Download PDF of the brief (Brief me): built live as the user, every row, no chips or buttons. Reading a PDF is not hearing the brief,
  # so unlike read_briefing it never moves the marker.
  def brief_pdf
    window = JarvisBrief::WINDOWS.include?(params[:window]) ? params[:window] : "week"
    brief = JarvisBrief.for(current_user, window: window)
    card = ApplicationController.render(partial: "jarvis/brief_card", locals: { brief: brief, print: true })
    FerrumPdf.browser(timeout: 60)
    pdf = render_pdf(template: "jarvis_briefings/pdf", layout: false, locals: { card_html: card, user: current_user },
                     pdf_options: { format: :A4, print_background: true, margin_top: 0.5, margin_bottom: 0.6, margin_left: 0.45, margin_right: 0.45,
                                    display_header_footer: true, header_template: "<div></div>", footer_template: FinancialStatementPdf::FOOTER })
    send_data pdf, filename: "brief-#{Time.zone.today.strftime('%Y%m%d')}.pdf", type: "application/pdf", disposition: "attachment"
  end

  def parse_through
    Time.zone.iso8601(params[:through].to_s)
  rescue ArgumentError
    nil
  end

  def latest_or_placeholder
    policy_scope(JarvisSession).order(:id).last || placeholder_session
  end

  def placeholder_session
    allowance = JarvisLimits.for(current_user.entity)
    JarvisSession.create!(entity: current_user.entity, user: current_user, status: "ended", ended_at: Time.current, expires_at: Time.current,
                          live_model: "briefing-marker", lookup_limit: allowance.lookups_per_session, minute_limit: allowance.lookups_per_minute)
  end
end
