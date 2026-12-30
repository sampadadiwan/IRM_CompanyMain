# The Members eligibility tab of a US SPV: each member's status, why, and how close the SPV is to its limits
# (us-spv-investor-onboarding, design card ⑥). Read only.
class SpvMembersController < ApplicationController
  STATUSES = %w[eligible needs_review blocked].freeze

  def index
    @fund = policy_scope(Fund).find(params[:fund_id])
    authorize @fund, policy_class: SpvMemberPolicy

    commitments = @fund.capital_commitments.includes(:investor, :investor_kyc).order(:investor_name, :id).to_a
    @results = SpvEligibility.for(commitments)
    # H12 — the cards count every member, whatever the filter shows
    @counts = STATUSES.index_with { |status| @results.values.count { |result| result.status.to_s == status } }
    @status = params[:status].presence_in(STATUSES)
    @commitments = @status ? commitments.select { |commitment| @results[commitment.id].status.to_s == @status } : commitments
    @limits = SpvLimits.for(@fund)
    @without_login = SpvMembersWithoutLogin.for(@fund)
    @bread_crumbs = { Funds: funds_path, "#{@fund.name}": fund_path(@fund), 'Members eligibility': nil }
  end
end
