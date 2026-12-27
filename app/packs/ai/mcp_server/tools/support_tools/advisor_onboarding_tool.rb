# frozen_string_literal: true

# MCP tool: which advisor onboarded which investors, for how much, and how far their KYCs have got (AdvisorOnboarding).
# Surface generated from the `advisor_onboarding` ontology.
class AdvisorOnboardingTool < ApplicationMcpTool
  ontology "advisor_onboarding"

  # The fund's own staff, as for the Advisor KYC Status report: never an investor, nor an advisor acting as one
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, view: nil, fund_id: nil, from_date: nil, to_date: nil, advisor_name: nil, investor_name: nil, sort: nil)
    # The enums are advertised, but a client can still send another word: refuse it rather than answer another question
    [[view, AdvisorOnboarding::VIEWS], [sort, AdvisorOnboarding::SORTS]].each do |given, allowed|
      return error("`#{given}` is not one of: #{allowed.join(', ')}.") if given.present? && allowed.exclude?(given)
    end

    result = AdvisorOnboarding.new(user: server_context[:user], view:, fund_id:, from_date:, to_date:, advisor_name:, investor_name:, sort:).call
    result.is_a?(Hash) ? error(result[:error]) : json(result)
  end
end
