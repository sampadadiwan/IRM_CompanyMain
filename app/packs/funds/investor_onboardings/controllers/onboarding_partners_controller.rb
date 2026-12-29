# "Onboarding Partners" on a fund, an investment opportunity, a deal or a secondary sale (OnboardingTarget): the advisors from
# other firms its company lets onboard LPs into it (on all but a fund, prospects who come in with an interest). A partner holds one thing on it - the Onboard
# permission on an AccessRight naming them - and no InvestorAdvisor grant on the company (that would make them staff and switch them into it). What they may do
# with it is decided by OnboardingAuthority; this screen only gives and takes it away.
#
# Who may use it: whoever may edit that record (the same rule as its Access tab, AccessRightPolicy#create?).
# Worked examples H2, E1, E3, X1 — openspec/changes/advisor-lp-onboarding/design.md#-grant
class OnboardingPartnersController < ApplicationController
  before_action :set_owner
  after_action :verify_authorized
  # A sale is not looked up through the policy scope (see set_owner); update? is asked on every record
  skip_after_action :verify_policy_scoped, only: [:index]

  # GET /funds/1/onboarding_partners, and the same under investment_opportunities, deals and secondary_sales
  def index
    authorize(@owner, :update?)
    # Every grant on this record that carries Onboard, with the people loaded once
    @grants = onboard_grants.includes(:user, :granted_by).order(:id)
    @bread_crumbs = { @kind.list_title => @kind.list_path, @owner.name => polymorphic_path(@owner), 'Onboarding Partners': nil }
  end

  # POST /funds/1/onboarding_partners {email:}
  def create
    authorize(@owner, :update?)
    partner = find_partner(params[:email].to_s.strip)
    # One message for "no such user" and "not an advisor", so this cannot be used to find out who has a login
    return redirect_to(partners_path, alert: "No advisor found with that email. They need an advisor login first.") unless partner

    # An existing grant of theirs on it (made by this company) only gains the Onboard bit
    grant = AccessRight.find_or_initialize_by(owner: @owner, entity_id: @owner.entity_id, user_id: partner.id)
    grant.access_type ||= @owner.class.name
    grant.granted_by ||= current_user
    grant.permissions.set(:onboard)
    authorize(grant, :create?)

    if grant.save
      SecurityEvents.record("onboard.granted", user: partner, entity_id: @owner.entity_id, details: security_details)
      redirect_to partners_path, notice: "#{partner.full_name} can now onboard LPs into #{@owner.name}."
    else
      redirect_to partners_path, alert: grant.errors.full_messages.to_sentence
    end
  end

  # DELETE /funds/1/onboarding_partners/5 (an access right id). LPs already onboarded stay with the partner.
  def destroy
    authorize(@owner, :update?)
    grant = onboard_grants.find(params[:id])
    authorize(grant, :destroy?)
    grant.permissions.unset(:onboard)
    # A row that gave nothing else goes with it; a staff grant of the same person keeps its other permissions
    partner = grant.user
    grant.permissions.to_a.empty? && grant.metadata.blank? ? grant.destroy : grant.save
    SecurityEvents.record("onboard.removed", user: partner, entity_id: @owner.entity_id, details: security_details)
    redirect_to partners_path, notice: "Onboard removed. LPs already onboarded stay with the advisor."
  end

  private

  # Which of the routes it came in on. Found among the records the user may see, except a sale: its list is empty for a
  # fund company although it may open and edit them. Every action then asks for update? on the record.
  def set_owner
    @kind = OnboardingTarget::KINDS.find { |kind| params[kind.id_attribute].present? }
    records = @kind.key == :secondary_sale ? SecondarySale.all : policy_scope(@kind.model)
    @owner = records.find(params[@kind.id_attribute])
  end

  def partners_path
    polymorphic_path([@owner, :onboarding_partners])
  end

  def security_details
    { @kind.key => @owner.name }
  end

  def onboard_grants
    AccessRight.where(owner: @owner, entity_id: @owner.entity_id).where_permissions(:onboard)
  end

  # An active advisor login that does not belong to the owner's own company (staff do not need Onboard)
  def find_partner(email)
    return nil if email.blank?

    user = User.find_by(email:)
    user if user&.active? && user.has_cached_role?(:investor_advisor) && user.entity_id != @owner.entity_id
  end
end
