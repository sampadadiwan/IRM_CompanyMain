class KpisController < ApplicationController
  before_action :set_kpi, only: %i[show edit update destroy approve reject unapprove]

  # GET /kpis or /kpis.json
  def index
    @bread_crumbs = { Kpis: kpis_path }
    authorize(Kpi)

    # For XLSX format, hand off to background job (can be a large dataset)
    if request.format.xlsx?
      trigger_model_download
      return # Ensure we don't continue with the rest of the action after triggering the download
    end

    service = KpiList.call(current_user, params) { |relation| policy_scope(relation) }
    @q = service.q
    @kpis = service.kpis

    if params[:grid_view].present?
      # Paginate by the exact series the grid groups by:
      # [name, portfolio_company_id, entity_id, owner_id, tag_list].
      # Each unique combination = exactly one table row, so the count matches.
      per_page = (params[:per_page] || 10).to_i
      @pagy_series, paged_series = pagy(service.kpi_series, limit: per_page)

      # Scope the full kpi records to only those belonging to the current page's series.
      # unscope(:includes) prevents AR from running includes as a separate preload query
      # which would conflict with the explicit JOIN on kpi_reports used in the WHERE clause.
      series_tuples = paged_series.map { |s| [s.name, s.portfolio_company_id, s.entity_id, s.owner_id, s.tag_list] }
      @kpis = if series_tuples.any?
                conditions = series_tuples.map do |_|
                  "( kpis.name = ? AND kpis.portfolio_company_id <=> ? AND kpis.entity_id <=> ? AND kpis.owner_id <=> ? AND kpi_reports.tag_list <=> ? )"
                end.join(" OR ")
                @kpis.unscope(:includes)
                     .includes(kpi_report: :portfolio_company)
                     .joins(:kpi_report)
                     .where(conditions, *series_tuples.flatten)
                     .order("kpis.name ASC, kpi_reports.tag_list ASC, kpis.portfolio_company_id ASC, kpis.owner_id ASC")
              else
                @kpis.none
              end
    elsif params[:all].blank?
      @pagy, @kpis = pagy(@kpis, limit: params[:per_page] || 10)
    end

    respond_to do |format|
      format.html
      # G31 (client onboarding): extracted KPIs can be read back (and checked) before approval
      format.json
    end
  end

  # GET /kpis/1 or /kpis/1.json
  def show
    @bread_crumbs = { Kpis: kpis_path }
    # A KpiReport can exist with no portfolio_company_id (legacy/orphaned data) — guard on the
    # association itself, not just kpi_report.present?, so this doesn't 500 on those rows.
    if @kpi.kpi_report&.portfolio_company.present?
      @bread_crumbs[@kpi.kpi_report.portfolio_company.investor_name.to_s] = investor_path(@kpi.kpi_report.portfolio_company)
      @bread_crumbs[@kpi.kpi_report.as_of.to_s] = kpi_report_path(@kpi.kpi_report)
    end
    @bread_crumbs[@kpi.name.to_s] = kpi_path(@kpi)
  end

  # GET /kpis/new
  def new
    @kpi = Kpi.new(kpi_params)
    @kpi.entity_id = current_user.entity_id
    @bread_crumbs = { Kpis: kpis_path }
    # A KpiReport can exist with no portfolio_company_id (legacy/orphaned data) — guard on the
    # association itself, not just kpi_report.present?, so this doesn't 500 on those rows.
    if @kpi.kpi_report&.portfolio_company.present?
      @bread_crumbs[@kpi.kpi_report.portfolio_company.investor_name.to_s] = investor_path(@kpi.kpi_report.portfolio_company)
      @bread_crumbs[@kpi.kpi_report.as_of.to_s] = kpi_report_path(@kpi.kpi_report)
    end
    @bread_crumbs[:New] = nil

    authorize @kpi
    setup_custom_fields(@kpi)
  end

  # GET /kpis/1/edit
  def edit
    @bread_crumbs = { Kpis: kpis_path }
    # A KpiReport can exist with no portfolio_company_id (legacy/orphaned data) — guard on the
    # association itself, not just kpi_report.present?, so this doesn't 500 on those rows.
    if @kpi.kpi_report&.portfolio_company.present?
      @bread_crumbs[@kpi.kpi_report.portfolio_company.investor_name.to_s] = investor_path(@kpi.kpi_report.portfolio_company)
      @bread_crumbs[@kpi.kpi_report.as_of.to_s] = kpi_report_path(@kpi.kpi_report)
    end
    @bread_crumbs[@kpi.name.to_s] = kpi_path(@kpi)
    @bread_crumbs[:Edit] = nil
    setup_custom_fields(@kpi)
  end

  # POST /kpis or /kpis.json
  def create
    @kpi = Kpi.new(kpi_params)
    @kpi.source = Kpi::MANUAL_SOURCE
    authorize @kpi
    respond_to do |format|
      if @kpi.save
        format.html { redirect_to kpi_url(@kpi), notice: "Kpi was successfully created." }
        format.json { render :show, status: :created, location: @kpi }
      else
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: @kpi.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /kpis/1 or /kpis/1.json
  def update
    @kpi.assign_attributes(kpi_params)
    # Only a changed value makes the row a person's; editing a note on a calculated row leaves it calculated
    @kpi.source = Kpi::MANUAL_SOURCE if @kpi.value_changed?
    respond_to do |format|
      if @kpi.save
        format.html { redirect_to kpi_url(@kpi), notice: "Kpi was successfully updated." }
        format.json { render :show, status: :ok, location: @kpi }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @kpi.errors, status: :unprocessable_entity }
      end
    end
  end

  # DELETE /kpis/1 or /kpis/1.json
  def destroy
    @kpi.destroy

    respond_to do |format|
      format.html { redirect_to kpis_url, notice: "Kpi was successfully destroyed." }
      format.json { head :no_content }
    end
  end

  def approve
    entity_id = @kpi.entity_id
    portfolio_company_id = @kpi.portfolio_company_id
    kpi_id = @kpi.id
    kpi_report = @kpi.kpi_report
    @kpi = KpiApproveService.call([@kpi.id], current_user.id)
    # Approvals only move KPI report journeys forward, on every report of the portfolio company (H10)
    KpiReport.journey_progress_for_portco(entity_id, portfolio_company_id, actor: current_user)
    # FM flow: auto-review when no pending KPIs remain (no separate Close Report step)
    auto_review_fm_flow_report(kpi_report)
    respond_to do |format|
      format.turbo_stream do
        # Scope the stats partial to this portfolio company (it reads params[:portfolio_company_id])
        params[:portfolio_company_id] = portfolio_company_id
        render turbo_stream: [
          *approved_cell_streams(kpi_id, @kpi.first.reload),
          turbo_stream.replace("kpi_unapproved_stats", partial: "kpi_reports/unapproved_stats")
        ]
      end
      format.html { redirect_back_or_to(kpi_reports_path, notice: "KPI approved. Cumulative values are being computed — refresh the page in a few seconds.") }
      format.json { render :show, status: :ok, location: @kpi }
    end
  end

  def reject
    kpi_id = @kpi.id
    portfolio_company_id = @kpi.portfolio_company_id
    @kpi.destroy
    # A rejection is a decision too: forward only (an emptied report waits on "Import workbook" — E5)
    KpiReport.journey_progress_for_portco(@kpi.entity_id, @kpi.portfolio_company_id, actor: current_user)
    respond_to do |format|
      format.turbo_stream do
        # Scope the stats partial to this portfolio company (it reads params[:portfolio_company_id])
        params[:portfolio_company_id] = portfolio_company_id
        render turbo_stream: [
          # Replace the entire cell div (clears pending styles) with a plain N/A
          turbo_stream.replace("kpi_cell_#{kpi_id}", html: "<div id=\"kpi_cell_#{kpi_id}\">N/A</div>".html_safe),
          turbo_stream.replace("kpi_unapproved_stats", partial: "kpi_reports/unapproved_stats")
        ]
      end
      format.html { redirect_back_or_to(kpi_reports_path) }
      format.json { head :no_content }
    end
  end

  def unapprove
    # An undo: something is pending again, so every journey of the portfolio company may move back to
    # "Approve or reject KPIs" with later sign-offs reset (started_at taken before the change — E13)
    started_at = Time.current
    @kpi.unapprove!
    KpiReport.journey_undo_for_portco(@kpi.entity_id, @kpi.portfolio_company_id,
                                      note: "KPI #{@kpi.name} unapproved", started_at:, actor: current_user)
    respond_to do |format|
      format.html { redirect_back_or_to(kpi_path(@kpi), notice: "KPI was successfully unapproved.") }
      format.json { render :show, status: :ok, location: @kpi }
    end
  end

  def approve_all
    portfolio_company_id = params[:portfolio_company_id]
    entity_id = params[:entity_id] || current_user.entity_id

    # H14: may this user review this fund's KPIs at all? Checked first, on an unsaved pending KPI of
    # the posted fund, so a foreign entity_id is refused before anything runs - before, it was only
    # checked when nothing was pending, after the reject branch had already moved the other fund's
    # report journeys on. reject? is the same rule as approve?.
    # Tests H14-2, H14-X — features/security/kpi_approval_isolation.feature
    authorize Kpi.new(entity_id:, portfolio_company_id:, status: :unapproved), :approve?

    unapproved_kpis = Kpi.unapproved.where(portfolio_company_id: portfolio_company_id, entity_id: entity_id)

    if params[:reject] == 'true'
      # Portco flow: grab the report before destroying KPIs — auto_delete_empty_reports
      # will delete it if no approved KPIs remain, so we must reopen it first.
      portco_report = nil
      if params[:reopen] == 'true' && params[:reason].present?
        portco_report = KpiReport.where(entity_id: entity_id, portfolio_company_id: portfolio_company_id,
                                        enable_portco_upload: true)
                                 .where(status: %i[submitted reviewed]).first
        portco_report&.reopen_for_portco!(entity_id, actor: current_user)
      end

      unapproved_kpis.find_each do |kpi|
        authorize kpi, :reject?
        kpi.destroy
      end
      # Auto-delete KPI reports with zero remaining KPIs (proposal #7 / T10)
      auto_delete_empty_reports(entity_id, portfolio_company_id)
      # Reject all moves every KPI report journey of the portfolio company on, once (H10)
      KpiReport.journey_progress_for_portco(entity_id, portfolio_company_id, actor: current_user)

      # Portco flow: send rejection notification (design.md box ⑦)
      if portco_report
        recipients = portco_report.portfolio_company.notification_users(portco_report, with_tag: 'Kpi')
        recipients.each do |user|
          # Changed: pass investor_id so NotificationExtensions#notification_investor resolves
          # the portfolio company's folio and email_enabled reads the correct InvestorAccess
          KpiReportRejectionNotifier.with(
            record: portco_report, entity_id: entity_id,
            investor_id: portco_report.portfolio_company_id,
            rejected_kpis: [{ name: 'All submitted KPIs', period: portco_report.as_of&.to_s, value: '' }],
            reason: params[:reason]
          ).deliver_later(user)
        end
        notice = "All pending KPIs rejected. Report reopened and portco notified."
      else
        notice = "All pending KPIs were successfully rejected."
      end
    else
      kpi_ids = []
      unapproved_kpis.find_each do |kpi|
        authorize kpi, :approve?
        kpi_ids << kpi.id
      end

      # Approving is ~10 queries per KPI plus save callbacks - hundreds of KPIs can outlast the request.
      # The job approves, then moves the journeys on (H10) and notifies this user.
      if kpi_ids.empty?
        # E6: nothing pending - say so now rather than queue a job that would only report the same (the
        # user's right to review this fund was checked at the top)
        notice = "There are no pending KPIs to approve."
      else
        KpiApproveAllJob.perform_later(kpi_ids, current_user.id, entity_id, portfolio_company_id)
        notice = "Approving #{kpi_ids.size} pending KPIs in the background - you'll get a notification when it's done."
      end
    end

    respond_to do |format|
      format.html { redirect_back_or_to(kpi_reports_path, notice: notice) }
      format.json { head :no_content }
    end
  end

  private

  # @param kpi_report [KpiReport] the report whose KPI was just approved
  def auto_review_fm_flow_report(kpi_report)
    return if kpi_report.nil? || kpi_report.enable_portco_upload || kpi_report.status_reviewed?

    no_pending = Kpi.unapproved.where(entity_id: kpi_report.entity_id, portfolio_company_id: kpi_report.portfolio_company_id).none?
    kpi_report.update!(status: 'reviewed') if no_pending
  end

  def trigger_model_download
    skip_policy_scope # Policy scope is applied inside ModelDownloadJob via KpiList

    url = begin
      URI(request.referer).request_uri
    rescue URI::InvalidURIError, ArgumentError
      nil
    end

    # Strip Rails-internal keys that are meaningless (and potentially sensitive) inside a job.
    # All domain/query params (q[], grid_view, per_page, kpi_report_id, etc.) are preserved
    # intentionally so the job reproduces exactly the same filtered dataset as the index page.
    job_params = params.to_unsafe_h.except("authenticity_token", "utf8", "_method", "format", "action", "controller")

    if params[:grid_view].present?
      ModelDownloadJob.set(wait: 2.seconds).perform_later(
        model_class: "Kpi",
        params: job_params,
        user_id: current_user.id,
        template: "kpis/grid_view",
        filename: "kpis_grid.xlsx",
        url: url
      )
    else
      ModelDownloadJob.set(wait: 2.seconds).perform_later(
        model_class: "Kpi",
        params: job_params,
        user_id: current_user.id,
        template: "kpis/index",
        filename: "kpis.xlsx",
        url: url
      )
    end

    redirect_params = params.to_unsafe_h.except(:format, :all)
    redirect_to kpis_path(params: redirect_params),
                notice: "Your download is being prepared. You will receive a notification with a download link and an email when it's ready."
    nil
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_kpi
    @kpi = Kpi.find(params[:id])
    authorize @kpi
  end

  # Shows the approved value where the pending one was. Approving over an existing approved value updates that
  # row and deletes the pending one (KpiApprover), so the old value's cell goes, along with the line between them.
  # @param pending_id [Integer] the KPI the user approved
  # @param approved [Kpi] the row that now holds its value: the same one, or the approved row it overwrote
  def approved_cell_streams(pending_id, approved)
    overwritten = if approved.id == pending_id
                    []
                  else
                    # Before the replace below, which puts a cell with this same id in the pending one's place
                    ["kpi_cell_#{approved.id}", "kpi_separator_#{approved.id}", "kpi_separator_#{pending_id}"]
                  end
    overwritten.map { |id| turbo_stream.remove(id) } <<
      turbo_stream.replace("kpi_cell_#{pending_id}", partial: "kpi_reports/grid_view_kpi_cell",
                                                     locals: { kpi: approved, ikm: approved.investor_kpi_mapping,
                                                               portfolio_company: approved.portfolio_company })
  end

  # Destroys KPI reports that have zero remaining KPIs (approved or staged)
  # after a reject-all action. Documents/files are cascade-deleted with the report.
  # @param entity_id [Integer]
  # @param portfolio_company_id [Integer]
  def auto_delete_empty_reports(entity_id, portfolio_company_id)
    KpiReport.where(entity_id: entity_id, portfolio_company_id: portfolio_company_id).find_each do |report|
      next unless report.empty_after_reject?

      report.destroy
      Rails.logger.info "[KPI auto-delete] Destroyed empty KpiReport##{report.id} after reject-all"
    end
  end

  # Only allow a list of trusted parameters through.
  def kpi_params
    params.require(:kpi).permit(:entity_id, :name, :value, :status, :display_value, :notes, :kpi_report_id, :form_type_id, properties: {})
  end
end
