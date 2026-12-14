class AuditsController < ApplicationController
  after_action :verify_policy_scoped, except: :index

  def index
    @q = Audit.ransack(params[:q])
    # Filter (the same filters the Excel download applies, AuditTrailFilter)
    @audits = AuditTrailFilter.apply(policy_scope(@q.result).includes(:user).order(id: :desc), params)

    # Scoped to exactly one record: bounded to that record's own history (same
    # assumption the AuditTrail component already makes for its embedded,
    # unpaginated view), so it's safe to load in full and offer the Field
    # History pivot. Any broader/unscoped query stays paginated — never load
    # an unbounded slice of this table in one go.
    @single_record_scope = params[:auditable_type].present? && params[:auditable_id].present?

    if params[:format] == 'xlsx' && AuditTrailFilter.download_capped?(params)
      @audits = @audits.limit(AuditTrailFilter::DOWNLOAD_LIMIT)
    elsif @single_record_scope
      @audits = @audits.to_a
      @field_history = AuditFieldHistory.new(@audits)
    else
      @pagy, @audits = pagy(@audits)
    end

    respond_to do |format|
      format.html
      format.xlsx do
        AuditDownloadJob.perform_later(params.to_unsafe_h, user_id: current_user.id)
        flash[:notice] = "Your request is being processed. You will receive an email shortly."
        redirect_to request.referer
      end
    end
  end
end
