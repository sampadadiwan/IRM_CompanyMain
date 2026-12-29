# "Onboarding Partners" on a fund: the advisors from other firms the fund's company lets onboard LPs into it.
# A partner holds one thing on the fund - the Onboard permission on an AccessRight naming them - and no
# InvestorAdvisor grant on the company (that would make them staff and switch them into it). What they may do
# with it is decided by OnboardingAuthority; this screen only gives and takes it away.
#
# Who may use it: whoever may edit the fund (the same rule as the fund's Access tab, AccessRightPolicy#create?).
# Worked examples H2, E1, E3, X1 — openspec/changes/advisor-lp-onboarding/design.md#-grant
class OnboardingPartnersController < ApplicationController
  before_action :set_fund
  after_action :verify_authorized

  # GET /funds/1/onboarding_partners
  def index
    authorize(@fund, :update?)
    # Every grant on this fund that carries Onboard, with the people loaded once
    @grants = onboard_grants.includes(:user, :granted_by).order(:id)
    @bread_crumbs = { Funds: funds_path, @fund.name => fund_path(@fund), 'Onboarding Partners': nil }
  end

  # POST /funds/1/onboarding_partners {email:}
  def create
    authorize(@fund, :update?)
    partner = find_partner(params[:email].to_s.strip)
    # One message for "no such user" and "not an advisor", so this cannot be used to find out who has a login
    return redirect_to(fund_onboarding_partners_path(@fund), alert: "No advisor found with that email. They need an advisor login first.") unless partner

    # An existing grant of theirs on this fund (made by this company) only gains the Onboard bit
    grant = AccessRight.find_or_initialize_by(owner: @fund, entity_id: @fund.entity_id, user_id: partner.id)
    grant.access_type ||= "Fund"
    grant.granted_by ||= current_user
    grant.permissions.set(:onboard)
    authorize(grant, :create?)

    if grant.save
      SecurityEvents.record("onboard.granted", user: partner, entity_id: @fund.entity_id, details: { fund: @fund.name })
      redirect_to fund_onboarding_partners_path(@fund), notice: "#{partner.full_name} can now onboard LPs into #{@fund.name}."
    else
      redirect_to fund_onboarding_partners_path(@fund), alert: grant.errors.full_messages.to_sentence
    end
  end

  # DELETE /funds/1/onboarding_partners/5 (an access right id). LPs already onboarded stay with the partner.
  def destroy
    authorize(@fund, :update?)
    grant = onboard_grants.find(params[:id])
    authorize(grant, :destroy?)
    grant.permissions.unset(:onboard)
    # A row that gave nothing else goes with it; a staff grant of the same person keeps its other permissions
    partner = grant.user
    grant.permissions.to_a.empty? && grant.metadata.blank? ? grant.destroy : grant.save
    SecurityEvents.record("onboard.removed", user: partner, entity_id: @fund.entity_id, details: { fund: @fund.name })
    redirect_to fund_onboarding_partners_path(@fund), notice: "Onboard removed. LPs already onboarded stay with the advisor."
  end

  private

  def set_fund
    @fund = policy_scope(Fund).find(params[:fund_id])
  end

  def onboard_grants
    AccessRight.where(owner: @fund, entity_id: @fund.entity_id).where_permissions(:onboard)
  end

  # An active advisor login that does not belong to the fund's own company (staff do not need Onboard)
  def find_partner(email)
    return nil if email.blank?

    user = User.find_by(email:)
    user if user&.active? && user.has_cached_role?(:investor_advisor) && user.entity_id != @fund.entity_id
  end
end
