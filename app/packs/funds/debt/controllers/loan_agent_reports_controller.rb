# ⑨ What one run of Loan Receipts, Loan Covenants or Loan Review proposes, for a person to use. Reads only: a proposal is
# saved by the ordinary form it opens.
# Worked examples H-GA–H-GE, X-GD — openspec/changes/debt-fund-management/phase9-agents.md#6-screens
class LoanAgentReportsController < ApplicationController
  include LoanContext

  after_action :verify_authorized

  def show
    @report = policy_scope(SupportAgentReport, policy_scope_class: LoanAgentReportPolicy::Scope).eager_load(:support_agent).preload(:owner).find(params[:id])
    authorize @report, policy_class: LoanAgentReportPolicy
    @loan = @report.owner if @report.owner.is_a?(Loan)
    @fund = @loan ? @loan.fund : @report.owner
    @can_use = LoanAgentReportPolicy.new(current_user, @report).use?
    @result = LoanAgentResult.new(@report, current_user)
    loan_breadcrumbs(@result.title)
  end
end
