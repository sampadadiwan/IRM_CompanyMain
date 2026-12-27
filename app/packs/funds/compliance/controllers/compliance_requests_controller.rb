# ⑦ Maker–checker: ask for a change (editor), see what is waiting (Approvals), review one with its effect, and
# approve or reject it (approver ≠ requester — X18, X30, X57, X64).
# Answers by Turbo stream: a decision takes the row off the list, replaces the item on its page and shows the
# flash. HTML falls back to a redirect (E140).
# Approvals: H5–H9, E17–E23, E54, X3–X9 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ComplianceRequestsController < ApplicationController
  include ComplianceCrumbs

  TABS = %w[waiting decided].freeze

  before_action :set_request, only: %i[show approve reject]

  # The page holds the filter and the Waiting / Decided pills; each pane loads its rows into its own frame
  # (the register's pattern)
  def index
    authorize ComplianceRequest
    compliance_crumbs(["Approvals", nil])
    @user_q = params[:q].respond_to?(:to_unsafe_h) ? params[:q].to_unsafe_h : {}
    return render_list_frame if turbo_frame_request? && !hub_frame_request?(:approvals)

    @q = ComplianceRequest.ransack(@user_q)
    policy_scope(ComplianceRequest)
    render_hub_pane(:approvals, "compliance_requests/index") if hub_frame_request?(:approvals)
  end

  # The review popup (in the remote modal), or a page of its own when opened from a notice (H9)
  def show
    authorize @request
    compliance_crumbs(["Approvals", compliance_requests_path], [@request.kind_label, nil])
  end

  def create
    target = find_target
    raise Pundit::NotAuthorizedError if target.nil?

    probe = ComplianceRequest.new(entity_id: current_user.entity_id, target_type: target.class.name, target_id: target.id)
    authorize probe, :create?
    result = ComplianceRequestSubmit.call(user: current_user, kind: request_params[:kind], target:,
                                          reason: request_params[:reason], check_key: request_params[:check_key],
                                          payload: payload_params)
    respond_with_target(target, **(result.success? ? { notice: "Request sent for approval" } : { alert: result.error }))
  end

  def approve
    decide("approve")
  end

  def reject
    decide("reject")
  end

  private

  def set_request
    @request = policy_scope(ComplianceRequest).find_by(id: params[:id]) || raise(Pundit::NotAuthorizedError)
  end

  def render_list_frame
    @tab = TABS.include?(params[:status]) ? params[:status] : TABS.first
    @q = ComplianceRequest.ransack(@user_q)
    scope = search(policy_scope(@q.result), params.dig(:search, :value))
    # H5: the longest wait first; decided ones newest first
    scope = @tab == "waiting" ? scope.pending.order(:created_at, :id) : scope.where.not(status: "pending").order(decided_at: :desc, id: :desc)
    @pagy, @requests = pagy(scope.includes(:requested_by, :decided_by), limit: params[:per_page] || 10)
    # The funds, packs and items behind the rows, in one query each
    ComplianceRequest.preload_targets(@requests.to_a)
    render partial: "compliance_requests/list_frame", locals: { tab: @tab, requests: @requests }
  end

  def decide(decision)
    authorize @request, decision == "approve" ? :approve? : :reject?
    result = ComplianceRequestDecide.call(request: @request, decider: current_user, decision:, note: params[:note].presence,
                                          seen_result_id: params[:seen_result_id])
    @request.reload
    notice, alert = result.success? ? ["Request #{@request.status}. #{@request.requested_by.full_name} has been told.", nil] : [nil, result[:error]]
    respond_to do |format|
      format.turbo_stream do
        @notice = notice
        @alert = alert
        @item = @request.target if @request.explanation?
        render "compliance_requests/decided"
      end
      format.html { redirect_back_or_to(compliance_requests_path, notice:, alert:) }
    end
  end

  def respond_with_target(target, notice: nil, alert: nil)
    respond_to do |format|
      format.turbo_stream do
        @notice = notice
        @alert = alert
        @item = target.is_a?(ComplianceRegisterItem) ? target.reload : nil
        render @item ? "compliance_register_items/updated" : "compliance_shared/flash"
      end
      format.html { redirect_back_or_to(compliance_home_path, notice:, alert:) }
    end
  end

  # Allow-listed target types only, loaded through the policy scope (never constantized from params)
  def find_target
    case request_params[:target_type]
    when "FundCompliancePack" then policy_scope(FundCompliancePack).find_by(id: request_params[:target_id])
    when "ComplianceRegisterItem" then policy_scope(ComplianceRegisterItem).find_by(id: request_params[:target_id])
    end
  end

  # Search box: check or reason
  def search(scope, value)
    return scope if value.blank?

    like = "%#{ActiveRecord::Base.sanitize_sql_like(value.to_s.strip)}%"
    scope.where("compliance_requests.check_key LIKE :like OR compliance_requests.reason LIKE :like", like:)
  end

  def request_params
    params.expect(compliance_request: %i[kind target_type target_id check_key reason])
  end

  # Only the payload keys each kind uses
  def payload_params
    raw = params.dig(:compliance_request, :payload)
    return {} if raw.blank?

    raw.permit(:limit, :version_id, :classification, :text, :review_on).to_h
  end
end
