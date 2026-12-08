class ReportsController < ApplicationController
  before_action :set_report, only: %i[show dynamic edit update destroy configure_grids generate_report_insight]

  # GET /reports or /reports.json
  def index
    @reports = policy_scope(Report)
    @reports = @reports.where(category: params[:category]) if params[:category].present?
    @reports = @reports.where("tag_list like ?", "%#{params[:tag_list]}%") if params[:tag_list].present?
    @reports = @reports.where(id: params[:report_ids].split(",")) if params[:report_ids].present?
    @bread_crumbs = { Reports: reports_path, params[:tag_list] => "" }
  end

  # GET /reports/1 or /reports/1.json
  def show; end

  # This is a special kind of report which has dynamic URL to allow params to be passed to a report
  def dynamic
    @report_url = @report.url_from(params)
    redirect_to @report_url.to_s
  end

  def prompt
    authorize Report
    # L14 — the filter bar sends the list's own model (controller_name), so any model of the app; never
    # an arbitrary constant, and a non-model name is a 404, not a 500 (L14-11)
    model_class = ApplicationRecord.model_class_from_param(params[:model_class])
    raise ActiveRecord::RecordNotFound, "Unknown model" unless model_class

    query = params[:query]
    @report_url = ReportPrompt.generate_report_url(query, model_class)
    redirect_to @report_url.to_s
  end

  # GET /reports/new
  def new
    @report = Report.new
    @report.user = current_user
    @report.curr_role = current_user.curr_role
    @report.entity = current_user.entity
    # "Save Report" saves the page it was clicked on (the referer); with no referer there is no
    # page to save, and URI(nil) raised ArgumentError (500) - 400 instead. authorize first, so
    # verify_authorized is satisfied and the user's permission is still checked as before.
    if request.referer.blank?
      authorize @report
      return head(:bad_request)
    end

    @report.url = URI(request.referer).request_uri

    @report.name = ""
    hash = Rack::Utils.parse_query URI(request.referer).query
    hash.each_key do |k|
      @report.name += "#{hash[k]} " if k.include?("value")
    end
    authorize @report
  end

  # GET /reports/1/edit
  def edit
    @report.decode_url
  end

  # POST /reports or /reports.json
  def create
    @report = Report.new(report_params)
    @report.user = current_user
    @report.curr_role = current_user.curr_role
    @report.entity = current_user.entity
    @report.decode_url

    authorize @report

    respond_to do |format|
      if @report.save
        format.html { redirect_to report_url(@report), notice: "Report was successfully created." }
        format.json { render :show, status: :created, location: @report }
      else
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: @report.errors, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /reports/1 or /reports/1.json
  def update
    @report.curr_role = current_user.curr_role
    respond_to do |format|
      if @report.update(report_params)
        format.html { redirect_to report_url(@report), notice: "Report was successfully updated." }
        format.json { render :show, status: :ok, location: @report }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @report.errors, status: :unprocessable_entity }
      end
    end
  end

  # DELETE /reports/1 or /reports/1.json
  def destroy
    @report.destroy!

    respond_to do |format|
      format.html { redirect_to reports_url, notice: "Report was successfully destroyed." }
      format.json { head :no_content }
    end
  end

  def configure_grids
    model_class = @report.model.constantize
    @field_options = model_class::STANDARD_COLUMNS
    form_type = FormType.find_by(entity_id: current_user.entity_id, name: model_class.to_s)
    @custom_field_names = form_type.form_custom_fields.where.not(field_type: "GridColumns").pluck(:name).map(&:to_s) if form_type.present?
    @field_options = (@field_options.map { |name, value| [name, value] } + Array(@custom_field_names).map { |name| [name.humanize, "custom_fields.#{name}"] }).to_h
  end

  def generate_report_insight
    if @report.ai_prompt.blank?
      redirect_to edit_report_path(@report), alert: "Please set an AI Prompt for this report before generating Report Analysis."
      nil
    else
      GenerateReportInsightJob.perform_later(@report.id, user_id: current_user.id, triggered_by_id: current_user.id)
      redirect_path = request.referer || report_path(@report)
      redirect_to redirect_path, notice: "Report Analysis generation enqueued"
    end
  end

  private

  # Use callbacks to share common setup or constraints between actions.
  def set_report
    @report = Report.find(params[:id])
    authorize @report
    @bread_crumbs = { Reports: reports_path, "#{@report.name}": report_path(@report) }
  end

  # Only allow a list of trusted parameters through.
  # H17 — never entity_id / user_id: create sets both from current_user, and an update must not
  # re-own the report (insights run with the owner's visibility). H17-1 in
  # features/security/report_owner_mass_assignment.feature
  def report_params
    params.require(:report).permit(:name, :description, :url, :category, :tag_list, :curr_role, :metadata, :template_xls, :ai_prompt, :send_notification, :notification_recipients, :notification_ccs, :notification_start_after, :notification_start_unit, :notification_repeat_interval, :notification_repeat_unit)
  end
end
