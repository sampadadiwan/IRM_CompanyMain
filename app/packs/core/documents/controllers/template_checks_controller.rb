# The Template check card's "Check now" (openspec/changes/add-sablon-template-check, card ⑤). Authorizes
# and enqueues TemplateCheckJob; the job broadcasts the new card. Worked examples H4, E30, X5, X6.
class TemplateChecksController < ApplicationController
  # Clicks within this window start no second check (E30)
  DEBOUNCE = 60.seconds

  # POST /documents/:document_id/template_check
  def create
    # X6 — another firm's template is not found through the scope
    @document = policy_scope(Document).find(params[:document_id])
    # X5 — only a user who may edit the template
    authorize @document, :check_template?

    # E30 — one check per template per minute: none when one finished in the last minute, or one is
    # already queued (the cache key, set until it expires)
    started_at = Time.current
    recent = TemplateCheck.exists?(document_id: @document.id, source: "check_now", created_at: DEBOUNCE.ago..)
    key = "template_check:#{@document.id}"
    enqueued = !recent && Rails.cache.write(key, true, expires_in: DEBOUNCE, unless_exist: true)
    TemplateCheckJob.perform_later(@document.id, current_user.id) if enqueued

    # A queued check shows "Checking…" until the job broadcasts: this click's (unless it already finished, a
    # job run inline), or an earlier click's still waiting (its key is set and no check has finished since).
    # Otherwise the stored result.
    latest = @document.current_template_check
    checking = if enqueued
                 latest.nil? || latest.created_at < started_at.floor
               else
                 !recent && Rails.cache.exist?(key)
               end

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(helpers.dom_id(@document, :template_check),
                                                  partial: "documents/template_check",
                                                  locals: { document: @document, checking: })
      end
      format.html { redirect_to document_path(@document), notice: "The template is being checked." }
    end
  end
end
