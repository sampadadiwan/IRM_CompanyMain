# Service for listing and filtering Investor KYCs.
#
# This service encapsulates the logic for Ransack search, Pundit scoping,
# controller scopes, and KycSearch.
#
# It ensures that a policy scope is always applied to the query:
# 1. If a block is given, it yields the relation to the block (allowing controllers to use `policy_scope` helper).
# 2. If no block is given, it uses `Pundit.policy_scope!` directly.
class InvestorKycList < BaseList
  include HasScope

  has_scope :uncalled, type: :boolean
  has_scope :unverified, type: :boolean
  has_scope :agreement_uncalled, type: :boolean
  has_scope :agreement_overcalled, type: :boolean

  Result = Struct.new(:q, :investor_kycs, keyword_init: true)

  def call(&)
    @q = InvestorKyc.ransack(@params[:q])
    @investor_kycs = apply_policy_scope(@q.result, &)

    @investor_kycs = @investor_kycs.includes(:entity, :investor)
    # The onboarding report each row's Status column renders (investor_kycs/_kyc_onboarding_agent)
    @investor_kycs = @investor_kycs.includes(:kyc_onboarding_agent_report) if @params[:support_agent_report].present?
    # CKYC column (H27, E45): one query for every row's identity
    @investor_kycs = @investor_kycs.includes(:ckyc_identity) if Ckyc.v2? && @current_user&.entity&.permissions&.enable_ckyc?

    @investor_kycs = apply_scopes(@investor_kycs, @params)
    @investor_kycs = KycSearch.perform(@investor_kycs, @current_user, @params)

    Result.new(q: @q, investor_kycs: @investor_kycs)
  end
end
