# "Onboard LPs": where an outside advisor starts. Lists the funds that gave them the Onboard permission
# (OnboardingAuthority.funds_for), grouped by fund company, each with the two doors - the wizard and the
# onboarding sheet - already pointed at that fund. Nothing else about the fund is shown.
# The opportunities, deals and secondary sales that gave them Onboard are listed below them, with the wizard only (a
# prospect and their interest).
class OnboardLpsController < ApplicationController
  after_action :verify_authorized

  # Names the interest just sent, in the address of the page it is shown on. Signed for that one user: a deal investor
  # does not record who sent it, so nothing else would say whose it is.
  def self.sent_token(interest, user)
    interest.to_sgid(for: sent_purpose(user), expires_in: 1.day).to_s
  end

  def self.sent_purpose(user) = "onboard_lps_sent_#{user.id}"

  # GET /onboard_lps
  def index
    authorize(:onboard_lp, :index?)
    # One query for the funds, the company loaded with them (no per-row lookups)
    @funds_by_company = policy_scope(:onboard_lp).group_by(&:entity)
    # { kind => { company => [records] } }, only those with any; one query for each kind
    @targets = OnboardingTarget::PROSPECT_KINDS.index_with { |kind| OnboardingAuthority.records_for(current_user, kind).group_by(&:entity) }.compact_blank
    # Opportunities with an SPV take no more interests; one query for all of them, not one per row
    opportunities = @targets.values.flat_map(&:values).flatten.grep(InvestmentOpportunity)
    @converted_ids = SpvConversion.live.where(investment_opportunity_id: opportunities.map(&:id)).pluck(:investment_opportunity_id).to_set
    # In the address, not only a flash: an advisor at home is switched into their first client at once, which reloads this
    # page and would lose the message
    @sent_interest = sent_interest
    @bread_crumbs = { 'Onboard LPs': nil }
  end

  private

  def sent_interest
    GlobalID::Locator.locate_signed(params[:sent], for: self.class.sent_purpose(current_user)) if params[:sent].present?
  rescue ActiveRecord::RecordNotFound
    # Deleted by the firm since
    nil
  end
end
