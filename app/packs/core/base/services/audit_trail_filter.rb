# The Audit Trail list's filters, shared by the screen (AuditsController#index) and its Excel download
# (AuditDownloadJob), so the emailed file holds the rows the screen showed.
# openspec/changes/fix-audit-trail-client-scope (code review: the job applied only q[], so a download from a
# record's one-record view emailed the firm's whole history, and without the row cap).
#
#   AuditTrailFilter.apply(policy_scope(Audit.ransack(params[:q]).result), params)
#     auditable_type + auditable_id  → one record's history
#     user_id                        → one person's changes
#     created_at_after / _before     → a date range (locale dates, Date.local_parse)
class AuditTrailFilter
  # A download without both dates holds at most this many rows (newest first)
  DOWNLOAD_LIMIT = 1000

  def self.apply(audits, params)
    audits = audits.where(auditable_type: params[:auditable_type]) if params[:auditable_type].present?
    audits = audits.where(auditable_id: params[:auditable_id]) if params[:auditable_id].present?
    audits = audits.where(user_id: params[:user_id]) if params[:user_id].present?
    audits = audits.where(created_at: ..Date.local_parse(params[:created_at_before])) if params[:created_at_before].present?
    audits = audits.where(created_at: Date.local_parse(params[:created_at_after])..) if params[:created_at_after].present?
    audits
  end

  # The download is capped unless the user picked both ends of a date range
  def self.download_capped?(params)
    params[:created_at_before].blank? || params[:created_at_after].blank?
  end
end
