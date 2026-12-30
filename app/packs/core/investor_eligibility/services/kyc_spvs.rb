# The US SPVs one investing entity is in, and what each still needs from it, for the KYC page
# (us-spv-investor-onboarding, design card ⑧). Also the only way a KYC screen reaches an SPV by id, so nobody answers
# for an SPV this KYC is not in (X15).
class KycSpvs
  # One SPV: its fund, the member's eligibility there and the rule its declarations follow
  Row = Struct.new(:fund, :result, :rule, keyword_init: true)

  def initialize(investor_kyc, user)
    @investor_kyc = investor_kyc
    @user = user
  end

  # An investor sees every SPV they have committed to; staff and advisors only those they may open
  def funds
    committed = CapitalCommitment.unscope(:order).where(investor_kyc_id: @investor_kyc.id).select(:fund_id)
    funds = SpvFilingAccess.us_spvs.where(entity_id: @investor_kyc.entity_id, id: committed)
    return funds if @user.curr_role_investor? && !@user.investor_advisor?

    # By id: the scope may join access rights
    funds.where(id: Pundit.policy_scope!(@user, Fund).reselect(:id).unscope(:order))
  end

  # One row per SPV, however many commitments; a fixed number of queries
  def rows
    @rows ||= begin
      commitments = CapitalCommitment.where(investor_kyc_id: @investor_kyc.id, fund_id: funds.reselect(:id)).order(:id).to_a.uniq(&:fund_id)
      results = SpvEligibility.for(commitments)
      commitments.map { |commitment| Row.new(fund: commitment.fund, result: results[commitment.id], rule: SpvDeclarationRule.new(commitment.fund)) }
                 .sort_by { |row| row.fund.name }
    end
  end

  # Before any commitment there is no SPV to take the words from. CapHive's standard ones are offered only if some SPV of
  # the firm uses them: otherwise the answers would count nowhere and the words would not be the firm's (E35)
  def standard_words_count_somewhere?
    audience = @investor_kyc.individual? ? "individual" : "non_individual"
    standard = DeclarationWording.default.digest_for(audience)
    SpvFilingAccess.us_spvs.where(entity_id: @investor_kyc.entity_id).includes(:spv_setting).any? do |fund|
      rule = SpvDeclarationRule.new(fund)
      rule.takes_earlier? && rule.wording.digest_for(audience) == standard
    end
  end
end
