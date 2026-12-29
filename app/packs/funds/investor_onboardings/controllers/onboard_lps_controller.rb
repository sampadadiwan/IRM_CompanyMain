# "Onboard LPs": where an outside advisor starts. Lists the funds that gave them the Onboard permission
# (OnboardingAuthority.funds_for), grouped by fund company, each with the two doors - the wizard and the
# onboarding sheet - already pointed at that fund. Nothing else about the fund is shown.
class OnboardLpsController < ApplicationController
  after_action :verify_authorized

  # GET /onboard_lps
  def index
    authorize(:onboard_lp, :index?)
    # One query for the funds, the company loaded with them (no per-row lookups)
    @funds_by_company = policy_scope(:onboard_lp).group_by(&:entity)
    @bread_crumbs = { 'Onboard LPs': nil }
  end
end
