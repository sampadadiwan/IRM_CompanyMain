# frozen_string_literal: true

# The deep dive's own record for its owner (add-jarvis-slow-brain ④, ⑧): Cancel, the Ready answers list, one answer's card and the
# "delivered" mark. Runs load through the policy scope: someone else's run is not found. index and show only read (GET is read-only).
class JarvisDeepRunsController < ApplicationController
  rescue_from Pundit::NotAuthorizedError do
    render json: { error: "Access Denied" }, status: :forbidden
  end
  rescue_from ActiveRecord::RecordNotFound do
    render json: { error: "Not found" }, status: :not_found
  end

  # Every deep answer of the signed-in user, newest first (the policy scope is the user's own runs in their firm); 50 at most
  PAGE_SIZE = 50

  # Ready answers: the newest 20 within 7 days that the user has not opened (D46). One query for the list; the badge's count is the
  # panel's own.
  def index
    authorize JarvisDeepRun
    # Opened in a browser (owner, 2026-12-19: the URL showed raw JSON): the user's own deep answers as a page. The panel asks for JSON.
    return deep_answers_page if request.format.html?

    runs = policy_scope(JarvisDeepDelivery.ready_list(current_user)).to_a
    render json: { count: runs.size, html: render_to_string(partial: "jarvis/ready_answers", formats: [:html], locals: { runs: runs }) }
  end

  # One finished answer's card, for the Ready answers pane. Opening is not marking: the panel PATCHes delivered once it shows the card.
  def show
    run = policy_scope(JarvisDeepRun).find(params[:id])
    authorize run
    return deep_answer_page(run) if request.format.html?
    return render(json: { error: "Not finished" }, status: :unprocessable_entity) unless JarvisDeepDelivery.finished?(run)
    return review_pdf(run) if request.format.pdf?

    render json: { card_html: JarvisDeepDelivery.card_html(run, dom_id: "jarvis_ready_run_#{run.id}", live: false), spoken: JarvisDeepDelivery.script_for(run) }
  end

  # The user has seen the answer: the badge goes down. Idempotent (the first mark stays).
  def delivered
    run = policy_scope(JarvisDeepRun).find(params[:id])
    authorize run
    run.deliver!
    JarvisDeepDelivery.broadcast_ready_count(current_user)
    render json: { count: JarvisDeepRun.ready_count_for(current_user) }
  end

  # The Cancel button: the job sees the flag between steps and stops; a run no job has claimed yet ends at once
  def cancel
    run = policy_scope(JarvisDeepRun).find(params[:id])
    authorize run
    outcome = JarvisDeepDive.cancel(user: current_user, run: run)
    run.reload
    render json: { kind: outcome.kind, message: outcome.message, card_html: JarvisDeepBroadcast.html_for(run) }
  end

  private

  # The page: the newest 50, whatever their status, with the model and how long each took
  def deep_answers_page
    @bread_crumbs = { 'Deep answers': nil }
    @runs = policy_scope(JarvisDeepRun).reorder(id: :desc).limit(PAGE_SIZE)
                                       .select(:id, :question, :status, :model, :started_at, :finished_at, :created_at, :delivered_at).to_a
    render :index
  end

  # One answer's card on its own page; a run still working says so instead. The page shows every table row ("See all N" leads here).
  def deep_answer_page(run)
    @bread_crumbs = { 'Deep answers': jarvis_deep_runs_path, "##{run.id}": nil }
    @run = run
    @card_html = JarvisDeepDelivery.card_html(run, dom_id: "jarvis_deep_run_#{run.id}", live: false, full: true) if JarvisDeepDelivery.finished?(run)
    render :show
  end

  # Download PDF (owner, Dec 19, 2026: "enable printing it to pdf … or download as pdf"): the same card, every row, nothing folded and no
  # buttons, rendered by headless Chrome as the other PDFs are (WithTrustedPdfHost). A review only; a deep answer has no PDF yet.
  def review_pdf(run)
    raise ActiveRecord::RecordNotFound unless run.review?

    FerrumPdf.browser(timeout: 60)
    pdf = render_pdf(template: "jarvis_deep_runs/pdf", layout: false,
                     locals: { run: run, card_html: JarvisDeepDelivery.card_html(run, dom_id: "jarvis_deep_run_#{run.id}", live: false, full: true, print: true) },
                     pdf_options: { format: :A4, print_background: true, margin_top: 0.5, margin_bottom: 0.6, margin_left: 0.45, margin_right: 0.45,
                                    display_header_footer: true, header_template: "<div></div>", footer_template: FinancialStatementPdf::FOOTER })
    name = run.review.to_h["subject"].to_s.parameterize.presence || "review"
    send_data pdf, filename: "jarvis-review-#{name}-#{Time.zone.today.strftime('%Y%m%d')}.pdf", type: "application/pdf", disposition: "attachment"
  end
end
